"""Lecteurs des sources publiques de composition des aliments.

Trois formats sont acceptés :

1. USDA FoodData Central (JSON, endpoint /foods/search ou /foods) :
       {"foods": [{"fdcId": 1, "description": "...", "foodNutrients": [
            {"nutrient": {"number": "208"}, "amount": 130}, ...]}]}
   Numéros de nutriments : 208 = kcal, 203 = protéines, 205 = glucides,
   204 = lipides.

2. Open Food Facts (export CSV) : colonnes `code`, `product_name`,
   `nutriments-energy-kcal_100g`, `nutriments-proteins_100g`,
   `nutriments-carbohydrates_100g`, `nutriments-fat_100g`.

3. FAO/INFOODS (CSV normalisé) : les fichiers INFOODS sont des XLSX très
   variables ; on impose donc un CSV à colonnes fixes, produit une fois par
   l'import initial (voir docs/import.md) :
       nom,kcal_100g,proteines_100g,glucides_100g,lipides_100g,ref

Chaque lecteur renvoie des `AlimentBrut`, sans identifiant : c'est `merge.py`
qui attribue l'identifiant et décide de la priorité entre sources.
"""

from __future__ import annotations

import csv
import json
import unicodedata
from dataclasses import dataclass, field
from pathlib import Path


@dataclass
class AlimentBrut:
    nom: str
    kcal_100g: float
    proteines_100g: float
    glucides_100g: float
    lipides_100g: float
    source: str
    source_ref: str
    synonymes: list[str] = field(default_factory=list)

    def coherent(self) -> bool:
        calc = 4 * self.proteines_100g + 4 * self.glucides_100g + 9 * self.lipides_100g
        return abs(self.kcal_100g - calc) <= max(30.0, 0.25 * self.kcal_100g)


def normaliser(nom: str) -> str:
    """Clé de comparaison : sans accent, sans ponctuation, en minuscules."""
    nom = unicodedata.normalize("NFKD", nom)
    nom = "".join(c for c in nom if not unicodedata.combining(c))
    nom = nom.lower().replace("'", " ").replace("-", " ")
    garde = "".join(c if c.isalnum() or c.isspace() else " " for c in nom)
    return " ".join(garde.split())


def _nombre(valeur) -> float | None:
    if valeur in (None, "", "NA", "-"):
        return None
    try:
        return float(str(valeur).replace(",", "."))
    except ValueError:
        return None


def lire_usda(chemin: Path) -> list[AlimentBrut]:
    data = json.loads(chemin.read_text(encoding="utf-8"))
    foods = data.get("foods") or data.get("FoundationFoods") or []
    resultat: list[AlimentBrut] = []

    for food in foods:
        valeurs = {}
        for nutriment in food.get("foodNutrients", []):
            numero = str(nutriment.get("nutrient", {}).get("number", ""))
            montant = nutriment.get("amount")
            if numero and montant is not None:
                valeurs[numero] = float(montant)

        kcal = valeurs.get("208") or valeurs.get("958")
        if kcal is None:
            continue
        resultat.append(
            AlimentBrut(
                nom=food.get("description", "").strip().capitalize(),
                kcal_100g=kcal,
                proteines_100g=valeurs.get("203", 0.0),
                glucides_100g=valeurs.get("205", 0.0),
                lipides_100g=valeurs.get("204", 0.0),
                source="usda",
                source_ref=str(food.get("fdcId", "")),
            )
        )
    return resultat


def lire_openfoodfacts(chemin: Path) -> list[AlimentBrut]:
    colonnes_kcal = (
        "nutriments-energy-kcal_100g",
        "energy-kcal_100g",
        "energy-kcal_100g",
    )
    colonnes_prot = ("nutriments-proteins_100g", "proteins_100g")
    colonnes_gluc = ("nutriments-carbohydrates_100g", "carbohydrates_100g")
    colonnes_lip = ("nutriments-fat_100g", "fat_100g")

    resultat: list[AlimentBrut] = []
    with chemin.open(encoding="utf-8", newline="") as fichier:
        for ligne in csv.DictReader(fichier, delimiter="\t" if chemin.suffix == ".tsv" else ","):
            def prendre(colonnes):
                for colonne in colonnes:
                    if colonne in ligne and ligne[colonne] not in (None, ""):
                        return _nombre(ligne[colonne])
                return None

            kcal = prendre(colonnes_kcal)
            nom = (ligne.get("product_name") or ligne.get("product_name_fr") or "").strip()
            if kcal is None or not nom:
                continue
            resultat.append(
                AlimentBrut(
                    nom=nom,
                    kcal_100g=kcal,
                    proteines_100g=prendre(colonnes_prot) or 0.0,
                    glucides_100g=prendre(colonnes_gluc) or 0.0,
                    lipides_100g=prendre(colonnes_lip) or 0.0,
                    source="openfoodfacts",
                    source_ref=(ligne.get("code") or "").strip(),
                )
            )
    return resultat


def lire_fao(chemin: Path) -> list[AlimentBrut]:
    resultat: list[AlimentBrut] = []
    with chemin.open(encoding="utf-8", newline="") as fichier:
        for ligne in csv.DictReader(fichier):
            kcal = _nombre(ligne.get("kcal_100g"))
            nom = (ligne.get("nom") or "").strip()
            if kcal is None or not nom:
                continue
            resultat.append(
                AlimentBrut(
                    nom=nom,
                    kcal_100g=kcal,
                    proteines_100g=_nombre(ligne.get("proteines_100g")) or 0.0,
                    glucides_100g=_nombre(ligne.get("glucides_100g")) or 0.0,
                    lipides_100g=_nombre(ligne.get("lipides_100g")) or 0.0,
                    source="fao",
                    source_ref=(ligne.get("ref") or "").strip(),
                )
            )
    return resultat
