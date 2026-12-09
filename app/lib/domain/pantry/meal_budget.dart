/// Ce qu'il reste à manger aujourd'hui, et ce qu'un plat y ferait.
///
/// Deux garde-fous, jamais négociables :
///   * on ne propose jamais une portion qui laisserait la journée sous le seuil
///     de sécurité (1 200 kcal femme / 1 500 kcal homme) ;
///   * on ne propose jamais de sauter un repas : quand le plat est trop lourd,
///     on propose une portion réduite ou la version allégée, pas l'abandon.
library;

import 'dart:math' as math;

/// Le budget calorique du jour.
class MealBudget {
  const MealBudget({
    required this.objectifKcal,
    required this.consommeKcal,
    required this.plancherKcal,
  });

  /// Objectif du jour (plan calculé, jamais saisi librement).
  final double objectifKcal;

  /// Déjà consommé aujourd'hui.
  final double consommeKcal;

  /// Seuil de sécurité de la journée (1 200 ou 1 500 kcal).
  final double plancherKcal;

  /// Il reste au plus ce nombre de calories dans l'objectif (jamais négatif).
  double get restant => math.max(0, objectifKcal - consommeKcal);

  /// Ce qu'il faut encore manger, au minimum, pour ne pas passer sous le
  /// plancher de sécurité.
  double get minimumRestant => math.max(0, plancherKcal - consommeKcal);

  bool get objectifAtteint => consommeKcal >= objectifKcal;

  MealBudget plus(double kcal) => MealBudget(
    objectifKcal: objectifKcal,
    consommeKcal: consommeKcal + kcal,
    plancherKcal: plancherKcal,
  );
}

/// Verdict d'un plat face au budget du jour.
enum FitVerdict {
  /// Le plat seul ne suffit pas à atteindre le minimum de sécurité.
  insuffisant,

  /// Le plat rentre tel quel dans ce qu'il reste à manger.
  rentre,

  /// Le plat complet est trop lourd, mais une demi-part rentre.
  portionReduite,

  /// Le plat complet est trop lourd, mais sa version allégée rentre.
  versionLegere,

  /// Trop lourd même en version allégée : on propose une portion plus petite
  /// et un accompagnement léger, jamais de sauter le repas.
  tropLourd,
}

/// Résultat du calcul pour un plat.
class DishFit {
  const DishFit({
    required this.verdict,
    required this.kcalPortion,
    required this.facteurPortion,
    required this.message,
  });

  final FitVerdict verdict;

  /// Calories de la portion effectivement proposée.
  final double kcalPortion;

  /// 1.0 = portion normale, 0.5 = demi-part.
  final double facteurPortion;

  /// Phrase affichée sous le plat, en français simple.
  final String message;

  bool get rentreDansLeBudget =>
      verdict == FitVerdict.rentre ||
      verdict == FitVerdict.portionReduite ||
      verdict == FitVerdict.versionLegere;

  /// Rang de tri : plus petit = proposition plus pertinente.
  int get rang => switch (verdict) {
    FitVerdict.rentre => 0,
    FitVerdict.portionReduite => 1,
    FitVerdict.versionLegere => 2,
    FitVerdict.insuffisant => 3,
    FitVerdict.tropLourd => 4,
  };
}

/// Évalue un plat (et éventuellement sa version allégée) face au budget.
class MealFitter {
  const MealFitter();

  DishFit evaluer({
    required double kcalParPart,
    required MealBudget budget,
    double? kcalVersionLegere,
  }) {
    final plancher = budget.plancherKcal;
    final deja = budget.consommeKcal;
    final restant = budget.restant;

    // 1. Le plat ne suffit pas à couvrir le minimum de sécurité de la journée.
    //    On ne félicite pas l'utilisateur pour un repas trop petit : on
    //    l'invite à compléter.
    if (deja + kcalParPart < plancher) {
      final manque = (plancher - deja - kcalParPart).round();
      return DishFit(
        verdict: FitVerdict.insuffisant,
        kcalPortion: kcalParPart,
        facteurPortion: 1,
        message: budget.objectifAtteint
            ? 'Tu as déjà atteint ton objectif : ce plat est léger, '
                  'ajoute un fruit ou une poignée d\'arachides si tu as faim.'
            : 'Un peu juste pour la journée : il te manquerait encore '
                  '$manque kcal. Ajoute un accompagnement (fruit, riz, arachides).',
      );
    }

    // 2. Le plat rentre dans ce qu'il reste.
    if (kcalParPart <= restant) {
      return DishFit(
        verdict: FitVerdict.rentre,
        kcalPortion: kcalParPart,
        facteurPortion: 1,
        message: 'Rentre dans ce qu\'il te reste (${restant.round()} kcal).',
      );
    }

    // 3. Une demi-part rentre-t-elle, sans casser le plancher ?
    final demi = kcalParPart / 2;
    if (demi <= restant && deja + demi >= plancher) {
      return DishFit(
        verdict: FitVerdict.portionReduite,
        kcalPortion: demi,
        facteurPortion: 0.5,
        message:
            'Prends une demi-part (${demi.round()} kcal) et garde le reste '
            'pour demain : tu ne sautes pas le repas pour autant.',
      );
    }

    // 4. La version allégée rentre-t-elle ?
    final legere = kcalVersionLegere;
    if (legere != null && legere <= restant) {
      return DishFit(
        verdict: FitVerdict.versionLegere,
        kcalPortion: legere,
        facteurPortion: 1,
        message:
            'La version allégée rentre (${legere.round()} kcal '
            'au lieu de ${kcalParPart.round()}).',
      );
    }

    // 5. Rien ne rentre tel quel : message bienveillant, jamais « saute le repas ».
    return DishFit(
      verdict: FitVerdict.tropLourd,
      kcalPortion: kcalParPart,
      facteurPortion: 1,
      message:
          'Il te reste ${restant.round()} kcal : prends une petite portion '
          'et complète avec des légumes ou un fruit.',
    );
  }
}
