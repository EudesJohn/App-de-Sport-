/// Compensation d'un excès de calories par la marche (cf. §3.6 et §6.5).
///
/// La marche est toujours présentée comme un **complément** : l'application ne
/// propose jamais de sauter un repas pour se rattraper (F6.4, F6.5).
library;

import 'dart:math' as math;

/// Suggestion de marche calculée à partir de l'excès et du poids.
class WalkSuggestion {
  const WalkSuggestion({
    required this.excessKcal,
    required this.minutes,
    required this.kcalBurned,
    required this.isCapped,
    required this.stepsEstimate,
    required this.message,
  });

  final double excessKcal;

  /// Durée proposée, en minutes (0 si aucun excès).
  final int minutes;

  /// Calories réellement brûlées par la marche proposée.
  final double kcalBurned;

  /// Vrai si l'excès demanderait plus de 45 minutes : la marche ne peut pas
  /// tout compenser, et l'application le dit clairement.
  final bool isCapped;

  /// Estimation du nombre de pas (≈ 100 pas par minute de marche).
  final int stepsEstimate;

  final String message;

  bool get hasSuggestion => minutes > 0;
}

/// Estime la dépense de la marche et la durée de compensation.
class WalkCompensationCalculator {
  const WalkCompensationCalculator();

  /// ≈ 3,5 kcal par minute pour 70 kg, soit 0,05 kcal/kg/min (§6.5).
  static const double kcalPerKgPerMinute = 0.05;

  /// Plafond raisonnable par jour (F6.2).
  static const int maxMinutesPerDay = 45;

  /// Pas par minute, marche calme.
  static const int stepsPerMinute = 100;

  /// Dépense par minute pour un poids donné.
  static double kcalPerMinute(double weightKg) =>
      math.max(1.5, weightKg * kcalPerKgPerMinute);

  /// Calories brûlées par [minutes] de marche.
  static double kcalBurned({required double weightKg, required int minutes}) =>
      kcalPerMinute(weightKg) * minutes;

  /// Calcule la marche à proposer pour compenser [excessKcal].
  WalkSuggestion suggest({
    required double excessKcal,
    required double weightKg,
  }) {
    if (excessKcal <= 0) {
      return const WalkSuggestion(
        excessKcal: 0,
        minutes: 0,
        kcalBurned: 0,
        isCapped: false,
        stepsEstimate: 0,
        message:
            'Tu es dans ta limite du jour. Aucune marche de compensation '
            'nécessaire — une marche reste bonne pour la santé.',
      );
    }

    final perMinute = kcalPerMinute(weightKg);
    final needed = (excessKcal / perMinute).ceil();
    final minutes = math.min(needed, maxMinutesPerDay);
    final capped = needed > maxMinutesPerDay;
    final burned = perMinute * minutes;

    final message = capped
        ? 'Tu as dépassé ta limite de ${excessKcal.round()} kcal. Une marche de '
              '$maxMinutesPerDay minutes compense environ ${burned.round()} kcal : le '
              'reste ne se rattrape pas en marchant, et ce n\'est pas grave. Ne saute '
              'pas de repas — reprends simplement ton objectif demain.'
        : 'Tu as dépassé ta limite de ${excessKcal.round()} kcal. Une marche de '
              '$minutes minutes compense environ ${burned.round()} kcal. La marche '
              'complète l\'alimentation, elle ne la remplace pas.';

    return WalkSuggestion(
      excessKcal: excessKcal,
      minutes: minutes,
      kcalBurned: burned,
      isCapped: capped,
      stepsEstimate: minutes * stepsPerMinute,
      message: message,
    );
  }

  /// Minutes de marche nécessaires pour brûler [kcal] (sans plafond),
  /// utilisé pour l'affichage « équivalent » du bilan.
  int rawMinutes({required double kcal, required double weightKg}) =>
      kcal <= 0 ? 0 : (kcal / kcalPerMinute(weightKg)).ceil();
}
