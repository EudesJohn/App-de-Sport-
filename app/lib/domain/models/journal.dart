/// Journal alimentaire : repas, lignes de repas, bilan du jour et de la semaine
/// (cf. cahier des charges §3.5).
library;

import '../nutrition/nutrition_totals.dart';

/// Type de repas (F5.2).
enum MealType {
  breakfast('Petit-déjeuner'),
  lunch('Déjeuner'),
  dinner('Dîner'),
  snack('Collation');

  const MealType(this.label);
  final String label;

  /// Position d'affichage dans la journée.
  int get order => index;
}

/// Origine d'un repas (F4.9, F3.9, F8.3).
enum MealSource {
  photo('Photo'),
  recipe('Recette'),
  manual('Saisie manuelle'),
  lightMode('Choix dans la liste');

  const MealSource(this.label);
  final String label;
}

/// Une ligne de repas : un aliment et sa quantité, avec les valeurs
/// nutritionnelles figées au moment de la saisie.
///
/// On conserve ces valeurs pour que l'historique ne change pas si la base
/// d'aliments est mise à jour à distance (F2.5).
class JournalLine {
  const JournalLine({
    required this.foodId,
    required this.foodName,
    required this.grams,
    required this.totals,
    this.measureLabel,
    this.measureQuantity = 0,
    this.portionLabel,
    this.isCustomFood = false,
  });

  final String foodId;
  final String foodName;
  final double grams;
  final NutritionTotals totals;
  final String? measureLabel;
  final double measureQuantity;

  /// Portion déjà formatée (« 1 part », « 1 bol »), utilisée pour les recettes.
  final String? portionLabel;

  final bool isCustomFood;

  String get quantityText {
    if (portionLabel != null && portionLabel!.isNotEmpty) return portionLabel!;
    if (measureLabel != null && measureQuantity > 0) {
      final quantity = measureQuantity == measureQuantity.roundToDouble()
          ? measureQuantity.toStringAsFixed(0)
          : measureQuantity.toStringAsFixed(1).replaceAll('.', ',');
      return '$quantity $measureLabel';
    }
    return '1 portion';
  }

  JournalLine copyWith({
    double? grams,
    NutritionTotals? totals,
    double? measureQuantity,
  }) => JournalLine(
    foodId: foodId,
    foodName: foodName,
    grams: grams ?? this.grams,
    totals: totals ?? this.totals,
    measureLabel: measureLabel,
    measureQuantity: measureQuantity ?? this.measureQuantity,
    portionLabel: portionLabel,
    isCustomFood: isCustomFood,
  );

  Map<String, dynamic> toJson() => {
    'foodId': foodId,
    'foodName': foodName,
    'grams': grams,
    'totals': totals.toJson(),
    'measureLabel': measureLabel,
    'measureQuantity': measureQuantity,
    'portionLabel': portionLabel,
    'isCustomFood': isCustomFood,
  };

  factory JournalLine.fromJson(Map<String, dynamic> json) => JournalLine(
    foodId: json['foodId'] as String,
    foodName: json['foodName'] as String,
    grams: (json['grams'] as num).toDouble(),
    totals: NutritionTotals.fromJson(json['totals'] as Map<String, dynamic>),
    measureLabel: json['measureLabel'] as String?,
    measureQuantity: (json['measureQuantity'] as num?)?.toDouble() ?? 0,
    portionLabel: json['portionLabel'] as String?,
    isCustomFood: json['isCustomFood'] as bool? ?? false,
  );
}

/// Un repas du journal.
class JournalMeal {
  const JournalMeal({
    required this.id,
    required this.date,
    required this.type,
    required this.source,
    required this.lines,
    this.syncedAt,
  });

  final String id;

  /// Jour concerné (heure ignorée).
  final DateTime date;
  final MealType type;
  final MealSource source;
  final List<JournalLine> lines;

  /// Date de dernière synchronisation cloud, null si encore local (F8.2).
  final DateTime? syncedAt;

  NutritionTotals get totals =>
      lines.fold(NutritionTotals.zero, (sum, line) => sum + line.totals);

  bool get isSynced => syncedAt != null;

  JournalMeal copyWith({
    List<JournalLine>? lines,
    MealType? type,
    MealSource? source,
    DateTime? syncedAt,
  }) => JournalMeal(
    id: id,
    date: date,
    type: type ?? this.type,
    source: source ?? this.source,
    lines: lines ?? this.lines,
    syncedAt: syncedAt ?? this.syncedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': DateTime(date.year, date.month, date.day).toIso8601String(),
    'type': type.name,
    'source': source.name,
    'lines': lines.map((l) => l.toJson()).toList(),
  };

  factory JournalMeal.fromJson(Map<String, dynamic> json) => JournalMeal(
    id: json['id'] as String,
    date: DateTime.parse(json['date'] as String),
    type: MealType.values.byName(json['type'] as String),
    source: MealSource.values.byName(json['source'] as String),
    lines: ((json['lines'] as List<dynamic>?) ?? const [])
        .map((l) => JournalLine.fromJson(l as Map<String, dynamic>))
        .toList(),
  );
}

/// Bilan d'une journée, affiché sur le tableau de bord (F5.1).
class DailySummary {
  const DailySummary({
    required this.date,
    required this.consumed,
    required this.targetKcal,
    required this.waterGlasses,
    required this.walkedMinutes,
    required this.walkedKcal,
    required this.walkGoalMinutes,
  });

  final DateTime date;
  final NutritionTotals consumed;
  final double targetKcal;
  final int waterGlasses;
  final int walkedMinutes;
  final double walkedKcal;

  /// Objectif de marche proposé pour compenser un excès, en minutes.
  final int walkGoalMinutes;

  /// Calories restantes ; négatif si la limite est dépassée.
  double get remainingKcal => targetKcal - consumed.kcal;

  double get excessKcal =>
      consumed.kcal > targetKcal ? consumed.kcal - targetKcal : 0;

  bool get isOverLimit => excessKcal > 0;

  double get progress =>
      targetKcal <= 0 ? 0 : (consumed.kcal / targetKcal).clamp(0, 1.5);
}

/// Bilan hebdomadaire (F5.6).
class WeeklySummary {
  const WeeklySummary({
    required this.days,
    required this.averageKcal,
    required this.successfulDays,
    required this.totalDays,
    required this.weightChangeKg,
    required this.averageWaterGlasses,
    required this.walkedMinutes,
  });

  final List<DailySummary> days;
  final double averageKcal;

  /// Jours où la limite a été respectée.
  final int successfulDays;

  /// Jours effectivement suivis (au moins un repas enregistré).
  final int totalDays;

  /// Variation de poids sur la semaine (négatif = perte).
  final double? weightChangeKg;

  final double averageWaterGlasses;
  final int walkedMinutes;

  String get comment {
    if (totalDays == 0) {
      return 'Aucun repas enregistré cette semaine. Un seul repas noté par jour '
          'suffit pour reprendre le suivi.';
    }
    final rate = successfulDays / totalDays;
    if (rate >= 0.8) {
      return 'Très bonne semaine : tu as tenu ton objectif presque tous les jours.';
    }
    if (rate >= 0.5) {
      return 'Bonne semaine. Continue sans te priver : la régularité compte plus que la perfection.';
    }
    return 'Semaine difficile. Ne saute pas de repas pour te rattraper : '
        'reprends simplement le suivi dès aujourd\'hui.';
  }
}
