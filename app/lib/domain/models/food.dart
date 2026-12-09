/// Modèles de la base d'aliments.
///
/// Toutes les valeurs nutritionnelles sont exprimées **pour 100 g** de
/// l'aliment tel qu'il est consommé (cuit si le plat est cuit). Les aliments
/// sont toujours référencés par identifiant stable : une mise à jour distante
/// de la base ne doit jamais casser le journal alimentaire.
library;

/// Catégories utilisées pour le filtrage et l'affichage de la base locale.
enum FoodCategory {
  cerealesTubercules('Céréales et tubercules'),
  legumineuses('Légumineuses'),
  legumesFeuilles('Légumes et feuilles'),
  viandes('Viandes et abats'),
  poissons('Poissons et fruits de mer'),
  oeufs('Œufs et laitages'),
  huiles('Huiles et corps gras'),
  sauces('Sauces et condiments'),
  fruits('Fruits'),
  boissons('Boissons'),
  sucres('Produits sucrés'),
  platsComposes('Plats composés');

  const FoodCategory(this.label);

  /// Libellé français affiché à l'utilisateur.
  final String label;

  /// Correspondance avec les catégories du catalogue (`aliments.categorie`).
  static const Map<String, FoodCategory> _parCle = {
    'cereales_tubercules': FoodCategory.cerealesTubercules,
    'legumineuses': FoodCategory.legumineuses,
    'legumes': FoodCategory.legumesFeuilles,
    'proteines_animales': FoodCategory.viandes,
    'poissons': FoodCategory.poissons,
    'oeufs_laitages': FoodCategory.oeufs,
    'matieres_grosses': FoodCategory.huiles,
    'condiments': FoodCategory.sauces,
    'fruits': FoodCategory.fruits,
    'boissons': FoodCategory.boissons,
    'sucres_snacks': FoodCategory.sucres,
    'plats': FoodCategory.platsComposes,
    'importes': FoodCategory.platsComposes,
  };

  static FoodCategory fromId(String id) =>
      _parCle[id] ??
      FoodCategory.values.firstWhere(
        (c) => c.name == id,
        orElse: () => FoodCategory.platsComposes,
      );
}

/// Une mesure usuelle : « 1 cuillère à soupe de riz = 25 g ».
///
/// Les mesures usuelles sont la seule unité proposée à l'utilisateur en mode
/// recette guidée : la cible n'a pas de balance de cuisine (cf. §1.1).
class FoodMeasure {
  const FoodMeasure({
    required this.label,
    required this.grams,
    this.quantity = 1,
    this.unite = '',
  });

  /// Nom de l'unité, par exemple « cuillère à soupe », « bol », « louche ».
  final String label;

  /// Slug stable de l'unité (`cuillere_soupe`, `bol`…), utilisé en base et
  /// dans les recettes. Jamais affiché.
  final String unite;

  /// Nombre d'unités (1 cuillère, 1/2 bol…).
  final double quantity;

  /// Masse en grammes de [quantity] unité(s).
  final double grams;

  /// Libellé complet pour l'interface : « 1 bol (250 g) ».
  /// Libellé parlé, sans poids : « 1 bol », « 2 louches ».
  String get displayLabel => '${formatQuantity(quantity)} $label';

  Map<String, dynamic> toJson() => {
    'unite': unite,
    'libelle': label,
    'quantite': quantity,
    'grammes': grams,
  };

  factory FoodMeasure.fromJson(Map<String, dynamic> json) => FoodMeasure(
    label: (json['libelle'] ?? json['label']) as String,
    unite: (json['unite'] as String?) ?? '',
    quantity: ((json['quantite'] ?? json['quantity']) as num?)?.toDouble() ?? 1,
    grams: ((json['grammes'] ?? json['grams']) as num).toDouble(),
  );
}

/// Formate une quantité en évitant « 1.0 » : 1, 0,5, 1,5.
String formatQuantity(double value) {
  if (value == value.roundToDouble()) return value.toStringAsFixed(0);
  final text = value.toStringAsFixed(2);
  return text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
}

/// Un aliment de la base locale, avec ses valeurs pour 100 g.
class Food {
  const Food({
    required this.id,
    required this.name,
    required this.category,
    required this.kcalPer100g,
    required this.proteinPer100g,
    required this.carbsPer100g,
    required this.fatPer100g,
    this.measures = const [],
    this.aliases = const [],
    this.isCustom = false,
    this.isComposedDish = false,
  });

