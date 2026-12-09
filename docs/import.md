# Import du catalogue d'aliments

Le catalogue livré avec l'application (151 aliments de base, 61 plats, 37
recettes dont 4 versions allégées) est écrit à la main : c'est ce qui permet de
travailler en mesures usuelles (bol, louche, cuillère) et avec les plats
réellement mangés au Bénin.

Les sources publiques servent à **élargir** ce catalogue, jamais à le remplacer
en silence. Chaque aliment importé garde sa source et sa référence.

## Sources et priorité

| Priorité | Source | Format | Intérêt |
|---|---|---|---|
| 1 | FAO/INFOODS (tables Afrique de l'Ouest) | CSV normalisé | Aliments locaux, valeurs mesurées |
| 2 | USDA FoodData Central | JSON | Couverture large, valeurs de référence |
| 3 | Open Food Facts | CSV | Produits emballés, codes-barres |

Un même aliment présent dans plusieurs sources garde la version la plus
prioritaire ; les autres noms deviennent des synonymes, ce qui améliore la
recherche tolérante aux fautes.

**Wikipedia et Wikidata ne sont jamais utilisés pour les calories** (valeurs non
vérifiées, souvent erronées).

## Récupérer les fichiers

- USDA : `https://api.nal.usda.gov/fdc/v1/foods/search?query=rice&api_key=CLE`
  (clé gratuite), enregistrer la réponse JSON telle quelle.
- Open Food Facts : export CSV/TSV filtré sur le Bénin depuis
  `https://world.openfoodfacts.org/`, ou l'API pour une liste de codes-barres.
- FAO/INFOODS : télécharger la table régionale, puis convertir en CSV avec les
  colonnes ci-dessous (les classeurs INFOODS changent de structure d'une
  édition à l'autre, d'où cette étape manuelle unique).

Colonnes attendues pour le CSV FAO :

```
nom,kcal_100g,proteines_100g,glucides_100g,lipides_100g,ref
Riz parfumé cuit,135,2.8,29,0.3,INFOODS-WAF-001
```

## Lancer la fusion

```bash
python3 tools/import/merge.py \
  --fao  data/fao_afrique_ouest.csv \
  --usda data/usda_search.json \
  --off  data/openfoodfacts_benin.csv
```

Résultat : `app/assets/db/import_extra.json`. Le script :

- normalise les noms (sans accent, minuscules) pour détecter les doublons ;
- écarte les lignes sans calories ou dont les macros contredisent les calories,
  et les **liste** au lieu de les publier ;
- attribue un identifiant stable, unique et lisible ;
- devine un jeu de mesures usuelles à partir du profil nutritionnel, pour que
  l'aliment reste utilisable sans balance.

## Promouvoir un aliment importé

Un aliment importé n'entre dans le catalogue livré qu'après relecture :
l'ajouter à `tools/seeds/foods.py` (avec sa source dans `source`) puis
régénérer. Cela évite qu'une valeur douteuse parte chez tous les utilisateurs.

## Régénérer les données embarquées

```bash
python3 tools/seeds/build_seed.py      # JSON pour l'application
python3 tools/seeds/build_seed_sql.py  # supabase/seed.sql pour le cloud
```

`build_seed.py` refuse de produire quoi que ce soit si un aliment est
incohérent, si un ingrédient de recette pointe vers un aliment inexistant ou si
une unité n'existe pas dans les mesures de l'aliment : c'est la garantie que
« les calories viennent de la base ».

## Tests

```bash
python3 tools/import/test_import.py
```

Vérifie sur des fixtures hors ligne : priorité des sources, fusion des doublons,
rejet et signalement des valeurs incohérentes, unicité des identifiants,
traçabilité de la source.
