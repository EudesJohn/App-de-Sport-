/// « Que cuisiner avec ce que j'ai » — moteur de correspondance.
///
/// 100 % local, sans IA et sans réseau : le garde-manger est confronté au
/// catalogue de recettes embarqué. Les calories ne sont jamais fournies par ce
/// module : elles viennent de [RecipeCalculator], c'est-à-dire de la base
/// d'aliments (règle absolue du cahier des charges).
///
/// Ordre de proposition (exigence produit) :
///   1. recettes réalisables tout de suite (100 % des ingrédients principaux) ;
///   2. presque réalisables (1 ou 2 manquants, avec substitution proposée) ;
///   3. les autres.
/// Puis, à statut égal, les plats qui rentrent dans les calories restantes, et
/// enfin ceux qui utilisent les vivres marqués prioritaires.
library;

import 'dart:math' as math;

import '../models/food.dart';
import '../models/recipe.dart';
import '../pantry/meal_budget.dart';
import 'pantry_item.dart';

/// Ingrédients considérés comme toujours présents dans une cuisine, sauf si
/// l'utilisateur dit explicitement le contraire.
const Set<String> alimentsDeBase = {
  'sel',
  'eau',
  'huile_arachide',
  'huile_palme_rouge',
  'piment_frais',
  'poivre_noir',
  'cube_bouillon',
  'ail',
  'gingembre',
};

/// Substitutions proposées quand un ingrédient manque.
/// Clé : aliment manquant. Valeur : ce qui peut le remplacer.
const Map<String, List<String>> substitutionsParDefaut = {
  'pate_arachide': ['arachide_grillee', 'arachide_crue'],
  'arachide_grillee': ['pate_arachide', 'arachide_crue'],
  'huile_palme_rouge': ['huile_arachide', 'huile_soja'],
  'huile_arachide': ['huile_palme_rouge', 'huile_soja'],
  'tilapia_frais': ['maquereau', 'sardine', 'poisson_fume'],
  'poisson_fume': ['poisson_seche', 'tilapia_frais', 'sardine'],
  'poulet_cuisse': ['poulet_blanc', 'dinde'],
  'poulet_blanc': ['poulet_cuisse', 'dinde'],
  'boeuf': ['chevre', 'mouton', 'porc'],
  'feuilles_lalo': ['epinard', 'feuilles_amarante', 'celosie'],
  'feuilles_amarante': ['feuilles_lalo', 'epinard'],
  'gari': ['semoule_mais', 'farine_manioc'],
  'semoule_mais': ['gari', 'farine_mais'],
  'igname_fraiche': ['manioc_frais', 'taro', 'patate_douce'],
  'attieke': ['gari', 'couscous_cuit'],
  'niebe_sec': ['haricot_rouge_sec'],
  'lait_vache': ['lait_poudre', 'lait_caille'],
  'plantain_mur': ['plantain_vert'],
  'tomate': ['tomate_concentree'],
  'sucre_blanc': ['miel'],
  'farine_mil': ['farine_mais', 'farine_sorgho'],
  'farine_mais': ['semoule_mais', 'farine_mil'],
};

/// Statut d'une recette face au garde-manger.
enum MatchStatus {
  realisable('Tu as tout'),
  presque('Il manque peu'),
  non('Il manque des choses');

  const MatchStatus(this.libelle);

  final String libelle;
}

/// Vérification d'un ingrédient de recette.
class IngredientCheck {
  const IngredientCheck({
    required this.ingredient,
    required this.food,
    required this.disponible,
    required this.disponibleDirectement,
    required this.estDeBase,
    this.substituts = const [],
    this.viaSubstitution = false,
  });

  final RecipeIngredient ingredient;

  /// Fiche catalogue, `null` si l'aliment a disparu de la base locale.
  final Food? food;

  /// Présent au garde-manger, directement ou via un substitut disponible.
  final bool disponible;

  /// Présent tel quel au garde-manger (sans substitution).
  final bool disponibleDirectement;

  /// Sel, huile, eau… : jamais comptés comme manquants.
  final bool estDeBase;

  /// Aliments disponibles qui peuvent remplacer celui-ci.
  final List<Food> substituts;

  /// Disponible grâce à un substitut (l'ingrédient d'origine manque).
  final bool viaSubstitution;

