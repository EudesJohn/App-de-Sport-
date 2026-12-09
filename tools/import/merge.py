"""Fusionne les sources publiques en un fichier d'aliments importable.

    python3 tools/import/merge.py \
        --fao   data/fao_afrique_ouest.csv \
        --usda  data/usda_search.json \
        --off   data/openfoodfacts_benin.csv \
        --out   app/assets/db/import_extra.json

Priorité : FAO/INFOODS > USDA > Open Food Facts. Pour un même aliment, la
source la plus prioritaire gagne ; les noms des autres deviennent des
synonymes, ce qui améliore la recherche dans l'application.

Rien n'est injecté directement dans `aliments.json` : le fichier produit est un
« extra » relu et versionné à la main. Une valeur douteuse (macros incohérentes)
est écartée et listée, jamais publiée en silence.
"""

from __future__ import annotations

import argparse
import json
import sys
import unicodedata
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from readers import (  # noqa: E402
    AlimentBrut,
    lire_fao,
    lire_openfoodfacts,
    lire_usda,
    normaliser,
)

ROOT = Path(__file__).resolve().parents[2]

PRIORITE = {"fao": 0, "usda": 1, "openfoodfacts": 2}

LIBELLES_SOURCE = {
    "fao": "FAO/INFOODS",
    "usda": "USDA FoodData Central",
    "openfoodfacts": "Open Food Facts",
}


def slug(nom: str, pris: set[str]) -> str:
    base = unicodedata.normalize("NFKD", nom)
    base = "".join(c for c in base if not unicodedata.combining(c)).lower()
    base = "".join(c if c.isalnum() else "_" for c in base)
    base = "_".join(partie for partie in base.split("_") if partie)[:48] or "aliment"
    candidat, n = base, 2
    while candidat in pris:
        candidat = f"{base}_{n}"
        n += 1
    pris.add(candidat)
    return candidat


def deviner_preset(aliment: AlimentBrut) -> str:
    """Preset de mesures faute d'information : on reste grossier.

    Mieux vaut une mesure approximative (une part, un bol) qu'un aliment
    inutilisable faute de mesures : l'utilisateur pourra toujours saisir des
    grammes.
    """
    if aliment.lipides_100g >= 70:
        return "fat"
    if aliment.proteines_100g >= 15 and aliment.kcal_100g <= 300:
        return "protein"
    if aliment.kcal_100g <= 80:
        return "legume"
    if aliment.kcal_100g >= 300 and aliment.glucides_100g >= 60:
        return "grain"
    return "dish"


def fusionner(lots: dict[str, list[AlimentBrut]], deja_presents: set[str]):
    retenus: dict[str, AlimentBrut] = {}
    ecartes: list[str] = []
    doublons = 0

    for source in sorted(lots, key=lambda s: PRIORITE.get(s, 99)):
        for aliment in lots[source]:
            if not aliment.nom or aliment.kcal_100g <= 0:
                ecartes.append(f"{source}: {aliment.nom!r} (nom ou calories manquants)")
                continue
            if not aliment.coherent():
                calc = (
                    4 * aliment.proteines_100g
                    + 4 * aliment.glucides_100g
                    + 9 * aliment.lipides_100g
                )
                ecartes.append(
                    f"{source}: {aliment.nom} ({aliment.kcal_100g} kcal vs {calc:.0f} "
                    "kcal d'après les macros)"
                )
                continue

            cle = normaliser(aliment.nom)
            if cle in deja_presents:
                doublons += 1
                continue
            if cle in retenus:
                # Même aliment déjà retenu depuis une source plus prioritaire :
                # le nom courant devient un synonyme (utile pour la recherche).
                existant = retenus[cle]
                if aliment.nom.lower() != existant.nom.lower():
                    existant.synonymes.append(aliment.nom)
                doublons += 1
                continue
            retenus[cle] = aliment

    return retenus, ecartes, doublons


def construire_json(retenus: dict[str, AlimentBrut]) -> list[dict]:
    pris = {f["id"] for f in json.loads((ROOT / "app/assets/db/aliments.json").read_text(encoding="utf-8"))} \
        if (ROOT / "app/assets/db/aliments.json").exists() else set()

    sortie = []
    for aliment in retenus.values():
        sortie.append(
            {
                "id": slug(aliment.nom, pris),
                "nom": aliment.nom,
                "categorie": "importes",
                "kcal_100g": round(aliment.kcal_100g, 1),
                "proteines_100g": round(aliment.proteines_100g, 1),
                "glucides_100g": round(aliment.glucides_100g, 1),
                "lipides_100g": round(aliment.lipides_100g, 1),
                "est_plat": False,
                "est_personnalise": False,
                "synonymes": aliment.synonymes,
                "source": aliment.source,
                "source_ref": aliment.source_ref,
                "preset_mesures": deviner_preset(aliment),
                "version": 1,
            }
        )
    return sortie


def main() -> int:
    parseur = argparse.ArgumentParser(description="Fusion des sources d'aliments")
    parseur.add_argument("--fao", type=Path, help="CSV FAO/INFOODS normalisé")
    parseur.add_argument("--usda", type=Path, help="JSON FoodData Central")
    parseur.add_argument("--off", type=Path, help="Export CSV Open Food Facts")
    parseur.add_argument(
        "--out",
        type=Path,
        default=ROOT / "app" / "assets" / "db" / "import_extra.json",
    )
    args = parseur.parse_args()

    lots: dict[str, list[AlimentBrut]] = {}
    if args.fao:
        lots["fao"] = lire_fao(args.fao)
        print(f"FAO/INFOODS : {len(lots['fao'])} lignes")
    if args.usda:
        lots["usda"] = lire_usda(args.usda)
        print(f"USDA : {len(lots['usda'])} lignes")
    if args.off:
        lots["off"] = lire_openfoodfacts(args.off)
        print(f"Open Food Facts : {len(lots['off'])} lignes")

    if not lots:
        print("Aucune source fournie (--fao, --usda ou --off).", file=sys.stderr)
        return 2

    deja_presents: set[str] = set()
    seed = ROOT / "app" / "assets" / "db" / "aliments.json"
    if seed.exists():
        deja_presents = {normaliser(a["nom"]) for a in json.loads(seed.read_text(encoding="utf-8"))}

    retenus, ecartes, doublons = fusionner(lots, deja_presents)
    sortie = construire_json(retenus)

    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(sortie, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")

    par_source: dict[str, int] = {}
    for aliment in sortie:
        par_source[LIBELLES_SOURCE.get(aliment["source"], aliment["source"])] = (
            par_source.get(LIBELLES_SOURCE.get(aliment["source"], aliment["source"]), 0) + 1
        )
    print(f"\n{len(sortie)} aliments retenus : {par_source}")
    print(f"{doublons} doublons ignorés (déjà dans le catalogue ou dans une source prioritaire)")
    if ecartes:
        print(f"{len(ecartes)} lignes écartées :")
        for ligne in ecartes[:20]:
            print(f"  - {ligne}")
        if len(ecartes) > 20:
            print(f"  … et {len(ecartes) - 20} autres")
    print(f"écrit dans {args.out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
