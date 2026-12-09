/// Calcul de l'objectif calorique journalier et règles de sécurité santé
/// (cf. cahier des charges §3.1 et §5).
library;

import 'dart:math' as math;

import '../models/profile.dart';

/// Énergie contenue dans 1 kg de masse grasse (approximation usuelle).
/// 7 700 kcal / 7 jours ≈ 1 100 kcal par jour pour 1 kg par semaine, soit
/// ≈ 550 kcal/jour pour 0,5 kg/semaine (le cahier des charges parle
/// d'« environ 500 kcal »).
const double kcalPerKgBodyFat = 7700;

/// Seuils minimaux de sécurité (F1.5).
const double minKcalFemale = 1200;
const double minKcalMale = 1500;

/// Rythmes de perte acceptés (F1.4) : jamais plus de 1 kg par semaine.
const double minRateKgPerWeek = 0.25;
const double maxRateKgPerWeek = 1.0;

/// Âge minimal (F1.6).
const int minimumAgeYears = 18;

/// IMC cible en dessous duquel l'application refuse d'accompagner (§5).
const double minSafeTargetBmi = 18.5;

/// Résultat du calcul : soit un objectif, soit un refus expliqué.
sealed class CaloriePlanOutcome {
  const CaloriePlanOutcome({required this.warnings});

  /// Messages de prudence à afficher à l'utilisateur (santé, seuil de sécurité).
  final List<String> warnings;
}

/// Objectif calculé, prêt à être affiché.
final class CaloriePlanReady extends CaloriePlanOutcome {
  const CaloriePlanReady({required this.plan, super.warnings = const []});

  final CaloriePlan plan;
}

/// Objectif refusé : l'application explique pourquoi et propose une alternative.
final class CaloriePlanRefused extends CaloriePlanOutcome {
  const CaloriePlanRefused({
    required this.title,
    required this.explanation,
    this.suggestion,
    super.warnings = const [],
  });

  final String title;
  final String explanation;

  /// Alternative proposée (« viser au maximum 1 kg par semaine »).
  final String? suggestion;
}

/// Détail du calcul, conservé pour l'affichage « comment c'est calculé ».
class CaloriePlan {
  const CaloriePlan({
    required this.bmr,
    required this.maintenanceKcal,
    required this.deficitKcal,
    required this.targetKcal,
    required this.effectiveRateKgPerWeek,
    required this.estimatedWeeks,
    required this.safetyFloorKcal,
    required this.safetyFloorApplied,
  });

  /// Métabolisme de base (Mifflin-St Jeor), en kcal.
  final double bmr;

  /// Besoin journalier = BMR × coefficient d'activité.
  final double maintenanceKcal;

  /// Déficit réellement appliqué (peut être réduit par le seuil de sécurité).
  final double deficitKcal;

  /// Objectif calorique journalier.
  final double targetKcal;

  /// Rythme effectif de perte, en kg/semaine.
  final double effectiveRateKgPerWeek;

  /// Durée estimée pour atteindre le poids cible, en semaines.
  final double estimatedWeeks;

  /// Seuil minimal appliqué (1 200 kcal femme, 1 500 kcal homme).
  final double safetyFloorKcal;

  /// Vrai si le seuil de sécurité a réduit le déficit demandé.
  final bool safetyFloorApplied;

  /// Date estimée d'atteinte de l'objectif.
  DateTime estimatedTargetDate(DateTime from) =>
      from.add(Duration(days: (estimatedWeeks * 7).round()));
}

/// Moteur de calcul de l'objectif calorique.
class CaloriePlanCalculator {
  const CaloriePlanCalculator();

  /// Métabolisme de base – formule de Mifflin-St Jeor (§6.5).
  static double bmr({
    required Sex sex,
    required double weightKg,
    required double heightCm,
    required int ageYears,
  }) {
    final base = 10 * weightKg + 6.25 * heightCm - 5 * ageYears;
    return sex == Sex.male ? base + 5 : base - 161;
  }

