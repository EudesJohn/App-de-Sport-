/// Chargement du catalogue embarqué (aliments + recettes).
///
/// Les fichiers JSON sont générés par `tools/seeds/build_seed.py` : ils
/// contiennent les mesures usuelles et les quantités, jamais les calories des
/// recettes (recalculées à l'affichage).
library;

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../domain/catalog/food_catalog.dart';
import '../domain/models/food.dart';
import '../domain/models/recipe.dart';

/// Tout ce dont l'écran « Mes vivres » a besoin, chargé une seule fois.
class CatalogueLocal {
  const CatalogueLocal({
    required this.catalog,
    required this.recipes,
    required this.foodsById,
  });

  final FoodCatalog catalog;
  final List<Recipe> recipes;
  final Map<String, Food> foodsById;

  static Future<CatalogueLocal> charger() async {
    final alimentsBruts =
        jsonDecode(await rootBundle.loadString('assets/db/aliments.json'))
            as List<dynamic>;
    final recettesBrutes =
        jsonDecode(await rootBundle.loadString('assets/db/recettes.json'))
            as List<dynamic>;

    final foods = [
      for (final brut in alimentsBruts)
        Food.fromJson(brut as Map<String, dynamic>),
    ];
    final recipes = [
      for (final brut in recettesBrutes)
        Recipe.fromJson(brut as Map<String, dynamic>),
    ];

    return CatalogueLocal(
      catalog: FoodCatalog(foods: foods, version: 1),
      recipes: recipes,
      foodsById: {for (final food in foods) food.id: food},
    );
  }
}

/// Identifiants des vivres proposés dans la sélection rapide : ce qu'on
/// trouve réellement dans une cuisine béninoise, pas les 262 aliments.
const List<String> alimentsCourants = [
  'riz_blanc_cru',
  'farine_mais',
  'gari',
  'igname_fraiche',
  'manioc_frais',
  'plantain_mur',
  'haricot_rouge_sec',
  'niebe_sec',
  'tomate',
  'oignon',
  'piment_frais',
  'huile_palme_rouge',
  'huile_arachide',
  'poisson_fume',
  'tilapia_frais',
  'poulet_cuisse',
  'oeuf',
  'feuilles_lalo',
  'gombo',
  'arachide_grillee',
  'pate_arachide',
  'lait_vache',
  'sel',
  'cube_bouillon',
];
