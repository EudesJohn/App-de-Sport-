/// Résultat d'une analyse de photo, tel que renvoyé par l'IA (étape 5).
///
/// **Règle fondamentale** : l'analyse ne contient que des aliments, des
/// quantités et des unités usuelles. Aucune calorie, aucun gramme calculé : la
/// conversion en grammes puis en kilocalories est faite localement par
/// `scan_mapper.dart` avec la base d'aliments embarquée.
library;

/// Un aliment détecté sur la photo.
class AnalyseItem {
  const AnalyseItem({
    required this.nom,
    required this.quantite,
    required this.unite,
    this.confiance = 0.6,
    this.sauce = false,
    this.optionnel = false,
  });

  /// Nom de l'aliment en français, ou en langue locale (« atassi », « gari »).
  final String nom;

  /// Nombre d'unités (« 1 bol », « 2 cuillères à soupe »).
  final double quantite;

  /// Unité usuelle : `bol`, `louche`, `cuillere_soupe`, `g`, `piece`…
  final String unite;

  /// Confiance de la détection, de 0 à 1.
  final double confiance;

  /// Vrai pour une sauce / condiment ajouté (proposé en question à l'utilisateur).
  final bool sauce;

  /// Vrai pour un aliment que l'utilisateur peut retirer facilement (boisson…).
  final bool optionnel;

  String get portionText {
    final quantiteText = quantite == quantite.roundToDouble()
        ? quantite.toStringAsFixed(0)
        : quantite.toStringAsFixed(1).replaceAll('.', ',');
    return '$quantiteText ${unite.replaceAll('_', ' ')}';
  }

  AnalyseItem copyWith({
    String? nom,
    double? quantite,
    String? unite,
    double? confiance,
    bool? sauce,
    bool? optionnel,
  }) => AnalyseItem(
    nom: nom ?? this.nom,
    quantite: quantite ?? this.quantite,
    unite: unite ?? this.unite,
    confiance: confiance ?? this.confiance,
    sauce: sauce ?? this.sauce,
    optionnel: optionnel ?? this.optionnel,
  );

  Map<String, dynamic> toJson() => {
    'nom': nom,
    'quantite': quantite,
    'unite': unite,
    'confiance': confiance,
    'sauce': sauce,
    'optionnel': optionnel,
  };

  factory AnalyseItem.fromJson(Map<String, dynamic> json) => AnalyseItem(
    nom: (json['nom'] ?? json['name']) as String,
    quantite:
        ((json['quantite'] ?? json['quantity'] ?? json['grams']) as num?)
            ?.toDouble() ??
        1,
    unite: (json['unite'] ?? json['unit']) as String? ?? 'g',
    confiance:
        ((json['confiance'] ?? json['confidence']) as num?)?.toDouble() ?? 0.6,
    sauce: json['sauce'] as bool? ?? false,
    optionnel: json['optionnel'] as bool? ?? false,
  );
}

/// Une analyse complète : plat principal, ingrédients, questions à poser.
class AnalysePhoto {
  const AnalysePhoto({
    this.plat,
    this.confiance = 0.5,
    this.items = const [],
    this.questions = const [],
    this.depuisCache = false,
  });

  /// Nom du plat reconnu, `null` si l'IA ne se prononce pas.
  final String? plat;

  /// Confiance globale (0 à 1) : pilote la largeur de la fourchette affichée.
  final double confiance;

  final List<AnalyseItem> items;

  /// Questions à poser à l'utilisateur (« Sauce arachide ou tomate ? »).
  final List<String> questions;

  /// Vrai si le résultat vient du cache local : aucune analyse consommée.
  final bool depuisCache;

  bool get hasItems => items.isNotEmpty;

  /// Ingrédients de la sauce, affichés séparément dans l'écran de correction.
  List<AnalyseItem> get sauces =>
      items.where((item) => item.sauce).toList(growable: false);

  /// Aliments principaux (hors sauces).
  List<AnalyseItem> get plats =>
      items.where((item) => !item.sauce).toList(growable: false);

  /// Clé stable du contenu (plat + aliments + portions), utilisée pour le cache
  /// d'assiette : deux photos de la même assiette réutilisent le même résultat.
  String get signature {
    final parts = [
      for (final item in items)
        '${item.nom.toLowerCase()}|${item.quantite.toStringAsFixed(1)}|${item.unite.toLowerCase()}',
    ]..sort();
    return '${(plat ?? '').toLowerCase()}::${parts.join(';')}';
  }

  AnalysePhoto copyWith({
    String? plat,
    double? confiance,
    List<AnalyseItem>? items,
    List<String>? questions,
    bool? depuisCache,
  }) => AnalysePhoto(
    plat: plat ?? this.plat,
    confiance: confiance ?? this.confiance,
    items: items ?? this.items,
    questions: questions ?? this.questions,
    depuisCache: depuisCache ?? this.depuisCache,
  );

  Map<String, dynamic> toJson() => {
    'plat': plat,
    'confiance': confiance,
    'items': items.map((item) => item.toJson()).toList(),
    'questions': questions,
  };

  factory AnalysePhoto.fromJson(Map<String, dynamic> json) => AnalysePhoto(
    plat: json['plat'] as String?,
    confiance: (json['confiance'] as num?)?.toDouble() ?? 0.5,
    items: [
      for (final brut in (json['items'] as List<dynamic>? ?? const []))
        AnalyseItem.fromJson(brut as Map<String, dynamic>),
    ],
    questions: ((json['questions'] as List<dynamic>?) ?? const [])
        .cast<String>(),
  );
}
