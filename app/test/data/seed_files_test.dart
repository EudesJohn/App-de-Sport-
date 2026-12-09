/// Vérifie que les fichiers de données réellement embarqués se chargent dans
/// les modèles et que les calories des recettes se recalculent correctement.
library;

import 'dart:convert';
import 'dart:io';

import 'package:nutrisnap/domain/models/food.dart';
import 'package:nutrisnap/domain/models/recipe.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final alimentsJson =
      jsonDecode(File('assets/db/aliments.json').readAsStringSync())
          as List<dynamic>;
  final recettesJson =
      jsonDecode(File('assets/db/recettes.json').readAsStringSync())
          as List<dynamic>;

  final foods = [
    for (final brut in alimentsJson)
      Food.fromJson(brut as Map<String, dynamic>),
  ];
  final foodsById = {for (final food in foods) food.id: food};
  final recipes = [
    for (final brut in recettesJson)
      Recipe.fromJson(brut as Map<String, dynamic>),
  ];

  group('catalogue embarqué', () {
    test('contient au moins 150 aliments, 50 plats et 30 recettes', () {
      final base = foods.where((f) => !f.isComposedDish).length;
      final plats = foods.length - base;

      expect(base, greaterThanOrEqualTo(150));
      expect(plats, greaterThanOrEqualTo(50));
      expect(recipes.length, greaterThanOrEqualTo(30));
    });

    test('chaque aliment a des valeurs plausibles et des mesures usuelles', () {
      for (final food in foods) {
        expect(food.kcalPer100g, greaterThanOrEqualTo(0), reason: food.id);
        expect(food.kcalPer100g, lessThanOrEqualTo(950), reason: food.id);
        expect(food.measures, isNotEmpty, reason: '${food.id} sans mesure');
        for (final mesure in food.measures) {
          expect(
            mesure.grams,
            greaterThan(0),
            reason: '${food.id}/${mesure.label}',
          );
          expect(
            mesure.unite,
            isNotEmpty,
            reason: '${food.id}/${mesure.label}',
          );
        }
      }
    });

    test('les identifiants sont uniques', () {
      expect(foodsById.length, foods.length);
    });

    test("l'huile suit la règle 1 cuillère à soupe ≈ 13 g ≈ 120 kcal", () {
      final huile = foodsById['huile_arachide']!;
      final cuillere = huile.measure('cuillere_soupe')!;
      expect(cuillere.grams, 13);
      expect(huile.kcalFor(cuillere.grams), closeTo(117, 1));
    });
  });

  group('recettes', () {
    test('tous les ingrédients pointent vers un aliment du catalogue', () {
      for (final recipe in recipes) {
        for (final ingredient in recipe.ingredients) {
          expect(
            foodsById.containsKey(ingredient.foodId),
            isTrue,
            reason: '${recipe.id} → ${ingredient.foodId}',
          );
        }
      }
    });

    test('les unités des recettes existent dans les mesures de l\'aliment', () {
      for (final recipe in recipes) {
        for (final ingredient in recipe.ingredients) {
          final food = foodsById[ingredient.foodId]!;
          expect(
            food.measure(ingredient.measureLabel),
            isNotNull,
            reason:
                '${recipe.id}/${ingredient.foodId}/${ingredient.measureLabel}',
          );
        }
      }
    });

    test('les calories par part sont calculées par la base et réalistes', () {
      const calculator = RecipeCalculator();
      for (final recipe in recipes) {
        final calc = calculator.calculate(recipe: recipe, foodsById: foodsById);
        expect(calc.missingFoodIds, isEmpty, reason: recipe.id);
        expect(calc.kcalPerServing, greaterThan(0), reason: recipe.id);
        expect(calc.kcalPerServing, lessThan(700), reason: recipe.id);
      }
    });

    test('les versions allégées sont moins caloriques que leur original', () {
      const calculator = RecipeCalculator();
      final parId = {for (final r in recipes) r.id: r};
      var comparees = 0;

      for (final recipe in recipes) {
        final originalId = recipe.lightVersionOf;
        if (originalId == null) continue;
        final original = parId[originalId];
        expect(
          original,
          isNotNull,
          reason: '${recipe.id} → $originalId absent',
        );

        final kcalLegere = calculator
            .calculate(recipe: recipe, foodsById: foodsById)
            .kcalPerServing;
        final kcalOriginale = calculator
            .calculate(recipe: original!, foodsById: foodsById)
            .kcalPerServing;

        expect(
          kcalLegere,
          lessThan(kcalOriginale),
          reason: '${recipe.id} ($kcalLegere) >= $originalId ($kcalOriginale)',
        );
        comparees++;
      }

      expect(comparees, greaterThanOrEqualTo(4));
    });
  });
}