  String get nom => food?.name ?? ingredient.foodId;

  /// L'ingrédient d'origine manque (même si un substitut est disponible) :
  /// c'est ce que l'interface annonce « il manque X ».
  bool get manquant => !disponibleDirectement && !estDeBase;
}

/// Résultat de correspondance pour une recette.
class RecipeMatch {
  const RecipeMatch({
    required this.recipe,
    required this.checks,
    required this.score,
    required this.status,
    required this.manquants,
    required this.ingredientsPrincipaux,
    required this.utilisePrioritaire,
  });

  final Recipe recipe;
  final List<IngredientCheck> checks;

  /// Pourcentage d'ingrédients disponibles (0 → 100).
  final double score;

  final MatchStatus status;

  /// Ingrédients manquants, hors aliments de base.
  final List<IngredientCheck> manquants;

  /// Nombre d'ingrédients principaux (hors base) que la recette demande.
  final int ingredientsPrincipaux;

  /// La recette consomme au moins un vivre marqué prioritaire.
  final bool utilisePrioritaire;

  bool get aTout => status == MatchStatus.realisable;

  /// Badge affiché sur la carte du plat.
  String get badgeTexte => aTout
      ? 'Tu as tout'
      : 'Il manque ${manquants.length} '
            '${manquants.length == 1 ? 'ingrédient' : 'ingrédients'}';

  /// « Il manque 2 tomates » : noms lisibles pour l'interface.
  List<String> get nomsManquants => manquants.map((m) => m.nom).toList();

  /// Substitutions possibles, formatées pour l'affichage.
  List<String> get substitutionsPossibles => [
    for (final m in manquants)
      for (final s in m.substituts) '${m.nom} → ${s.name}',
  ];
}

/// Une proposition prête à afficher : correspondance + calories.
class RecipeSuggestion {
  const RecipeSuggestion({
    required this.match,
    required this.fit,
    required this.kcalParPart,
    this.recetteLegere,
    this.kcalVersionLegere,
  });

  final RecipeMatch match;
  final DishFit fit;
  final double kcalParPart;

  /// Version allégée de la même recette, si elle existe au catalogue.
  final Recipe? recetteLegere;
  final double? kcalVersionLegere;

  Recipe get recipe => match.recipe;
  MatchStatus get status => match.status;

  /// « Tu as tout » ou « Il manque 2 ingrédients ».
  String get badge => match.badgeTexte;

  double get economieKcal =>
      kcalVersionLegere == null ? 0 : kcalParPart - kcalVersionLegere!;

  bool get aUneVersionLegere =>
      recetteLegere != null && (kcalVersionLegere ?? 0) < kcalParPart;
}

/// Confronte le garde-manger aux recettes.
class RecipeMatcher {
  RecipeMatcher({
    required this.foodsById,
    this.substitutions = substitutionsParDefaut,
    this.baseIndisponibles = const {},
    RecipeCalculator calculator = const RecipeCalculator(),
    MealFitter fitter = const MealFitter(),
  }) : _calculator = calculator,
       _fitter = fitter;

  final Map<String, Food> foodsById;
  final Map<String, List<String>> substitutions;

  /// Aliments de base que l'utilisateur n'a pas (ou ne mange pas).
  final Set<String> baseIndisponibles;

  final RecipeCalculator _calculator;
  final MealFitter _fitter;

