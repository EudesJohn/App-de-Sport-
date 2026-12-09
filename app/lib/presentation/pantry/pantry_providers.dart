/// État Riverpod de « Mes vivres ».
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/catalogue_loader.dart';
import '../../data/local/stockage_local.dart';
import '../../data/memory/memoire_locale.dart';
import '../../domain/models/food.dart';
import '../../domain/pantry/pantry_item.dart';
import '../../domain/pantry/recipe_matcher.dart';
import '../journal/journal_providers.dart';
import '../stockage/stockage_providers.dart';

export '../journal/journal_providers.dart';

/// Catalogue embarqué + recettes, chargés depuis les assets.
final catalogueProvider = FutureProvider<CatalogueLocal>(
  (ref) => CatalogueLocal.charger(),
);

/// Garde-manger de l'utilisateur (« Mon garde-manger »).
class GardeMangerController extends Notifier<List<PantryItem>> {
  @override
  List<PantryItem> build() => [
    for (final item
        in ref.watch(stockageProvider).lireListe(ClesStockage.gardeManger))
      if (item is Map<String, dynamic>) PantryItem.fromJson(item),
  ];

  void _sauver() => ref
      .read(stockageProvider)
      .ecrireJson(
        ClesStockage.gardeManger,
        state.map((item) => item.toJson()).toList(),
      );

  bool contient(String foodId) => state.any((item) => item.foodId == foodId);

  /// Ajoute un vivre, ou augmente sa quantité d'une mesure usuelle.
  void ajouter(Food food) {
    final index = state.indexWhere((item) => item.foodId == food.id);
    if (index == -1) {
      state = [
        ...state,
        PantryItem(
          id: 'vivre_${food.id}_${DateTime.now().microsecondsSinceEpoch}',
          nom: food.name,
          foodId: food.id,
          quantite: 1,
          unite: food.defaultMeasure?.unite,
          ajouteLe: DateTime.now(),
        ),
      ];
      _sauver();
      return;
    }

    final item = state[index];
    final suivante = [...state];
    suivante[index] = item.copyWith(quantite: (item.quantite ?? 0) + 1);
    state = suivante;
    _sauver();
  }

  void retirer(String id) {
    state = state.where((item) => item.id != id).toList();
    _sauver();
  }

  void basculerPrioritaire(String id) {
    state = [
      for (final item in state)
        if (item.id == id)
          item.copyWith(prioritaire: !item.prioritaire)
        else
          item,
    ];
    _sauver();
  }

  /// Saisie libre ou par dictée : « j'ai du riz, 2 tomates et des œufs ».
  void ajouterParNom(String nom, {Food? aliment}) {
    if (aliment != null) {
      ajouter(aliment);
      return;
    }
    final propre = nom.trim();
    if (propre.isEmpty) return;
    state = [
      ...state,
      PantryItem(
        id: 'vivre_libre_${DateTime.now().microsecondsSinceEpoch}',
        nom: propre,
        ajouteLe: DateTime.now(),
      ),
    ];
    _sauver();
  }

  void vider() {
    state = const [];
    _sauver();
  }
}

final gardeMangerProvider =
    NotifierProvider<GardeMangerController, List<PantryItem>>(
      GardeMangerController.new,
    );

/// Liste de courses (mémoire jusqu'à l'étape 3).
class CoursesController extends Notifier<List<LigneCourses>> {
  @override
  List<LigneCourses> build() => [
    for (final item
        in ref.watch(stockageProvider).lireListe(ClesStockage.courses))
      if (item is Map<String, dynamic>) LigneCourses.fromJson(item),
  ];

  void _sauver() => ref
      .read(stockageProvider)
      .ecrireJson(
        ClesStockage.courses,
        state.map((item) => item.toJson()).toList(),
      );

  /// Ajoute les ingrédients manquants, sans doublon. Renvoie le nombre ajouté.
  int ajouter(Iterable<LigneCourses> lignes) {
    final nouvelles = <LigneCourses>[];
    for (final ligne in lignes) {
      final existe = state.any(
        (l) => l.nom.toLowerCase() == ligne.nom.toLowerCase(),
      );
      if (!existe) nouvelles.add(ligne);
    }
    if (nouvelles.isEmpty) return 0;
    state = [...state, ...nouvelles];
    _sauver();
    return nouvelles.length;
  }

  void basculer(int index) {
    final copie = [...state];
    copie[index] = copie[index].copyWith(coche: !copie[index].coche);
    state = copie;
    _sauver();
  }

  void vider() {
    state = const [];
    _sauver();
  }
}

final listeCoursesProvider =
    NotifierProvider<CoursesController, List<LigneCourses>>(
      CoursesController.new,
    );

/// Recettes enregistrées pour les retrouver au prochain lancement.
class FavorisController extends Notifier<Set<String>> {
  @override
  Set<String> build() => ref
      .watch(stockageProvider)
      .lireListe(ClesStockage.favoris)
      .whereType<String>()
      .toSet();

  void basculer(String recetteId) {
    state = state.contains(recetteId)
        ? (Set<String>.from(state)..remove(recetteId))
        : {...state, recetteId};
    ref.read(stockageProvider).ecrireJson(ClesStockage.favoris, state.toList());
  }
}

final favorisProvider = NotifierProvider<FavorisController, Set<String>>(
  FavorisController.new,
);

/// Propositions classées, recalculées à chaque changement du garde-manger
/// ou du journal. Aucun réseau, aucune IA : la base locale suffit.
final suggestionsProvider = Provider<AsyncValue<List<RecipeSuggestion>>>((ref) {
  final catalogue = ref.watch(catalogueProvider);
  final gardeManger = ref.watch(gardeMangerProvider);
  final budget = ref.watch(budgetProvider);

  return catalogue.whenData((local) {
    return RecipeMatcher(foodsById: local.foodsById).proposer(
      recipes: local.recipes,
      gardeManger: gardeManger,
      budget: budget,
    );
  });
});
