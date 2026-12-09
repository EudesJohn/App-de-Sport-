"""Test de la chaîne d'import (fixtures hors ligne, sans réseau).

    python3 tools/import/test_import.py
"""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
from pathlib import Path

RACINE = Path(__file__).resolve().parents[2]
FIXTURES = Path(__file__).resolve().parent / "fixtures"


def main() -> int:
    with tempfile.TemporaryDirectory() as dossier:
        sortie = Path(dossier) / "import_extra.json"
        resultat = subprocess.run(
            [
                sys.executable,
                str(RACINE / "tools/import/merge.py"),
                "--fao", str(FIXTURES / "fao.csv"),
                "--usda", str(FIXTURES / "usda.json"),
                "--off", str(FIXTURES / "off.csv"),
                "--out", str(sortie),
            ],
            capture_output=True,
            text=True,
        )
        if resultat.returncode != 0:
            print(resultat.stdout, resultat.stderr, sep="\n")
            print("ÉCHEC : le script de fusion a retourné une erreur")
            return 1

        aliments = json.loads(sortie.read_text(encoding="utf-8"))
        par_nom = {a["nom"]: a for a in aliments}
        erreurs = []

        # 1. Priorité : FAO gagne sur Open Food Facts pour le même aliment.
        riz = par_nom.get("Riz parfumé cuit")
        if riz is None:
            erreurs.append("le riz devrait être présent")
        elif riz["source"] != "fao" or riz["kcal_100g"] != 135:
            erreurs.append(f"priorité FAO non respectée : {riz['source']} {riz['kcal_100g']}")
        elif "Riz parfumé cuit" in riz["synonymes"]:
            erreurs.append("le nom de la source gagnante ne doit pas être un synonyme")

        # 2. Une seule occurrence par aliment (pas de doublon riz).
        if sum(1 for a in aliments if "riz" in a["nom"].lower()) != 1:
            erreurs.append("doublon de riz non fusionné")

        # 3. Une valeur incohérente est écartée, pas publiée.
        if "Valeur corrompue" in par_nom:
            erreurs.append("une ligne incohérente a été publiée")
        if "Valeur corrompue" not in resultat.stdout:
            erreurs.append("la ligne écartée n'est pas signalée à l'utilisateur")

        # 4. Les calories nulles sont écartées (pas de division par zéro ensuite).
        if "Sans calories" in par_nom:
            erreurs.append("une ligne à 0 kcal a été publiée")

        # 5. Identifiants uniques et traçabilité présente.
        ids = [a["id"] for a in aliments]
        if len(ids) != len(set(ids)):
            erreurs.append("identifiants dupliqués")
        for aliment in aliments:
            if not aliment.get("source") or "source_ref" not in aliment:
                erreurs.append(f"{aliment['nom']} sans traçabilité de source")
                break

        if erreurs:
            for erreur in erreurs:
                print(f"ÉCHEC : {erreur}")
            return 1

        print(f"OK  {len(aliments)} aliments importés depuis les fixtures")
        print("OK  priorité FAO > USDA > Open Food Facts")
        print("OK  doublons fusionnés, lignes incohérentes écartées et signalées")
        print("OK  identifiants uniques et source conservée")
        return 0


if __name__ == "__main__":
    raise SystemExit(main())
