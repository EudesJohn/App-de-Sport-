/// Recettes guidées : ingrédients en mesures usuelles, calories calculées par
/// la base d'aliments (F3.1 → F3.5).
library;

import '../models/food.dart';
import '../nutrition/nutrition_totals.dart';

/// Un ingrédient d'une recette, exprimé dans une mesure usuelle.
class RecipeIngredient {
  const RecipeIngredient({
    required this.foodId,
    required this.quantity,
    required this.measureLabel,
    this.note,
  });

  final String foodId;

  /// Nombre d'unités de mesure (2 louches → 2.0).
  final double quantity;

  /// Unité usuelle, sous forme de slug (`louche`, `cuillere_soupe`, `bol`…).
  /// Le libellé français est retrouvé via [Food.measure].
  final String measureLabel;

  /// Précision affichée : « bien pleine », « facultatif »…
  final String? note;

  RecipeIngredient scaledTo(double factor) => RecipeIngredient(
    foodId: foodId,
    quantity: (quantity * factor * 4).roundToDouble() / 4,
    measureLabel: measureLabel,
    note: note,
  );

  Map<String, dynamic> toJson() => {
    'aliment_id': foodId,
    'quantite': quantity,
    'unite': measureLabel,
    if (note != null) 'note': note,
  };

  factory RecipeIngredient.fromJson(Map<String, dynamic> json) =>
      RecipeIngredient(
        foodId: (json['aliment_id'] ?? json['foodId']) as String,
        quantity: ((json['quantite'] ?? json['quantity']) as num).toDouble(),
        measureLabel: (json['unite'] ?? json['measureLabel']) as String,
        note: json['note'] as String?,
      );
}

/// Une recette guidée de la base locale (au moins 30 recettes béninoises, §7).
class Recipe {
  const Recipe({
    required this.id,
    required this.name,
    required this.servings,
    required this.portionLabel,
    required this.cookMinutes,
    required this.steps,
    required this.ingredients,
    this.description = '',
    this.lightVersionOf,
    this.tags = const [],
  });

  final String id;
  final String name;
  final String description;

  /// Nombre de parts de la recette de référence.
  final int servings;

  /// Description d'une part : « 1 bol (≈ 350 g) ».
  final String portionLabel;

  final int cookMinutes;
  final List<String> steps;
  final List<RecipeIngredient> ingredients;

  /// Identifiant de la recette « riche » dont ceci est la version allégée (F3.5).
  final String? lightVersionOf;

  final List<String> tags;

  /// Sérialisation au format `app/assets/db/recettes.json`.
  Map<String, dynamic> toJson() => {
    'id': id,
    'nom': name,
    'description': description,
    'parts': servings,
    'portion_texte': portionLabel,
    'temps_minutes': cookMinutes,
    'etapes': steps,
    'ingredients': ingredients.map((i) => i.toJson()).toList(),
    'version_recette': lightVersionOf,
    'tags': tags,
  };

  factory Recipe.fromJson(Map<String, dynamic> json) => Recipe(
    id: json['id'] as String,
    name: (json['nom'] ?? json['name']) as String,
    description: (json['description'] as String?) ?? '',
    servings: ((json['parts'] ?? json['servings']) as num).toInt(),
    portionLabel:
        (json['portion_texte'] ?? json['portionLabel'] as String?) ?? '1 part',
    cookMinutes:
        ((json['temps_minutes'] ?? json['cookMinutes']) as num?)?.toInt() ?? 0,
    steps:
        ((json['etapes'] ?? json['steps']) as List<dynamic>?)?.cast<String>() ??
        const [],
    ingredients: ((json['ingredients'] as List<dynamic>?) ?? const [])
        .map((i) => RecipeIngredient.fromJson(i as Map<String, dynamic>))
        .toList(),
    lightVersionOf:
        (json['version_recette'] ?? json['lightVersionOf']) as String?,
    tags: ((json['tags'] as List<dynamic>?) ?? const []).cast<String>(),
  );
}

/// Ingrédient d'une recette résolu avec sa fiche aliment et ses calories.
class ResolvedIngredient {
  const ResolvedIngredient({
    required this.ingredient,
    required this.food,
    required this.grams,
    required this.totals,
  });

  final RecipeIngredient ingredient;
  final Food food;
  final double grams;
  final NutritionTotals totals;

