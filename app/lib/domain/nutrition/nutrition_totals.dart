/// Valeurs nutritionnelles d'une portion ou d'une journée, et conversions
/// mesures usuelles → grammes → calories.
library;

import '../models/food.dart';

/// Somme de calories et de macronutriments.
class NutritionTotals {
  const NutritionTotals({
    required this.kcal,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
  });

  static const NutritionTotals zero = NutritionTotals(
    kcal: 0,
    proteinG: 0,
    carbsG: 0,
    fatG: 0,
  );

  final double kcal;
  final double proteinG;
  final double carbsG;
  final double fatG;

  NutritionTotals operator +(NutritionTotals other) => NutritionTotals(
    kcal: kcal + other.kcal,
    proteinG: proteinG + other.proteinG,
    carbsG: carbsG + other.carbsG,
    fatG: fatG + other.fatG,
  );

  NutritionTotals scaled(double factor) => NutritionTotals(
    kcal: kcal * factor,
    proteinG: proteinG * factor,
    carbsG: carbsG * factor,
    fatG: fatG * factor,
  );

  /// Part de chaque macronutriment dans l'apport énergétique (0..1).
  ({double protein, double carbs, double fat}) get energyShares {
    if (kcal <= 0) return (protein: 0, carbs: 0, fat: 0);
    final proteinKcal = proteinG * 4;
    final carbsKcal = carbsG * 4;
    final fatKcal = fatG * 9;
    return (
      protein: proteinKcal / kcal,
      carbs: carbsKcal / kcal,
      fat: fatKcal / kcal,
    );
  }

  Map<String, dynamic> toJson() => {
    'kcal': kcal,
    'proteinG': proteinG,
    'carbsG': carbsG,
    'fatG': fatG,
  };

  factory NutritionTotals.fromJson(Map<String, dynamic> json) =>
      NutritionTotals(
        kcal: (json['kcal'] as num).toDouble(),
        proteinG: (json['proteinG'] as num).toDouble(),
        carbsG: (json['carbsG'] as num).toDouble(),
        fatG: (json['fatG'] as num).toDouble(),
      );
}

/// Résultat du calcul d'une portion : toujours produit par la base d'aliments,
/// jamais par l'IA (§1.5, règle fondamentale).
class PortionCalculation {
  const PortionCalculation({
    required this.food,
    required this.grams,
    required this.totals,
    this.measureLabel,
    this.measureQuantity = 0,
  });

  final Food food;
  final double grams;
  final NutritionTotals totals;

  /// Mesure usuelle utilisée (« bol », « louche »…), si connue.
  final String? measureLabel;

  /// Nombre d'unités de cette mesure (1,5 bol → 1.5).
  final double measureQuantity;

  /// Texte lisible : « 1,5 bol de riz cuit = 375 g = 435 kcal ».
  String get description {
    final buffer = StringBuffer();
    if (measureLabel != null && measureQuantity > 0) {
      buffer.write('${formatQuantity(measureQuantity)} $measureLabel');
      buffer.write(' — ');
    }
    buffer.write('${grams.round()} g');
    buffer.write(' — ${totals.kcal.round()} kcal');
    return buffer.toString();
  }
}

/// Conversions entre mesures usuelles, grammes et calories.
class PortionCalculator {
  const PortionCalculator._();

  /// Calcule une portion à partir d'un nombre de mesures usuelles.
  ///
  /// Exemple : 1,5 bol de riz → 375 g → 435 kcal.
  static PortionCalculation fromMeasure(
    Food food,
    FoodMeasure measure,
    double quantity,
  ) {
    final grams = measure.grams * quantity;
    return PortionCalculation(
      food: food,
      grams: grams,
      totals: totalsForGrams(food, grams),
      measureLabel: measure.label,
      measureQuantity: quantity,
    );
  }

  /// Calcule une portion à partir d'un poids en grammes (mode expert).
  static PortionCalculation fromGrams(Food food, double grams) =>
      PortionCalculation(
        food: food,
        grams: grams,
        totals: totalsForGrams(food, grams),
      );

  static NutritionTotals totalsForGrams(Food food, double grams) =>
      NutritionTotals(
        kcal: food.kcalFor(grams),
        proteinG: food.proteinFor(grams),
        carbsG: food.carbsFor(grams),
        fatG: food.fatFor(grams),
      );

  /// Ajuste une quantité de mesure quand on change le nombre de personnes.
  ///
  /// Les quantités sont arrondies au quart d'unité pour rester réalisables en
  /// cuisine (« 3/4 de louche » plutôt que « 0,73 louche »).
  static double scaleQuantity(
    double baseQuantity,
    int baseServings,
    int newServings,
  ) {
    if (baseServings <= 0) return baseQuantity;
    final scaled = baseQuantity * newServings / baseServings;
    return (scaled * 4).roundToDouble() / 4;
  }
}
