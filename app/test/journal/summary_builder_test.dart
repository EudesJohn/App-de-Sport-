/// Bilans du jour, regroupement des repas et détection de restriction (§5).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrisnap/domain/journal/summary_builder.dart';
import 'package:nutrisnap/domain/models/journal.dart';
import 'package:nutrisnap/domain/models/profile.dart';
import 'package:nutrisnap/domain/nutrition/calorie_plan.dart';
import 'package:nutrisnap/domain/nutrition/nutrition_totals.dart';

JournalLine _ligne(String nom, double kcal) => JournalLine(
  foodId: nom.toLowerCase(),
  foodName: nom,
  grams: 100,
  totals: NutritionTotals(kcal: kcal, proteinG: 5, carbsG: 20, fatG: 2),
);

JournalMeal _repas({
  required String id,
  required MealType type,
  required double kcal,
  DateTime? date,
}) => JournalMeal(
  id: id,
  date: date ?? DateTime(2026, 11, 15),
  type: type,
  source: MealSource.manual,
  lines: [_ligne(type.label, kcal)],
);

void main() {
  final jour = DateTime(2026, 11, 15);

  test('le bilan du jour additionne les calories et calcule le reste', () {
    final bilan = buildDailySummary(
      date: jour,
      meals: [
        _repas(id: '1', type: MealType.breakfast, kcal: 400),
        _repas(id: '2', type: MealType.lunch, kcal: 800),
        _repas(
          id: '3',
          type: MealType.dinner,
          kcal: 300,
          date: jour.add(const Duration(days: 1)),
        ),
      ],
      targetKcal: 2000,
      weightKg: 70,
    );

    expect(bilan.consumed.kcal, 1200);
    expect(bilan.remainingKcal, 800);
    expect(bilan.isOverLimit, isFalse);
    expect(bilan.walkGoalMinutes, 0);
  });

  test('un dépassement propose une marche sans jamais sauter de repas', () {
    final bilan = buildDailySummary(
      date: jour,
      meals: [_repas(id: '1', type: MealType.lunch, kcal: 2400)],
      targetKcal: 1800,
      weightKg: 70,
    );

    expect(bilan.isOverLimit, isTrue);
    expect(bilan.excessKcal, 600);
    expect(bilan.walkGoalMinutes, greaterThan(0));
    expect(bilan.walkGoalMinutes, lessThanOrEqualTo(45));
  });

  test('les repas sont regroupés par type dans l\'ordre de la journée', () {
    final groupees = groupByMealType([
      _repas(id: 'diner', type: MealType.dinner, kcal: 500),
      _repas(id: 'petit', type: MealType.breakfast, kcal: 300),
    ]);

    expect(groupees[MealType.breakfast]!.map((r) => r.id), ['petit']);
    expect(groupees[MealType.lunch], isEmpty);
    expect(groupees[MealType.dinner]!.map((r) => r.id), ['diner']);
    expect(MealType.values.map((t) => t.order), [0, 1, 2, 3]);
  });

  test('trois jours très bas déclenchent le message de restriction', () {
    final controle = checkRestrictiveIntake(
      recentDailyKcal: [700, 800, 900],
      sex: Sex.female,
    );
    expect(controle.isConcerning, isTrue);
    expect(controle.message, contains('médecin'));
  });

  test('un seul jour bas ne déclenche pas d\'alerte', () {
    final controle = checkRestrictiveIntake(
      recentDailyKcal: [700, 1500, 1800],
      sex: Sex.female,
    );
    expect(controle.isConcerning, isFalse);
  });
}