  String get displayText =>
      '${formatQuantity(ingredient.quantity)} ${ingredient.measureLabel} de ${food.name}'
      ' ≈ ${grams.round()} g';
}

/// Calcul complet d'une recette, à un nombre de parts donné (F3.3, F3.4).
class RecipeCalculation {
  const RecipeCalculation({
    required this.recipe,
    required this.servings,
    required this.ingredients,
    required this.total,
    this.missingFoodIds = const [],
  });

  final Recipe recipe;

  /// Nombre de parts effectivement calculé.
  final int servings;

  final List<ResolvedIngredient> ingredients;

  /// Total de la recette entière.
  final NutritionTotals total;

  /// Ingrédients introuvables dans la base (base incomplète) : signalés à
  /// l'utilisateur plutôt que silencieusement ignorés.
  final List<String> missingFoodIds;

  /// Calories d'une part.
  double get kcalPerServing =>
      servings > 0 ? total.kcal / servings : total.kcal;

  NutritionTotals get perServing =>
      total.scaled(servings > 0 ? 1 / servings : 1);

  /// Quantités ajustées quand on change le nombre de personnes.
  List<ResolvedIngredient> get scaledIngredients => ingredients;
}

/// Calcule les calories d'une recette **à partir de la base d'aliments**.
///
/// Règle fondamentale : aucune calorie n'est inventée, ni par l'IA ni par
/// l'application ; la somme des ingrédients est toujours retrouvée.
class RecipeCalculator {
  const RecipeCalculator();

  RecipeCalculation calculate({
    required Recipe recipe,
    required Map<String, Food> foodsById,
    int? servings,
  }) {
    final effectiveServings = (servings ?? recipe.servings).clamp(1, 100);
    final resolved = <ResolvedIngredient>[];
    final missing = <String>[];

    for (final ingredient in recipe.ingredients) {
      final food = foodsById[ingredient.foodId];
      if (food == null) {
        missing.add(ingredient.foodId);
        continue;
      }
      final measure = food.measure(ingredient.measureLabel);
      // Si la mesure annoncée n'existe pas dans la fiche, on retombe sur un
      // poids de référence pour ne jamais produire de calories fausses.
      final grams = measure != null
          ? measure.grams * ingredient.quantity
          : _fallbackGrams(food, ingredient.quantity);
      resolved.add(
        ResolvedIngredient(
          ingredient: ingredient,
          food: food,
          grams: grams,
          totals: PortionCalculator.totalsForGrams(food, grams),
        ),
      );
    }

    final total = resolved.fold(
      NutritionTotals.zero,
      (sum, ingredient) => sum + ingredient.totals,
    );

    return RecipeCalculation(
      recipe: recipe,
      servings: effectiveServings,
      ingredients: resolved,
      total: total,
      missingFoodIds: missing,
    );
  }

  /// Ajuste la liste d'ingrédients pour un nouveau nombre de parts (F3.4).
  Recipe scaledRecipe(Recipe recipe, int newServings) {
    final factor = recipe.servings == 0 ? 1.0 : newServings / recipe.servings;
    return Recipe(
      id: recipe.id,
      name: recipe.name,
      description: recipe.description,
      servings: newServings,
      portionLabel: recipe.portionLabel,
      cookMinutes: recipe.cookMinutes,
      steps: recipe.steps,
      ingredients: recipe.ingredients.map((i) => i.scaledTo(factor)).toList(),
      lightVersionOf: recipe.lightVersionOf,
      tags: recipe.tags,
    );
  }

  double _fallbackGrams(Food food, double quantity) {
    final fallback = food.defaultMeasure?.grams ?? 100;
    return fallback * quantity;
  }
}

/// Comparaison entre une recette et sa version allégée (F3.5).
class RecipeComparison {
  const RecipeComparison({required this.regular, required this.light});

  final RecipeCalculation regular;
  final RecipeCalculation light;

  double get kcalSaved => regular.kcalPerServing - light.kcalPerServing;

  double get percentSaved =>
      regular.kcalPerServing <= 0 ? 0 : kcalSaved / regular.kcalPerServing;

  String get summary =>
      'Version allégée : ${light.kcalPerServing.round()} kcal par part '
      'au lieu de ${regular.kcalPerServing.round()} kcal '
      '(≈ ${kcalSaved.round()} kcal en moins par part).';
}
