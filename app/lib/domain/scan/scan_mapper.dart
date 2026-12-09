/// Conversion d'une analyse photo en lignes de journal, **calculées localement**.
///
/// L'IA ne fournit que des noms et des portions. Ce fichier :
///   1. retrouve l'aliment dans la base locale (recherche tolérante + synonymes) ;
///   2. convertit la mesure usuelle en grammes (mesure de l'aliment, sinon
///      équivalence générique) ;
///   3. calcule les calories avec `kcal_100g × grammes / 100` ;
///   4. construit la fourchette affichée (±20 %, ±30 % si confiance < 0,6).
///
/// Un aliment inconnu n'est jamais inventé : il est renvoyé dans
/// [ScanResultat.nonReconnus] pour être choisi par l'utilisateur.
library;

import '../catalog/food_catalog.dart';
import '../models/food.dart';
import '../models/journal.dart';
import '../nutrition/nutrition_totals.dart';
import 'analyse_photo.dart';

/// Une ligne proposée après analyse : aliment local ou non reconnu.
class LigneDetectee {
  const LigneDetectee({
    required this.item,
    required this.aliment,
    required this.grams,
    required this.totals,
    this.mesureLabel,
    this.mesureQuantite = 0,
  });

  final AnalyseItem item;

  /// Aliment local correspondant, `null` si aucun ne correspond.
  final Food? aliment;

  final double grams;
  final NutritionTotals totals;
  final String? mesureLabel;
  final double mesureQuantite;

  bool get reconnue => aliment != null;

  LigneDetectee copyWith({
    Food? aliment,
    double? grams,
    NutritionTotals? totals,
    String? mesureLabel,
    double? mesureQuantite,
  }) => LigneDetectee(
    item: item,
    aliment: aliment ?? this.aliment,
    grams: grams ?? this.grams,
    totals: totals ?? this.totals,
    mesureLabel: mesureLabel ?? this.mesureLabel,
    mesureQuantite: mesureQuantite ?? this.mesureQuantite,
  );

  /// Ligne de journal figée au moment de l'ajout.
  JournalLine toJournalLine() => JournalLine(
    foodId: aliment?.id ?? 'scan_${item.nom.toLowerCase()}',
    foodName: aliment?.name ?? item.nom,
    grams: grams,
    totals: totals,
    measureLabel: mesureLabel,
    measureQuantity: mesureQuantite,
    portionLabel: mesureQuantite > 0 ? null : item.portionText,
  );
}

/// Résultat complet d'un scan, prêt à l'affichage et à l'ajout au journal.
class ScanResultat {
  const ScanResultat({
    required this.analyse,
    required this.lignes,
    required this.totals,
    required this.confiance,
  });

  final AnalysePhoto analyse;

  /// Toutes les lignes reconnues (sauces comprises).
  final List<LigneDetectee> lignes;

  final NutritionTotals totals;
  final double confiance;

  /// Aliments détectés mais absents de la base locale.
  List<AnalyseItem> get nonReconnus => [
    for (final ligne in lignes)
      if (!ligne.reconnue) ligne.item,
  ];

  bool get hasLignes => lignes.any((ligne) => ligne.reconnue);

  /// Fourchette basse : −20 %, élargie à −30 % si la confiance est faible (§5).
  double get minKcal {
    final marge = confiance < 0.6 ? 0.3 : 0.2;
    return totals.kcal * (1 - marge);
  }

  /// Fourchette haute : +20 %, élargie à +30 % si la confiance est faible (§5).
  double get maxKcal {
    final marge = confiance < 0.6 ? 0.3 : 0.2;
    return totals.kcal * (1 + marge);
  }

  String get fourchetteText => '${minKcal.round()} – ${maxKcal.round()} kcal';

  ScanResultat avecLignes(List<LigneDetectee> nouvelles) => ScanResultat(
    analyse: analyse,
    lignes: nouvelles,
    totals: nouvelles.fold(
      NutritionTotals.zero,
      (sum, ligne) =>
          sum + (ligne.reconnue ? ligne.totals : NutritionTotals.zero),
    ),
    confiance: confiance,
  );
}