  final String id;
  final String name;
  final FoodCategory category;
  final double kcalPer100g;
  final double proteinPer100g;
  final double carbsPer100g;
  final double fatPer100g;

  /// Mesures usuelles connues pour cet aliment (vide si aucune).
  final List<FoodMeasure> measures;

  /// Noms alternatifs (fon, yoruba, variantes orthographiques) pour la recherche.
  final List<String> aliases;

  /// Aliment saisi par l'utilisateur : jamais écrasé par une mise à jour distante.
  final bool isCustom;

  /// Plat composé (pâte + sauce) : sert au mode photo et au mode léger.
  final bool isComposedDish;

  /// Calories pour [grams] grammes.
  double kcalFor(double grams) => kcalPer100g * grams / 100;

  double proteinFor(double grams) => proteinPer100g * grams / 100;

  double carbsFor(double grams) => carbsPer100g * grams / 100;

  double fatFor(double grams) => fatPer100g * grams / 100;

  /// Recherche la mesure par libellé français **ou** par slug
  /// (`cuillère à soupe` comme `cuillere_soupe`).
  FoodMeasure? measure(String? label) {
    if (label == null) return null;
    final cible = label.toLowerCase();
    for (final measure in measures) {
      if (measure.label.toLowerCase() == cible) return measure;
      if (measure.unite.isNotEmpty && measure.unite.toLowerCase() == cible) {
        return measure;
      }
    }
    return null;
  }

  /// Mesure par défaut proposée à l'utilisateur (la plus proche d'une portion).
  FoodMeasure? get defaultMeasure {
    if (measures.isEmpty) return null;
    return measures.first;
  }

  Food copyWith({
    String? id,
    String? name,
    FoodCategory? category,
    double? kcalPer100g,
    double? proteinPer100g,
    double? carbsPer100g,
    double? fatPer100g,
    List<FoodMeasure>? measures,
    List<String>? aliases,
    bool? isCustom,
    bool? isComposedDish,
  }) {
    return Food(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      kcalPer100g: kcalPer100g ?? this.kcalPer100g,
      proteinPer100g: proteinPer100g ?? this.proteinPer100g,
      carbsPer100g: carbsPer100g ?? this.carbsPer100g,
      fatPer100g: fatPer100g ?? this.fatPer100g,
      measures: measures ?? this.measures,
      aliases: aliases ?? this.aliases,
      isCustom: isCustom ?? this.isCustom,
      isComposedDish: isComposedDish ?? this.isComposedDish,
    );
  }

  /// Sérialisation au format du catalogue embarqué (`app/assets/db/aliments.json`).
  Map<String, dynamic> toJson() => {
    'id': id,
    'nom': name,
    'categorie': category.name,
    'kcal_100g': kcalPer100g,
    'proteines_100g': proteinPer100g,
    'glucides_100g': carbsPer100g,
    'lipides_100g': fatPer100g,
    'est_plat': isComposedDish,
    'est_personnalise': isCustom,
    'synonymes': aliases,
    'mesures': measures.map((m) => m.toJson()).toList(),
  };

  factory Food.fromJson(Map<String, dynamic> json) => Food(
    id: json['id'] as String,
    name: json['nom'] as String,
    category: FoodCategory.fromId(json['categorie'] as String? ?? ''),
    kcalPer100g: (json['kcal_100g'] as num).toDouble(),
    proteinPer100g: (json['proteines_100g'] as num?)?.toDouble() ?? 0,
    carbsPer100g: (json['glucides_100g'] as num?)?.toDouble() ?? 0,
    fatPer100g: (json['lipides_100g'] as num?)?.toDouble() ?? 0,
    measures: ((json['mesures'] as List<dynamic>?) ?? const [])
        .map((m) => FoodMeasure.fromJson(m as Map<String, dynamic>))
        .toList(),
    aliases: ((json['synonymes'] as List<dynamic>?) ?? const []).cast<String>(),
    isCustom: json['est_personnalise'] as bool? ?? false,
    isComposedDish: json['est_plat'] as bool? ?? false,
  );
}
