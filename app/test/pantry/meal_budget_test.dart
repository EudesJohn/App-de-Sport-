import 'package:nutrisnap/domain/pantry/meal_budget.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const fitter = MealFitter();

  MealBudget budget({
    double objectif = 1800,
    double consomme = 900,
    double plancher = 1200,
  }) => MealBudget(
    objectifKcal: objectif,
    consommeKcal: consomme,
    plancherKcal: plancher,
  );

  group('budget du jour', () {
    test('calcule ce qu\'il reste à manger', () {
      expect(budget().restant, 900);
      expect(budget(consomme: 500).restant, 1300);
    });

    test('ne descend jamais sous zéro quand l\'objectif est dépassé', () {
      expect(budget(consomme: 2100).restant, 0);
      expect(budget(consomme: 2100).objectifAtteint, isTrue);
    });

    test('connaît le minimum de sécurité encore à couvrir', () {
      expect(budget(consomme: 600).minimumRestant, 600);
      expect(budget(consomme: 1300).minimumRestant, 0);
    });
  });

  group('verdict d\'un plat', () {
    test('un plat qui rentre dans le reste est accepté tel quel', () {
      final verdict = fitter.evaluer(kcalParPart: 700, budget: budget());
      expect(verdict.verdict, FitVerdict.rentre);
      expect(verdict.facteurPortion, 1);
      expect(verdict.rentreDansLeBudget, isTrue);
    });

    test('une demi-part est proposée quand le plat complet dépasse', () {
      final verdict = fitter.evaluer(kcalParPart: 1200, budget: budget());
      expect(verdict.verdict, FitVerdict.portionReduite);
      expect(verdict.facteurPortion, 0.5);
      expect(verdict.kcalPortion, 600);
      // La demi-part ne doit pas faire passer la journée sous le plancher.
      expect(900 + verdict.kcalPortion, greaterThanOrEqualTo(1200));
    });

    test('la version allégée est proposée avant de réduire la portion', () {
      final verdict = fitter.evaluer(
        kcalParPart: 1200,
        budget: budget(consomme: 1300),
        kcalVersionLegere: 450,
      );
      expect(verdict.verdict, FitVerdict.versionLegere);
      expect(verdict.kcalPortion, 450);
      expect(verdict.message, contains('allégée'));
    });

    test(
      'un plat trop lourd invite à une petite portion, jamais à sauter le repas',
      () {
        final verdict = fitter.evaluer(
          kcalParPart: 1500,
          budget: budget(consomme: 1300),
        );
        expect(verdict.verdict, FitVerdict.tropLourd);
        expect(verdict.rentreDansLeBudget, isFalse);
        expect(verdict.message.toLowerCase(), contains('petite portion'));
        expect(verdict.message.toLowerCase(), isNot(contains('saute')));
      },
    );

    test('un repas trop léger est signalé au lieu d\'être félicité', () {
      final verdict = fitter.evaluer(
        kcalParPart: 200,
        budget: budget(consomme: 300, objectif: 2000),
      );
      expect(verdict.verdict, FitVerdict.insuffisant);
      expect(verdict.message, contains('kcal'));
      expect(verdict.message.toLowerCase(), contains('ajoute'));
    });

    test('jamais de portion nulle, même très contraint', () {
      for (final kcal in [50.0, 400.0, 900.0, 2000.0]) {
        final verdict = fitter.evaluer(
          kcalParPart: kcal,
          budget: budget(consomme: 1700),
        );
        expect(verdict.facteurPortion, greaterThan(0));
      }
    });
  });
}
