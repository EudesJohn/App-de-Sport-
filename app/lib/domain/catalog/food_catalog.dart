/// Recherche tolérante aux fautes de frappe (F2.3) et catalogue d'aliments
/// local utilisable hors ligne (F8.1).
library;

import '../models/food.dart';

/// Normalise un texte : minuscules, sans accents, sans ponctuation.
String normalizeForSearch(String input) {
  const replacements = {
    'à': 'a',
    'á': 'a',
    'â': 'a',
    'ä': 'a',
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
  final buffer = StringBuffer();
  for (final char in input.toLowerCase().split('')) {
    final mapped = replacements[char];
    if (mapped != null) {
      buffer.write(mapped);
    } else if (RegExp(r'[a-z0-9 ]').hasMatch(char)) {
      buffer.write(char);
    } else if (char == '-' || char == '\'' || char == '’') {
      buffer.write(' ');
    }
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Distance de Levenshtein, avec abandon dès que le seuil est dépassé.
int levenshtein(String a, String b, {int maxDistance = 3}) {
  if (a == b) return 0;
  if ((a.length - b.length).abs() > maxDistance) return maxDistance + 1;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;

  var previous = List<int>.generate(b.length + 1, (i) => i);
  var current = List<int>.filled(b.length + 1, 0);

  for (var i = 1; i <= a.length; i++) {
    current[0] = i;
    var rowMin = current[0];
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      current[j] = [
        current[j - 1] + 1,
        previous[j] + 1,
        previous[j - 1] + cost,
      ].reduce((x, y) => x < y ? x : y);
      if (current[j] < rowMin) rowMin = current[j];
    }
    if (rowMin > maxDistance) return maxDistance + 1;
    final swap = previous;
    previous = current;
    current = swap;
  }
  return previous[b.length];
}

/// Résultat de recherche avec son score (plus petit = meilleur).
class FoodSearchHit {
  const FoodSearchHit({required this.food, required this.score});

  final Food food;
  final int score;
}

/// Catalogue local : aliments de base + aliments personnalisés.
///
/// Le catalogue est construit depuis un JSON embarqué dans l'application puis
/// peut être remplacé par une version plus récente téléchargée par petits
/// paquets (F2.5), sans perdre les aliments personnalisés.
class FoodCatalog {
  FoodCatalog({required List<Food> foods, this.version = 0})
    : _foods = {for (final food in foods) food.id: food};

  final Map<String, Food> _foods;

  /// Version de la base embarquée ou téléchargée.
  final int version;

  List<Food> get all => _foods.values.toList(growable: false);

  int get length => _foods.length;

  Food? byId(String id) => _foods[id];

  Map<String, Food> get byIdMap => Map.unmodifiable(_foods);

  List<Food> byCategory(FoodCategory category) =>
      all.where((f) => f.category == category).toList(growable: false);

  /// Plats composés, utilisés par le mode léger (F8.3) et le mode photo.
  List<Food> get composedDishes =>
      all.where((f) => f.isComposedDish).toList(growable: false);

  /// Aliments personnalisés de l'utilisateur (F2.4).
  List<Food> get customFoods =>
      all.where((f) => f.isCustom).toList(growable: false);

  /// Ajoute ou remplace un aliment (aliment personnalisé).
  FoodCatalog withFood(Food food) {
    final updated = Map<String, Food>.from(_foods)..[food.id] = food;
    return FoodCatalog(foods: updated.values.toList(), version: version);
  }

  /// Applique un lot de mise à jour distant : les aliments personnalisés de
  /// l'utilisateur sont conservés, les autres sont remplacés.
  FoodCatalog mergeRemote({
    required List<Food> remoteFoods,
    required int remoteVersion,
  }) {
    final merged = Map<String, Food>.from(_foods);
    for (final food in remoteFoods) {
      if (food.isCustom) continue;
      merged[food.id] = food;
    }
    return FoodCatalog(foods: merged.values.toList(), version: remoteVersion);
  }

  List<Food> removeFood(String id) =>
      all.where((food) => food.id != id).toList(growable: false);

  /// Recherche tolérante aux fautes de frappe (F2.3).
  ///
  /// Le score combine : correspondance exacte, début de nom, mot contenu, puis
  /// distance d'édition. « atasi » retrouve « Atassi », « ignam pilé »
  /// retrouve « Igname pilée ».
  List<Food> search(String query, {int limit = 30}) => searchWithScores(
    query,
    limit: limit,
  ).map((hit) => hit.food).toList(growable: false);

  List<FoodSearchHit> searchWithScores(String query, {int limit = 30}) {
    final normalizedQuery = normalizeForSearch(query);
    if (normalizedQuery.isEmpty) {
      return all
          .take(limit)
          .map((food) => FoodSearchHit(food: food, score: 100))
          .toList(growable: false);
    }

    final queryWords = normalizedQuery
        .split(' ')
        .where((w) => w.isNotEmpty)
        .toList();
    final hits = <FoodSearchHit>[];

    for (final food in _foods.values) {
      final candidates = <String>[
        normalizeForSearch(food.name),
        ...food.aliases.map(normalizeForSearch),
      ];

      var best = 1000;
      for (final candidate in candidates) {
        final score = _score(normalizedQuery, queryWords, candidate);
        if (score < best) best = score;
      }
      if (best <= 6) hits.add(FoodSearchHit(food: food, score: best));
    }

    hits.sort((a, b) {
      final byScore = a.score.compareTo(b.score);
      return byScore != 0 ? byScore : a.food.name.compareTo(b.food.name);
    });
    return hits.take(limit).toList(growable: false);
  }

  int _score(String query, List<String> queryWords, String candidate) {
    if (candidate == query) return 0;
    if (candidate.startsWith(query)) return 1;
    if (candidate.contains(query)) return 2;

    // Tous les mots de la requête apparaissent quelque part.
    final candidateWords = candidate
        .split(' ')
        .where((w) => w.isNotEmpty)
        .toList();
    var allWordsFound = true;
    var wordScore = 0;
    for (final word in queryWords) {
      var bestForWord = 10;
      for (final candidateWord in candidateWords) {
        if (candidateWord.startsWith(word)) {
          bestForWord = 0;
        } else if (candidateWord.contains(word)) {
          bestForWord = 1;
        } else {
          final distance = levenshtein(word, candidateWord, maxDistance: 2);
          if (distance <= 2) bestForWord = 2 + distance;
        }
        if (bestForWord == 0) break;
      }
      if (bestForWord == 10) {
        allWordsFound = false;
        break;
      }
      wordScore += bestForWord;
    }
    if (allWordsFound) return 3 + wordScore;

    // Faute de frappe sur le nom entier (« atasi » pour « atassi »).
    final distance = levenshtein(query, candidate, maxDistance: 2);
    if (distance <= 2) return 4 + distance;

    return 1000;
  }
}
