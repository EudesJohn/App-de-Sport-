/// Construction des bilans du jour et de la semaine (F5.1, F5.6).
library;

import '../models/body_tracking.dart';
import '../models/journal.dart';
import '../nutrition/nutrition_totals.dart';
import '../nutrition/walking.dart';

/// Même jour, heure ignorée.
DateTime dayOnly(DateTime date) => DateTime(date.year, date.month, date.day);

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Regroupe les repas par type, dans l'ordre petit-déjeuner → collation.
Map<MealType, List<JournalMeal>> groupByMealType(List<JournalMeal> meals) {
  final result = <MealType, List<JournalMeal>>{
    for (final type in MealType.values) type: <JournalMeal>[],
  };
  for (final meal in meals) {
    result[meal.type]!.add(meal);
  }
  return result;
}

/// Construit le tableau de bord d'une journée.
DailySummary buildDailySummary({
  required DateTime date,
  required List<JournalMeal> meals,
  required double targetKcal,
  required double weightKg,
  int waterGlasses = 0,
  List<WalkEntry> walks = const [],
}) {
  final day = dayOnly(date);
  final dayMeals = meals.where((meal) => isSameDay(meal.date, day));
  final consumed = dayMeals.fold(
    NutritionTotals.zero,
    (sum, meal) => sum + meal.totals,
  );
  final dayWalks = walks.where((walk) => isSameDay(walk.date, day));
  final walkedMinutes = dayWalks.fold(0, (sum, walk) => sum + walk.minutes);
  final walkedKcal = dayWalks.fold(0.0, (sum, walk) => sum + walk.kcalBurned);

  const calculator = WalkCompensationCalculator();
  final suggestion = calculator.suggest(
    excessKcal: consumed.kcal > targetKcal ? consumed.kcal - targetKcal : 0,
    weightKg: weightKg,
  );

  return DailySummary(
    date: day,
    consumed: consumed,
    targetKcal: targetKcal,
    waterGlasses: waterGlasses,
    walkedMinutes: walkedMinutes,
    walkedKcal: walkedKcal,
    walkGoalMinutes: suggestion.minutes,
  );
}

/// Construit le bilan des 7 derniers jours (F5.6).
WeeklySummary buildWeeklySummary({
  required DateTime endDate,
  required List<JournalMeal> meals,
  required List<WeightEntry> weights,
  required double targetKcal,
  required double weightKg,
  List<WaterEntry> water = const [],
  List<WalkEntry> walks = const [],
  List<DailySummary>? dailySummaries,
}) {
  final end = dayOnly(endDate);
  final start = end.subtract(const Duration(days: 6));

  final days =
      dailySummaries ??
      List<DailySummary>.generate(7, (index) {
        final day = start.add(Duration(days: index));
        final waterForDay = water.where((w) => isSameDay(w.date, day));
        return buildDailySummary(
          date: day,
          meals: meals,
          targetKcal: targetKcal,
          weightKg: weightKg,
          waterGlasses: waterForDay.isEmpty ? 0 : waterForDay.last.glasses,
          walks: walks,
        );
      });

  final trackedDays = days.where((day) => day.consumed.kcal > 0).toList();
  final averageKcal = trackedDays.isEmpty
      ? 0.0
      : trackedDays.fold(0.0, (sum, day) => sum + day.consumed.kcal) /
            trackedDays.length;
  final successfulDays = trackedDays.where((day) => !day.isOverLimit).length;
  final averageWater = days.isEmpty
      ? 0.0
      : days.fold(0, (sum, day) => sum + day.waterGlasses) / days.length;
  final walkMinutes = days.fold(0, (sum, day) => sum + day.walkedMinutes);

  final weekWeights =
      weights
          .where(
            (w) =>
                !dayOnly(w.date).isBefore(start) &&
                !dayOnly(w.date).isAfter(end),
          )
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));

  double? weightChangeKg;
  if (weekWeights.length >= 2) {
    weightChangeKg = weekWeights.last.weightKg - weekWeights.first.weightKg;
  }

  return WeeklySummary(
    days: days,
    averageKcal: averageKcal,
    successfulDays: successfulDays,
    totalDays: trackedDays.length,
    weightChangeKg: weightChangeKg,
    averageWaterGlasses: averageWater,
    walkedMinutes: walkMinutes,
  );
}