  /// Besoin journalier d'entretien (BMR × coefficient d'activité).
  static double maintenance({
    required Sex sex,
    required double weightKg,
    required double heightCm,
    required int ageYears,
    required ActivityLevel activity,
  }) {
    return bmr(
          sex: sex,
          weightKg: weightKg,
          heightCm: heightCm,
          ageYears: ageYears,
        ) *
        activity.factor;
  }

  /// Déficit journalier correspondant à un rythme de perte en kg/semaine.
  static double deficitForRate(double rateKgPerWeek) =>
      rateKgPerWeek * kcalPerKgBodyFat / 7;

  /// Calcule l'objectif d'un profil en appliquant toutes les règles de sécurité.
  CaloriePlanOutcome compute(UserProfile profile) {
    final warnings = <String>[];

    // F1.6 – inscription interdite aux mineurs.
    if (profile.ageYears < minimumAgeYears) {
      return CaloriePlanRefused(
        title: 'Application réservée aux adultes',
        explanation:
            'NutriSnap ne peut pas être utilisé avant 18 ans : la croissance '
            'modifie les besoins en énergie et une perte de poids doit être '
            'suivie par un médecin.',
        suggestion:
            'Parle de ton alimentation avec un professionnel de santé. '
            'NutriSnap sera là à tes 18 ans.',
        warnings: const [],
      );
    }

    // Validation des mesures : on refuse plutôt que de calculer au hasard.
    if (profile.heightCm < 100 || profile.heightCm > 230) {
      return const CaloriePlanRefused(
        title: 'Taille invalide',
        explanation: 'La taille doit être comprise entre 100 cm et 230 cm.',
      );
    }
    if (profile.weightKg < 30 || profile.weightKg > 350) {
      return const CaloriePlanRefused(
        title: 'Poids invalide',
        explanation: 'Le poids doit être compris entre 30 kg et 350 kg.',
      );
    }

    // §5 – objectif de poids trop bas : refus d'accompagner un régime dangereux.
    if (profile.targetBmi < minSafeTargetBmi) {
      return CaloriePlanRefused(
        title: 'Objectif trop bas pour être suivi',
        explanation:
            'Avec ${profile.targetWeightKg.toStringAsFixed(1)} kg, ton indice de '
            'masse corporelle visé serait de ${profile.targetBmi.toStringAsFixed(1)} '
            '(minimum conseillé : ${minSafeTargetBmi.toStringAsFixed(1)}). '
            'Un poids aussi bas met la santé en danger : NutriSnap ne peut pas '
            'accompagner ce régime.',
        suggestion:
            'Choisis un poids cible qui correspond à un IMC d\'au moins 18,5, '
            'ou parle-en à un professionnel de santé.',
      );
    }

    // F1.4 – refus d'un objectif de perte trop rapide.
    if (profile.desiredRateKgPerWeek > maxRateKgPerWeek) {
      return CaloriePlanRefused(
        title: 'Perte trop rapide',
        explanation:
            'Perdre plus de ${formatRate(maxRateKgPerWeek)} kg par semaine '
            'n\'est pas sain : on reprend souvent le poids perdu et on fatigue '
            'le corps. NutriSnap limite la perte à 0,5 – 1 kg par semaine.',
        suggestion:
            'Réessaie avec un rythme de ${formatRate(maxRateKgPerWeek)} kg par semaine maximum.',
      );
    }

    // Un poids cible supérieur au poids actuel : ce n'est pas une perte de poids.
    if (profile.targetWeightKg > profile.weightKg) {
      return const CaloriePlanRefused(
        title: 'Poids cible incorrect',
        explanation:
            'Le poids cible doit être inférieur à ton poids actuel. '
            'Modifie ton poids cible pour continuer.',
      );
    }

    if (profile.pregnantOrBreastfeeding) {
      warnings.add(
        'Grossesse ou allaitement : ne cherche pas à perdre du poids sans avis '
        'médical. Parle de ton objectif à ton médecin ou à ta sage-femme.',
      );
    }
    if (profile.hasChronicCondition) {
      warnings.add(
        'Tu as déclaré une maladie chronique (diabète, maladie rénale…) : '
        'demande à ton médecin quel apport est adapté à ton cas.',
      );
    }

    final bmrValue = bmr(
      sex: profile.sex,
      weightKg: profile.weightKg,
      heightCm: profile.heightCm,
      ageYears: profile.ageYears,
    );
    final maintenanceKcal = bmrValue * profile.activity.factor;

    final safetyFloorKcal = profile.sex == Sex.female
        ? minKcalFemale
        : minKcalMale;

    // Le seuil de sécurité prime toujours sur la rapidité souhaitée (F1.5).
    final requestedDeficit = deficitForRate(profile.desiredRateKgPerWeek);
    final maxAllowedDeficit = math.max(0.0, maintenanceKcal - safetyFloorKcal);
    final appliedDeficit = math.min(requestedDeficit, maxAllowedDeficit);
    final safetyFloorApplied = appliedDeficit < requestedDeficit - 1;

    final targetKcal = math.max(
      safetyFloorKcal,
      maintenanceKcal - appliedDeficit,
    );

    if (safetyFloorApplied) {
      warnings.add(
        'Ton objectif a été ralenti pour rester au-dessus du seuil de sécurité '
        'de ${safetyFloorKcal.round()} kcal par jour. Une perte plus lente mais '
        'durable est préférable.',
      );
    }

    final effectiveRate = appliedDeficit * 7 / kcalPerKgBodyFat;
    final estimatedWeeks = effectiveRate <= 0
        ? 0.0
        : profile.weightToLoseKg / effectiveRate;

    if (effectiveRate <= 0) {
      warnings.add(
        'Ton poids actuel est déjà au niveau de ton poids cible : conservons ce '
        'résultat plutôt que de chercher à perdre davantage.',
      );
    }

    if (profile.bmi < minSafeTargetBmi) {
      warnings.add(
        'Ton poids actuel correspond déjà à un IMC bas '
        '(${profile.bmi.toStringAsFixed(1)}). Perdre encore du poids n\'est pas '
        'recommandé : parle-en à un professionnel de santé.',
      );
    }

    return CaloriePlanReady(
      plan: CaloriePlan(
        bmr: bmrValue,
        maintenanceKcal: maintenanceKcal,
        deficitKcal: appliedDeficit,
        targetKcal: targetKcal,
        effectiveRateKgPerWeek: effectiveRate,
        estimatedWeeks: estimatedWeeks,
        safetyFloorKcal: safetyFloorKcal,
        safetyFloorApplied: safetyFloorApplied,
      ),
      warnings: warnings,
    );
  }