  /// Évalue une recette face au garde-manger.
  RecipeMatch evaluer(
    Recipe recipe,
    List<PantryItem> gardeManger, {
    DateTime? maintenant,
  }) {
    final ids = idsDuGardeManger(gardeManger);
    final checks = <IngredientCheck>[];
    var disponibles = 0;
    var principaux = 0;
    var utilisePrioritaire = false;

    for (final ingredient in recipe.ingredients) {
      final food = foodsById[ingredient.foodId];
      // Un aliment de base reste « de base » sauf si l'utilisateur déclare ne
      // pas l'avoir : il redevient alors un ingrédient comme un autre.
      final deBase =
          alimentsDeBase.contains(ingredient.foodId) &&
          !baseIndisponibles.contains(ingredient.foodId);
      final estDisponibleDirectement =
          ids.contains(ingredient.foodId) ||
          (deBase && !baseIndisponibles.contains(ingredient.foodId));

      // Aliments de base : toujours considérés présents, donc jamais manquants.
      final substitutsDisponibles = <Food>[];
      for (final id in substitutions[ingredient.foodId] ?? const <String>[]) {
        final remplacant = foodsById[id];
        if (remplacant != null && ids.contains(id)) {
          substitutsDisponibles.add(remplacant);
        }
      }

      final viaSubstitution =
          !estDisponibleDirectement && substitutsDisponibles.isNotEmpty;
      final estDisponible = estDisponibleDirectement || viaSubstitution;

      if (!deBase) {
        principaux++;
        if (estDisponible) disponibles++;
      } else if (estDisponible) {
        disponibles++;
      }

      if (!deBase &&
          estDisponibleDirectement &&
          _estPrioritaire(ingredient.foodId, gardeManger, maintenant)) {
        utilisePrioritaire = true;
      }

      checks.add(
        IngredientCheck(
          ingredient: ingredient,
          food: food,
          disponible: estDisponible,
          disponibleDirectement: estDisponibleDirectement,
          estDeBase: deBase,
          substituts: substitutsDisponibles,
          viaSubstitution: viaSubstitution,
        ),
      );
    }

    final manquants = checks.where((c) => c.manquant).toList();
    final total = checks.isEmpty ? 1 : checks.length;
    final score = disponibles / total * 100;

    final status = manquants.isEmpty
        ? MatchStatus.realisable
        : manquants.length <= 2
        ? MatchStatus.presque
        : MatchStatus.non;

    return RecipeMatch(
      recipe: recipe,
      checks: checks,
      score: double.parse(score.toStringAsFixed(1)),
      status: status,
      manquants: manquants,
      ingredientsPrincipaux: principaux,
      utilisePrioritaire: utilisePrioritaire,
    );
  }

  /// Classe toutes les recettes, selon l'ordre produit.
  List<RecipeMatch> classer(
    List<Recipe> recipes,
    List<PantryItem> gardeManger, {
    DateTime? maintenant,
  }) {
    final matches = [
      for (final recipe in recipes)
        evaluer(recipe, gardeManger, maintenant: maintenant),
    ];
    matches.sort(_comparerMatches);
    return matches;
  }

  /// Propositions complètes, filtrées par ce qu'il reste à manger aujourd'hui.
  List<RecipeSuggestion> proposer({
    required List<Recipe> recipes,
    required List<PantryItem> gardeManger,
    required MealBudget budget,
    DateTime? maintenant,
    bool inclureNonRealisables = true,
    int? limite,
  }) {
    final legereParRecette = _indexVersionsLegeres(recipes);
    final suggestions = <RecipeSuggestion>[];

    for (final match in classer(recipes, gardeManger, maintenant: maintenant)) {
      if (!inclureNonRealisables && match.status == MatchStatus.non) continue;

      final calc = _calculator.calculate(
        recipe: match.recipe,
        foodsById: foodsById,
      );
      final kcalParPart = calc.kcalPerServing;

      final legere = legereParRecette[match.recipe.id];
      double? kcalLegere;
      if (legere != null) {
        kcalLegere = _calculator
            .calculate(recipe: legere, foodsById: foodsById)
            .kcalPerServing;
      }

      suggestions.add(
        RecipeSuggestion(
          match: match,
          fit: _fitter.evaluer(
            kcalParPart: kcalParPart,
            budget: budget,
            kcalVersionLegere: kcalLegere,
          ),
          kcalParPart: kcalParPart,
          recetteLegere: legere,
          kcalVersionLegere: kcalLegere,
        ),
      );
    }

    suggestions.sort(_comparerSuggestions);
    if (limite != null && suggestions.length > limite) {
      return suggestions.sublist(0, limite);
    }
    return suggestions;
  }

  /// Identifiants d'aliments présents au garde-manger (directs + noms libres
  /// rapprochés du catalogue).
  Set<String> idsDuGardeManger(List<PantryItem> gardeManger) {
    final ids = <String>{};
    for (final item in gardeManger) {
      final direct = item.foodId;
      if (direct != null && foodsById.containsKey(direct)) {
        ids.add(direct);
        continue;
      }
      final rapproche = _rapprocherNom(item.nom);
      if (rapproche != null) ids.add(rapproche);
    }
    return ids;
  }

