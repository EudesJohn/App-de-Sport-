/// Journal alimentaire (étape 4) : repas, apports et budget restant.
///
/// Les repas sont persistés sur l'appareil et poussés dans la file de
/// synchronisation à chaque ajout ou suppression.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/stockage_local.dart';
import '../../domain/journal/summary_builder.dart';
import '../../domain/models/journal.dart';
import '../../domain/models/profile.dart';
import '../../domain/nutrition/calorie_plan.dart';
import '../../domain/nutrition/nutrition_totals.dart';
import '../../domain/pantry/meal_budget.dart';
import '../../domain/sync/outbox.dart';
import '../profil/profil_providers.dart';
import '../stockage/stockage_providers.dart';
import '../suivi/suivi_providers.dart';
import '../sync/sync_providers.dart';

/// Repas enregistrés, toutes dates confondues.
class JournalController extends Notifier<List<JournalMeal>> {
  @override
  List<JournalMeal> build() {
    final brut = ref.watch(stockageProvider).lireListe(ClesStockage.repas);
    return [
      for (final item in brut)
        if (item is Map) JournalMeal.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  void _sauver() {
    ref.read(stockageProvider).ecrireJson(ClesStockage.repas, [
      for (final repas in state) repas.toJson(),
    ]);
  }

  void _mettreEnFile(JournalMeal repas) {
    ref
        .read(outboxProvider.notifier)
        .enregistrer(
          entite: EntiteSync.repas,
          entiteId: repas.id,
          payload: repas.toJson(),
        );
  }

  /// Ajoute un repas complet (plusieurs aliments d'un coup, cas du scan photo).
  JournalMeal? ajouterRepas({
    required MealType type,
    required List<JournalLine> lignes,
    MealSource source = MealSource.manual,
    DateTime? date,
  }) {
    if (lignes.isEmpty) return null;
    final repas = JournalMeal(
      id: 'repas_${DateTime.now().microsecondsSinceEpoch}',
      date: dayOnly(date ?? DateTime.now()),
      type: type,
      source: source,
      lines: lignes,
    );
    state = [...state, repas];
    _sauver();
    _mettreEnFile(repas);
    return repas;
  }

  /// Ajoute un aliment (base locale ou saisie manuelle) à un repas.
  void ajouterLigne({
    required MealType type,
    required JournalLine ligne,
    MealSource source = MealSource.manual,
    DateTime? date,
  }) {
    ajouterRepas(type: type, lignes: [ligne], source: source, date: date);
  }

  /// Ajoute une part de recette. Les valeurs par part sont figées au moment de
  /// la saisie, comme pour tout autre repas.
  void ajouterRecette({
    required String recetteId,
    required String nom,
    required NutritionTotals totalsParPart,
    double gramsParPart = 0,
    MealType type = MealType.lunch,
    DateTime? date,
  }) {
    ajouterLigne(
      type: type,
      source: MealSource.recipe,
      date: date,
      ligne: JournalLine(
        foodId: recetteId,
        foodName: nom,
        grams: gramsParPart,
        totals: totalsParPart,
        portionLabel: '1 part',
      ),
    );
  }

  void supprimer(String id) {
    state = state.where((repas) => repas.id != id).toList();
    _sauver();
  }

  void vider() {
    state = const [];
    _sauver();
  }
}

final journalProvider = NotifierProvider<JournalController, List<JournalMeal>>(
  JournalController.new,
);

/// Repas du jour, regroupés par type de repas.
final repasDuJourProvider = Provider<List<JournalMeal>>((ref) {
  final repas = ref.watch(journalProvider);
  final aujourdhui = DateTime.now();
  return repas
      .where((r) => isSameDay(r.date, aujourdhui))
      .toList(growable: false);
});

/// Bilan du jour : consommé, objectif, reste, eau et marche.
final bilanDuJourProvider = Provider<DailySummary>((ref) {
  final repas = ref.watch(journalProvider);
  final suivi = ref.watch(suiviProvider);
  final aujourdhui = DateTime.now();
  return buildDailySummary(
    date: aujourdhui,
    meals: repas,
    targetKcal: ref.watch(objectifKcalProvider),
    weightKg: ref.watch(poidsReferenceProvider),
    waterGlasses: suivi.eauDuJour(aujourdhui),
    walks: suivi.marches,
  );
});

/// Budget utilisé par « Que cuisiner avec ce que j'ai ».
final budgetProvider = Provider<MealBudget>((ref) {
  return MealBudget(
    objectifKcal: ref.watch(objectifKcalProvider),
    consommeKcal: ref.watch(bilanDuJourProvider).consumed.kcal,
    plancherKcal: ref.watch(plancherKcalProvider),
  );
});

/// Contrôle de restriction sévère sur les trois derniers jours (§5).
final restrictionProvider = Provider<RestrictionCheck>((ref) {
  final repas = ref.watch(journalProvider);
  final profil = ref.watch(profilProvider);
  final aujourdhui = dayOnly(DateTime.now());
  final apports = [
    for (var i = 0; i < 3; i++)
      buildDailySummary(
        date: aujourdhui.subtract(Duration(days: i)),
        meals: repas,
        targetKcal: ref.watch(objectifKcalProvider),
        weightKg: profil?.weightKg ?? 70,
      ).consumed.kcal,
  ];
  return checkRestrictiveIntake(
    recentDailyKcal: apports,
    sex: profil?.sex ?? Sex.female,
  );
});

/// Bilan des sept derniers jours (écran « Bilan de la semaine »).
final bilanHebdoProvider = Provider<WeeklySummary>((ref) {
  final repas = ref.watch(journalProvider);
  final suivi = ref.watch(suiviProvider);
  return buildWeeklySummary(
    endDate: DateTime.now(),
    meals: repas,
    weights: suivi.pesees,
    targetKcal: ref.watch(objectifKcalProvider),
    weightKg: ref.watch(poidsReferenceProvider),
    water: suivi.eaux,
    walks: suivi.marches,
  );
});