  static String formatRate(double rate) {
    final text = rate.toStringAsFixed(2);
    return text
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }
}

/// Signalement de comportements à risque (§5) : apports très faibles répétés.
class RestrictionCheck {
  const RestrictionCheck({required this.isConcerning, required this.message});

  final bool isConcerning;
  final String message;
}

/// Analyse les apports des derniers jours pour détecter une restriction sévère.
///
/// Le contrôle est volontairement prudent : il ne bloque rien, il propose de
/// parler à un professionnel de santé et rappelle le seuil de sécurité.
RestrictionCheck checkRestrictiveIntake({
  required List<double> recentDailyKcal,
  required Sex sex,
}) {
  final floor = sex == Sex.female ? minKcalFemale : minKcalMale;
  final lowDays = recentDailyKcal
      .where((kcal) => kcal > 0 && kcal < floor * 0.8)
      .length;

  if (lowDays >= 3) {
    return RestrictionCheck(
      isConcerning: true,
      message:
          'Tes apports ont été très bas $lowDays jours récemment. Manger trop peu '
          'ralentit la perte de poids et fatigue le corps. Ne saute pas de repas '
          'pour compenser : si cela se répète, parle-en à un médecin ou à un '
          'nutritionniste.',
    );
  }
  return const RestrictionCheck(
    isConcerning: false,
    message:
        'Tes apports restent dans une zone raisonnable. Continue comme ça.',
  );
}
