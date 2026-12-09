/// Règles de calcul et de sécurité de l'objectif calorique (§5, §6.5).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrisnap/domain/models/profile.dart';
import 'package:nutrisnap/domain/nutrition/calorie_plan.dart';

UserProfile _profil({
  Sex sex = Sex.female,
  int age = 30,
  double taille = 170,
  double poids = 75,
  double cible = 68,
  ActivityLevel activite = ActivityLevel.light,
  double rythme = 0.5,
  bool enceinte = false,
  bool maladie = false,
}) => UserProfile(
  id: 'test',
  sex: sex,
  ageYears: age,
  heightCm: taille,
  weightKg: poids,
  targetWeightKg: cible,
  activity: activite,
  desiredRateKgPerWeek: rythme,
  pregnantOrBreastfeeding: enceinte,
  hasChronicCondition: maladie,
);

void main() {
  const calculateur = CaloriePlanCalculator();

  test('le métabolisme de base suit Mifflin-St Jeor', () {
    expect(
      CaloriePlanCalculator.bmr(
        sex: Sex.female,
        weightKg: 60,
        heightCm: 165,
        ageYears: 30,
      ),
      closeTo(1320.25, 0.01),
    );
    expect(
      CaloriePlanCalculator.bmr(
        sex: Sex.male,
        weightKg: 60,
        heightCm: 165,
        ageYears: 30,
      ),
      closeTo(1486.25, 0.01),
    );
  });

  test('un profil adulte obtient un objectif et une durée estimée', () {
    final resultat = calculateur.compute(_profil());
    expect(resultat, isA<CaloriePlanReady>());

    final plan = (resultat as CaloriePlanReady).plan;
    expect(plan.targetKcal, greaterThanOrEqualTo(minKcalFemale));
    expect(plan.deficitKcal, closeTo(550, 1));
    expect(plan.estimatedWeeks, greaterThan(0));
    expect(plan.effectiveRateKgPerWeek, closeTo(0.5, 0.01));
    // Aucun avertissement pour un profil sans risque.
    expect(resultat.warnings, isEmpty);
  });

  test('le seuil de sécurité prime sur la perte demandée', () {
    final resultat = calculateur.compute(
      _profil(
        taille: 150,
        poids: 45,
        cible: 44,
        age: 60,
        activite: ActivityLevel.sedentary,
      ),
    );
    final plan = (resultat as CaloriePlanReady).plan;
    expect(plan.targetKcal, minKcalFemale);
    expect(plan.safetyFloorApplied, isTrue);
    expect(plan.deficitKcal, 0);
    expect(resultat.warnings, isNotEmpty);
  });

  test('un mineur est refusé avec une explication', () {
    final resultat = calculateur.compute(_profil(age: 16));
    expect(resultat, isA<CaloriePlanRefused>());
    final refus = resultat as CaloriePlanRefused;
    expect(refus.title, contains('adultes'));
    expect(refus.suggestion, isNotNull);
  });

  test('un poids cible avec IMC dangereux est refusé', () {
    final resultat = calculateur.compute(
      _profil(taille: 180, poids: 50, cible: 45),
    );
    expect(resultat, isA<CaloriePlanRefused>());
    expect((resultat as CaloriePlanRefused).title, contains('trop bas'));
  });

  test('une perte de plus de 1 kg par semaine est refusée', () {
    final resultat = calculateur.compute(_profil(rythme: 1.5));
    expect(resultat, isA<CaloriePlanRefused>());
    expect((resultat as CaloriePlanRefused).title, contains('rapide'));
  });

  test('grossesse et maladie chronique ajoutent un avertissement', () {
    final resultat = calculateur.compute(
      _profil(enceinte: true, maladie: true),
    );
    expect(resultat, isA<CaloriePlanReady>());
    expect(resultat.warnings.length, 2);
  });
}
