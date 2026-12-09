"""Construit les fichiers de données embarqués dans l'application.

    python3 tools/seeds/build_seed.py

Produit :
    app/assets/db/aliments.json   aliments + mesures usuelles
    app/assets/db/recettes.json   recettes + ingrédients + kcal par part

Le script REFUSE de produire des données incohérentes : identifiants dupliqués,
ligne dont les calories ne correspondent pas aux macros, ingrédient de recette
pointant vers un aliment inexistant, unité absente des mesures de l'aliment.
C'est ce qui garantit la règle « les calories viennent de la base ».
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import foods as foods_mod  # noqa: E402
import recipes as recipes_mod  # noqa: E402
from measures import MEASURE_PRESETS, UNIT_SLUGS  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "app" / "assets" / "db"

MIN_ALIMENTS = 150
MIN_PLATS = 50
MIN_RECETTES = 30


class ErreurDonnees(Exception):
    pass


def verifier_energie(food: dict) -> None:
    """kcal doit rester cohérente avec 4P + 4G + 9L (tolérance cuisine)."""
    calc = 4 * food["proteines_100g"] + 4 * food["glucides_100g"] + 9 * food["lipides_100g"]
    tolerance = max(30.0, 0.20 * food["kcal_100g"])
    if abs(food["kcal_100g"] - calc) > tolerance:
        raise ErreurDonnees(
            f"{food['id']} : {food['kcal_100g']} kcal mais {calc:.1f} kcal d'après "
            f"les macros (écart max {tolerance:.0f})"
        )


def construire_mesures(food: dict) -> list[dict]:
    preset = food["preset"]
    if preset not in MEASURE_PRESETS:
        raise ErreurDonnees(f"{food['id']} : preset de mesure inconnu '{preset}'")
    return [
        {
            "unite": UNIT_SLUGS[label],
            "libelle": label,
            "quantite": 1,
            "grammes": grammes,
        }
        for label, grammes in MEASURE_PRESETS[preset]
    ]


def poids_unite(food: dict, unite: str) -> float:
    for mesure in food["mesures"]:
        if mesure["unite"] == unite:
            return mesure["grammes"] * mesure["quantite"]
    raise ErreurDonnees(
        f"{food['id']} n'a pas de mesure '{unite}' "
        f"(disponibles : {[m['unite'] for m in food['mesures']]})"
    )


def construire() -> tuple[list[dict], list[dict]]:
    bruts = foods_mod.all_foods()

    # --- Aliments -----------------------------------------------------------
    ids: set[str] = set()
    aliments: list[dict] = []
    for food in bruts:
        if food["id"] in ids:
            raise ErreurDonnees(f"identifiant dupliqué : {food['id']}")
        ids.add(food["id"])
        verifier_energie(food)
        aliments.append(
            {
                "id": food["id"],
                "nom": food["nom"],
                "categorie": food["categorie"],
                "kcal_100g": round(food["kcal_100g"], 1),
                "proteines_100g": round(food["proteines_100g"], 1),
                "glucides_100g": round(food["glucides_100g"], 1),
                "lipides_100g": round(food["lipides_100g"], 1),
                "est_plat": food["est_plat"],
                "est_personnalise": False,
                "synonymes": food["synonymes"],
                "source": food["source"],
                "version": 1,
                "mesures": construire_mesures(food),
            }
        )

    par_id = {f["id"]: f for f in aliments}

    # --- Recettes -----------------------------------------------------------
    recettes: list[dict] = []
    rec_ids: set[str] = set()
    for rec in recipes_mod.RECIPES:
        if rec["id"] in rec_ids:
            raise ErreurDonnees(f"recette dupliquée : {rec['id']}")
        rec_ids.add(rec["id"])

        if rec["parts"] < 1:
            raise ErreurDonnees(f"{rec['id']} : parts doit être >= 1")

        total = {"kcal": 0.0, "proteines": 0.0, "glucides": 0.0, "lipides": 0.0}
        ingredients: list[dict] = []
        for aliment_id, quantite, unite in rec["ingredients"]:
            if aliment_id not in par_id:
                raise ErreurDonnees(
                    f"{rec['id']} : ingrédient inconnu '{aliment_id}'"
                )
            food = par_id[aliment_id]
            grammes = poids_unite(food, unite) * quantite
            facteur = grammes / 100.0
            ligne = {
                "aliment_id": aliment_id,
                "quantite": quantite,
                "unite": unite,
                "grammes": round(grammes, 1),
            }
            for cle, champ in (
                ("kcal", "kcal_100g"),
                ("proteines", "proteines_100g"),
                ("glucides", "glucides_100g"),
                ("lipides", "lipides_100g"),
            ):
                ligne[cle] = round(food[champ] * facteur, 1)
                total[cle] += food[champ] * facteur
            ingredients.append(ligne)

        version = rec.get("version_recette")
        if version is not None and version not in {r["id"] for r in recipes_mod.RECIPES}:
            raise ErreurDonnees(
                f"{rec['id']} : version_recette '{version}' n'existe pas"
            )

        recettes.append(
            {
                "id": rec["id"],
                "nom": rec["nom"],
                "description": rec["description"],
                "parts": rec["parts"],
                "portion_texte": rec["portion_texte"],
                "temps_minutes": rec["temps_minutes"],
                "tags": rec["tags"],
                "version_recette": version,
                "etapes": rec["etapes"],
                "ingredients": ingredients,
                # Totaux calculés ici à partir du catalogue : l'app les recalcule
                # de toute façon, mais ils permettent de vérifier le réalisme.
                "kcal_total": round(total["kcal"], 0),
                "kcal_par_part": round(total["kcal"] / rec["parts"], 0),
                "proteines_par_part": round(total["proteines"] / rec["parts"], 1),
                "glucides_par_part": round(total["glucides"] / rec["parts"], 1),
                "lipides_par_part": round(total["lipides"] / rec["parts"], 1),
            }
        )

    # --- Garde-fous de contenu ---------------------------------------------
    nb_base = sum(1 for a in aliments if not a["est_plat"])
    nb_plats = sum(1 for a in aliments if a["est_plat"])
    if nb_base < MIN_ALIMENTS:
        raise ErreurDonnees(f"{nb_base} aliments de base, minimum {MIN_ALIMENTS}")
    if nb_plats < MIN_PLATS:
        raise ErreurDonnees(f"{nb_plats} plats, minimum {MIN_PLATS}")
    if len(recettes) < MIN_RECETTES:
        raise ErreurDonnees(f"{len(recettes)} recettes, minimum {MIN_RECETTES}")

    for rec in recettes:
        if not 80 <= rec["kcal_par_part"] <= 700:
            print(
                f"  ! {rec['id']} : {rec['kcal_par_part']} kcal/part, "
                "vérifier les quantités",
                file=sys.stderr,
            )

    return aliments, recettes


def main() -> int:
    try:
        aliments, recettes = construire()
    except ErreurDonnees as exc:
        print(f"ERREUR : {exc}", file=sys.stderr)
        return 1

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    (OUT_DIR / "aliments.json").write_text(
        json.dumps(aliments, ensure_ascii=False, indent=1) + "\n", encoding="utf-8"
    )
    (OUT_DIR / "recettes.json").write_text(
        json.dumps(recettes, ensure_ascii=False, indent=1) + "\n", encoding="utf-8"
    )

    nb_base = sum(1 for a in aliments if not a["est_plat"])
    nb_plats = len(aliments) - nb_base
    allegees = sum(1 for r in recettes if r["version_recette"])
    print(f"{nb_base} aliments de base, {nb_plats} plats ({len(aliments)} au total)")
    print(f"{len(recettes)} recettes dont {allegees} versions allégées")
    print(f"écrit dans {OUT_DIR.relative_to(ROOT)}/")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
