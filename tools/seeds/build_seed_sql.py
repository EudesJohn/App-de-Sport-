"""Génère le seed SQL du catalogue (Supabase) à partir des JSON embarqués.

    python3 tools/seeds/build_seed_sql.py

Écrit `supabase/seed.sql`, réexécutable sans erreur (upserts) : il met à jour
les aliments, leurs mesures et les recettes sans supprimer l'historique des
repas des utilisateurs (les lignes de repas sont des snapshots).
"""

from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "app" / "assets" / "db"
SORTIE = ROOT / "supabase" / "seed.sql"

VERSION_CATALOGUE = 1


def q(texte: str) -> str:
    return "'" + str(texte).replace("'", "''") + "'"


def tab(texte: str) -> str:
    """Tableau PostgreSQL littéral."""
    elements = ", ".join(q(e) for e in texte)
    return f"array[{elements}]::text[]"


def main() -> None:
    aliments = json.loads((DATA / "aliments.json").read_text(encoding="utf-8"))
    recettes = json.loads((DATA / "recettes.json").read_text(encoding="utf-8"))

    lignes: list[str] = [
        "-- =============================================================================",
        "-- Catalogue NutriSnap — généré par tools/seeds/build_seed_sql.py",
        "-- NE PAS ÉDITER À LA MAIN : modifier tools/seeds/foods.py puis régénérer.",
        "--",
        "-- Idempotent : peut être relancé après chaque mise à jour du catalogue.",
        "-- =============================================================================",
        "",
        "begin;",
        "",
    ]

    # --- Aliments -----------------------------------------------------------
    lignes.append("insert into public.aliments")
    lignes.append(
        "  (id, nom, categorie, kcal_100g, proteines_100g, glucides_100g, lipides_100g,"
    )
    lignes.append("   est_plat, source, version)")
    lignes.append("values")
    valeurs = []
    for a in aliments:
        valeurs.append(
            "  ("
            + ", ".join(
                [
                    q(a["id"]),
                    q(a["nom"]),
                    q(a["categorie"]),
                    str(a["kcal_100g"]),
                    str(a["proteines_100g"]),
                    str(a["glucides_100g"]),
                    str(a["lipides_100g"]),
                    "true" if a["est_plat"] else "false",
                    q(a["source"]),
                    str(a["version"]),
                ]
            )
            + ")"
        )
    lignes.append(",\n".join(valeurs))
    lignes.append(
        "on conflict (id) do update set\n"
        "  nom = excluded.nom,\n"
        "  categorie = excluded.categorie,\n"
        "  kcal_100g = excluded.kcal_100g,\n"
        "  proteines_100g = excluded.proteines_100g,\n"
        "  glucides_100g = excluded.glucides_100g,\n"
        "  lipides_100g = excluded.lipides_100g,\n"
        "  est_plat = excluded.est_plat,\n"
        "  source = excluded.source,\n"
        "  version = public.aliments.version + case\n"
        "    when public.aliments.kcal_100g = excluded.kcal_100g then 0 else 1 end;\n"
    )

    # --- Mesures ------------------------------------------------------------
    lignes.append("-- Mesures usuelles (1 c.s. d'huile = 13 g, etc.)")
    lignes.append(
        "insert into public.mesures (aliment_id, unite, libelle, quantite, grammes)"
    )
    lignes.append("values")
    valeurs = []
    for a in aliments:
        for m in a["mesures"]:
            valeurs.append(
                f"  ({q(a['id'])}, {q(m['unite'])}, {q(m['libelle'])}, "
                f"{m['quantite']}, {m['grammes']})"
            )
    lignes.append(",\n".join(valeurs))
    lignes.append(
        "on conflict (aliment_id, unite) do update set\n"
        "  libelle = excluded.libelle,\n"
        "  quantite = excluded.quantite,\n"
        "  grammes = excluded.grammes;\n"
    )

    # --- Recettes -----------------------------------------------------------
    lignes.append("insert into public.recettes")
    lignes.append(
        "  (id, nom, description, parts, portion_texte, temps_minutes, etapes, tags,"
    )
    lignes.append("   version_recette, version)")
    lignes.append("values")
    valeurs = []
    for r in recettes:
        valeurs.append(
            "  ("
            + ", ".join(
                [
                    q(r["id"]),
                    q(r["nom"]),
                    q(r["description"]),
                    str(r["parts"]),
                    q(r["portion_texte"]),
                    str(r["temps_minutes"]),
                    q(json.dumps(r["etapes"], ensure_ascii=False)) + "::jsonb",
                    tab(r["tags"]),
                    q(r["version_recette"]) if r["version_recette"] else "null",
                    "1",
                ]
            )
            + ")"
        )
    lignes.append(",\n".join(valeurs))
    lignes.append(
        "on conflict (id) do update set\n"
        "  nom = excluded.nom,\n"
        "  description = excluded.description,\n"
        "  parts = excluded.parts,\n"
        "  portion_texte = excluded.portion_texte,\n"
        "  temps_minutes = excluded.temps_minutes,\n"
        "  etapes = excluded.etapes,\n"
        "  tags = excluded.tags,\n"
        "  version_recette = excluded.version_recette;\n"
    )

    # Les ingrédients n'ont pas de clé naturelle : on remplace ceux des recettes
    # du catalogue (aucune donnée utilisateur n'est concernée).
    lignes.append("delete from public.recette_ingredients where recette_id in (")
    lignes.append("  " + ", ".join(q(r["id"]) for r in recettes))
    lignes.append(");\n")
    lignes.append(
        "insert into public.recette_ingredients (recette_id, aliment_id, quantite, unite)"
    )
    lignes.append("values")
    valeurs = []
    for r in recettes:
        for i in r["ingredients"]:
            valeurs.append(
                f"  ({q(r['id'])}, {q(i['aliment_id'])}, {i['quantite']}, {q(i['unite'])})"
            )
    lignes.append(",\n".join(valeurs) + ";\n")

    # --- Version du catalogue ----------------------------------------------
    lignes.append("insert into public.catalogue_versions")
    lignes.append("  (version, nb_aliments, nb_recettes, notes)")
    lignes.append(
        f"values ({VERSION_CATALOGUE}, {len(aliments)}, {len(recettes)}, "
        f"{q('Catalogue initial : Bénin / Afrique de l’Ouest')})"
    )
    lignes.append("on conflict (version) do nothing;\n")
    lignes.append("commit;")

    SORTIE.write_text("\n".join(lignes) + "\n", encoding="utf-8")
    print(
        f"écrit {SORTIE.relative_to(ROOT)} : {len(aliments)} aliments, "
        f"{len(recettes)} recettes, version {VERSION_CATALOGUE}"
    )


if __name__ == "__main__":
    main()