/// Équivalences génériques, utilisées quand l'aliment n'a pas la mesure.
const Map<String, double> grammesParUnite = {
  'g': 1,
  'gramme': 1,
  'grammes': 1,
  'kg': 1000,
  'ml': 1,
  'cl': 10,
  'l': 1000,
  'litre': 1000,
  'cuillere_soupe': 13,
  'cuillere_a_soupe': 13,
  'cas': 13,
  'cuillere_cafe': 5,
  'cuillere_a_cafe': 5,
  'cac': 5,
  'bol': 250,
  'louche': 120,
  'verre': 200,
  'tasse': 200,
  'assiette': 300,
  'part': 200,
  'piece': 100,
  'unite': 100,
  'pincee': 2,
  'sachet': 50,
  'tranche': 30,
};

/// Convertit une portion en grammes, en privilégiant les mesures de l'aliment.
double portionEnGrammes({
  required Food? aliment,
  required double quantite,
  required String unite,
}) {
  final quantiteSure = quantite <= 0 ? 1.0 : quantite;
  final normalisee = normalizeForSearch(unite).replaceAll(' ', '_');

  if (aliment != null) {
    FoodMeasure? mesure = aliment.measure(unite);
    if (mesure == null) {
      for (final candidate in aliment.measures) {
        final slug = normalizeForSearch(candidate.label).replaceAll(' ', '_');
        if (slug == normalisee) {
          mesure = candidate;
          break;
        }
      }
    }
    if (mesure != null) {
      final parUnite = mesure.quantity <= 0
          ? mesure.grams
          : mesure.grams / mesure.quantity;
      return parUnite * quantiteSure;
    }
  }

  final parUnite =
      grammesParUnite[normalisee] ?? grammesParUnite[unite.toLowerCase()];
  if (parUnite != null) return parUnite * quantiteSure;

  // Unité inconnue : portion moyenne prudente, jamais une valeur extrême.
  return 150 * quantiteSure;
}

/// Applique l'analyse au catalogue local.
class ScanMapper {
  const ScanMapper();

  /// Score de recherche maximal accepté pour considérer un aliment reconnu.
  static const int scoreMax = 4;

  ScanResultat mapper({
    required AnalysePhoto analyse,
    required FoodCatalog catalogue,
  }) {
    final lignes = <LigneDetectee>[];

    for (final item in analyse.items) {
      final aliment = _retrouver(item.nom, catalogue);
      final grammes = portionEnGrammes(
        aliment: aliment,
        quantite: item.quantite,
        unite: item.unite,
      );
      final mesure = aliment?.measure(item.unite);
      lignes.add(
        LigneDetectee(
          item: item,
          aliment: aliment,
          grams: grammes,
          totals: aliment == null
              ? NutritionTotals.zero
              : PortionCalculator.totalsForGrams(aliment, grammes),
          mesureLabel: mesure?.label ?? item.unite.replaceAll('_', ' '),
          mesureQuantite: item.quantite,
        ),
      );
    }

    return ScanResultat(
      analyse: analyse,
      lignes: lignes,
      totals: lignes.fold(
        NutritionTotals.zero,
        (sum, ligne) =>
            sum + (ligne.reconnue ? ligne.totals : NutritionTotals.zero),
      ),
      confiance: analyse.confiance,
    );
  }

  Food? _retrouver(String nom, FoodCatalog catalogue) {
    final hits = catalogue.searchWithScores(nom, limit: 1);
    if (hits.isEmpty) return null;
    return hits.first.score <= scoreMax ? hits.first.food : null;
  }
}

/// Recherche des plats locaux proposés quand l'analyse est indisponible
/// (mode léger, quota atteint, hors ligne) : F8.3.
List<Food> platsProbables(FoodCatalog catalogue, {int limit = 12}) {
  final plats =
      catalogue.composedDishes
          .where((food) => food.category == FoodCategory.platsComposes)
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));
  return plats.take(limit).toList(growable: false);
}