  String? _rapprocherNom(String nom) {
    final cible = _normaliser(nom);
    if (cible.isEmpty) return null;
    for (final food in foodsById.values) {
      if (_normaliser(food.name) == cible) return food.id;
      for (final alias in food.aliases) {
        if (_normaliser(alias) == cible) return food.id;
      }
    }
    return null;
  }

  bool _estPrioritaire(
    String foodId,
    List<PantryItem> gardeManger,
    DateTime? maintenant,
  ) {
    for (final item in gardeManger) {
      if (item.foodId == foodId && item.urgent(maintenant: maintenant)) {
        return true;
      }
    }
    return false;
  }

  Map<String, Recipe> _indexVersionsLegeres(List<Recipe> recipes) {
    final index = <String, Recipe>{};
    for (final recipe in recipes) {
      final original = recipe.lightVersionOf;
      if (original != null) index[original] = recipe;
    }
    return index;
  }

  int _comparerMatches(RecipeMatch a, RecipeMatch b) {
    final parStatut = a.status.index.compareTo(b.status.index);
    if (parStatut != 0) return parStatut;

    // Les vivres prioritaires d'abord (moins de gaspillage).
    if (a.utilisePrioritaire != b.utilisePrioritaire) {
      return a.utilisePrioritaire ? -1 : 1;
    }

    final parScore = b.score.compareTo(a.score);
    if (parScore != 0) return parScore;

    final parManquants = a.manquants.length.compareTo(b.manquants.length);
    if (parManquants != 0) return parManquants;

    final parTemps = a.recipe.cookMinutes.compareTo(b.recipe.cookMinutes);
    if (parTemps != 0) return parTemps;

    return a.recipe.name.compareTo(b.recipe.name);
  }

  int _comparerSuggestions(RecipeSuggestion a, RecipeSuggestion b) {
    final parStatut = a.status.index.compareTo(b.status.index);
    if (parStatut != 0) return parStatut;

    final parRentabilite = a.fit.rang.compareTo(b.fit.rang);
    if (parRentabilite != 0) return parRentabilite;

    if (a.match.utilisePrioritaire != b.match.utilisePrioritaire) {
      return a.match.utilisePrioritaire ? -1 : 1;
    }

    final parScore = b.match.score.compareTo(a.match.score);
    if (parScore != 0) return parScore;

    return a.kcalParPart.compareTo(b.kcalParPart);
  }
}

/// Normalisation de recherche : sans accent, sans ponctuation, minuscules.
String _normaliser(String texte) {
  const accents = {
    'à': 'a',
    'â': 'a',
    'ä': 'a',
    'á': 'a',
    'ã': 'a',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'í': 'i',
    'ì': 'i',
    'î': 'i',
    'ï': 'i',
    'ó': 'o',
    'ò': 'o',
    'ô': 'o',
    'ö': 'o',
    'õ': 'o',
    'ú': 'u',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ç': 'c',
    'ñ': 'n',
    'œ': 'oe',
    'æ': 'ae',
  };
  final tampon = StringBuffer();
  for (final rune in texte.toLowerCase().runes) {
    final caractere = String.fromCharCode(rune);
    final remplace = accents[caractere] ?? caractere;
    tampon.write(remplace.replaceAll(RegExp(r'[^a-z0-9 ]'), ''));
  }
  return tampon.toString().trim().replaceAll(RegExp(r'\s+'), ' ');
}

/// Empreinte stable du garde-manger : sert à invalider le cache local des
/// scores (`correspondances_recettes.empreinte_garde_manger`).
String empreinteGardeManger(List<PantryItem> gardeManger) {
  final cles = [
    for (final item in gardeManger)
      '${item.foodId ?? _normaliser(item.nom)}:'
          '${item.quantite ?? ''}:${item.unite ?? ''}:${item.prioritaire ? 1 : 0}',
  ]..sort();

  var hash = 0x811c9dc5;
  for (final cle in cles) {
    for (final unite in cle.codeUnits) {
      hash ^= unite;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

/// Utilitaire : combien de portions peut-on servir avec un vivre restant ?
double portionsDisponibles({
  required double grammesDisponibles,
  required double grammesParPortion,
}) {
  if (grammesParPortion <= 0) return 0;
  return math.max(0, grammesDisponibles / grammesParPortion);
}
