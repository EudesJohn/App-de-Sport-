/// Profil utilisateur et niveaux d'activité (cf. cahier des charges §3.1).
library;

import 'dart:math' as math;

/// Sexe biologique, utilisé uniquement pour la formule de Mifflin-St Jeor.
enum Sex {
  female('Femme'),
  male('Homme');

  const Sex(this.label);
  final String label;
}

/// Niveau d'activité et son coefficient multiplicateur (§6.5).
enum ActivityLevel {
  sedentary('Sédentaire', 'Peu de marche, travail assis', 1.2),
  light('Légère', 'Marche quotidienne, tâches ménagères', 1.375),
  moderate('Modérée', 'Travail physique ou marche longue', 1.55);

  const ActivityLevel(this.label, this.description, this.factor);

  final String label;
  final String description;
  final double factor;
}

/// Profil saisi à l'inscription puis modifiable (F1.2, F1.7).
class UserProfile {
  const UserProfile({
    required this.id,
    this.displayName = '',
    required this.sex,
    required this.ageYears,
    required this.heightCm,
    required this.weightKg,
    required this.targetWeightKg,
    required this.activity,
    required this.desiredRateKgPerWeek,
    this.pregnantOrBreastfeeding = false,
    this.hasChronicCondition = false,
  });

  final String id;
  final String displayName;
  final Sex sex;
  final int ageYears;
  final double heightCm;
  final double weightKg;
  final double targetWeightKg;
  final ActivityLevel activity;

  /// Rythme souhaité de perte, en kg par semaine.
  final double desiredRateKgPerWeek;

  /// Femme enceinte ou allaitante : avertissement médical (§5).
  final bool pregnantOrBreastfeeding;

  /// Maladie chronique déclarée (diabète, maladie rénale…) : avertissement (§5).
  final bool hasChronicCondition;

  /// Indice de masse corporelle actuel.
  double get bmi => bmiFor(weightKg, heightCm);

  /// IMC visé.
  double get targetBmi => bmiFor(targetWeightKg, heightCm);

  /// Poids à perdre en kg (0 si le poids cible est supérieur au poids actuel).
  double get weightToLoseKg => math.max(0, weightKg - targetWeightKg);

  /// Copie modifiée, utilisée par l'écran de paramètres.
  UserProfile copyWith({
    String? displayName,
    Sex? sex,
    int? ageYears,
    double? heightCm,
    double? weightKg,
    double? targetWeightKg,
    ActivityLevel? activity,
    double? desiredRateKgPerWeek,
    bool? pregnantOrBreastfeeding,
    bool? hasChronicCondition,
  }) {
    return UserProfile(
      id: id,
      displayName: displayName ?? this.displayName,
      sex: sex ?? this.sex,
      ageYears: ageYears ?? this.ageYears,
      heightCm: heightCm ?? this.heightCm,
      weightKg: weightKg ?? this.weightKg,
      targetWeightKg: targetWeightKg ?? this.targetWeightKg,
      activity: activity ?? this.activity,
      desiredRateKgPerWeek: desiredRateKgPerWeek ?? this.desiredRateKgPerWeek,
      pregnantOrBreastfeeding:
          pregnantOrBreastfeeding ?? this.pregnantOrBreastfeeding,
      hasChronicCondition: hasChronicCondition ?? this.hasChronicCondition,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'displayName': displayName,
    'sex': sex.name,
    'ageYears': ageYears,
    'heightCm': heightCm,
    'weightKg': weightKg,
    'targetWeightKg': targetWeightKg,
    'activity': activity.name,
    'desiredRateKgPerWeek': desiredRateKgPerWeek,
    'pregnantOrBreastfeeding': pregnantOrBreastfeeding,
    'hasChronicCondition': hasChronicCondition,
  };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
    id: json['id'] as String,
    displayName: json['displayName'] as String? ?? '',
    sex: Sex.values.byName(json['sex'] as String? ?? 'female'),
    ageYears: (json['ageYears'] as num).toInt(),
    heightCm: (json['heightCm'] as num).toDouble(),
    weightKg: (json['weightKg'] as num).toDouble(),
    targetWeightKg: (json['targetWeightKg'] as num).toDouble(),
    activity: ActivityLevel.values.byName(
      json['activity'] as String? ?? 'light',
    ),
    desiredRateKgPerWeek:
        (json['desiredRateKgPerWeek'] as num?)?.toDouble() ?? 0.5,
    pregnantOrBreastfeeding: json['pregnantOrBreastfeeding'] as bool? ?? false,
    hasChronicCondition: json['hasChronicCondition'] as bool? ?? false,
  );
}

/// IMC = poids (kg) / taille (m)².
double bmiFor(double weightKg, double heightCm) {
  if (heightCm <= 0) return 0;
  final heightM = heightCm / 100;
  return weightKg / (heightM * heightM);
}

/// Interprétation courte de l'IMC, en français courant (§4.3).
String bmiLabel(double bmi) {
  if (bmi <= 0) return 'Non calculé';
  if (bmi < 18.5) return 'Insuffisance pondérale';
  if (bmi < 25) return 'Corpulence normale';
  if (bmi < 30) return 'Surpoids';
  return 'Obésité';
}
