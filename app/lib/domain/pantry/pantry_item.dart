/// « Mes vivres » : ce que l'utilisateur a chez lui.
///
/// Le garde-manger est volontairement tolérant : un vivre peut être un aliment
/// du catalogue, ou un simple nom saisi à la main (« poisson séché du marché »).
/// Les quantités sont facultatives — beaucoup de foyers n'en ont pas — et ne
/// servent qu'à affiner l'affichage, jamais à bloquer une proposition.
library;

import '../models/food.dart';

/// Un vivre du garde-manger.
class PantryItem {
  const PantryItem({
    required this.id,
    required this.nom,
    this.foodId,
    this.quantite,
    this.unite,
    this.prioritaire = false,
    this.peremptionLe,
    this.ajouteLe,
  });

  final String id;

  /// Nom affiché. Toujours rempli, même quand [foodId] est renseigné : si le
  /// catalogue change, l'utilisateur doit continuer à reconnaître son vivre.
  final String nom;

  /// Aliment du catalogue, ou `null` pour une saisie libre.
  final String? foodId;

  /// Quantité approximative, dans [unite] (facultative).
  final double? quantite;

  /// Slug d'unité : `bol`, `cuillere_soupe`, `morceau`… (facultative).
  final String? unite;

  /// « Utiliser d'abord ce qui va se périmer » : priorité choisie à la main.
  final bool prioritaire;

  /// Date limite de consommation, si l'utilisateur la connaît.
  final DateTime? peremptionLe;

  final DateTime? ajouteLe;

  bool get aSaisirUneQuantite => quantite != null && unite != null;

  /// Vrai si le vivre est marqué prioritaire ou périme bientôt.
  bool urgent({DateTime? maintenant, int jours = 3}) {
    if (prioritaire) return true;
    final limite = peremptionLe;
    if (limite == null) return false;
    final reference = maintenant ?? DateTime.now();
    final fin = DateTime(
      reference.year,
      reference.month,
      reference.day,
    ).add(Duration(days: jours));
    return !limite.isAfter(fin);
  }

  /// « 2 bols », « 3 morceaux », ou une chaîne vide si non renseigné.
  String get affichageQuantite {
    final q = quantite;
    final u = unite;
    if (q == null || u == null) return '';
    return '${formatQuantity(q)} ${uniteLabel(u)}';
  }

  PantryItem copyWith({
    String? nom,
    String? foodId,
    double? quantite,
    String? unite,
    bool? prioritaire,
    DateTime? peremptionLe,
  }) => PantryItem(
    id: id,
    nom: nom ?? this.nom,
    foodId: foodId ?? this.foodId,
    quantite: quantite ?? this.quantite,
    unite: unite ?? this.unite,
    prioritaire: prioritaire ?? this.prioritaire,
    peremptionLe: peremptionLe ?? this.peremptionLe,
    ajouteLe: ajouteLe,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'nom': nom,
    if (foodId != null) 'aliment_id': foodId,
    if (quantite != null) 'quantite': quantite,
    if (unite != null) 'unite': unite,
    'prioritaire': prioritaire,
    if (peremptionLe != null)
      'peremption_le': peremptionLe!.toIso8601String().split('T').first,
    if (ajouteLe != null) 'cree_le': ajouteLe!.toIso8601String(),
  };

  factory PantryItem.fromJson(Map<String, dynamic> json) => PantryItem(
    id: json['id'] as String,
    nom: json['nom'] as String? ?? '',
    foodId: json['aliment_id'] as String?,
    quantite: (json['quantite'] as num?)?.toDouble(),
    unite: json['unite'] as String?,
    prioritaire: json['prioritaire'] as bool? ?? false,
    peremptionLe: json['peremption_le'] == null
        ? null
        : DateTime.parse(json['peremption_le'] as String),
    ajouteLe: json['cree_le'] == null
        ? null
        : DateTime.parse(json['cree_le'] as String),
  );
}

/// Libellé français d'un slug d'unité, pour l'affichage uniquement.
String uniteLabel(String slug) => switch (slug) {
  'cuillere_soupe' => 'cuillère à soupe',
  'cuillere_cafe' => 'cuillère à café',
  'louche' => 'louche',
  'bol' => 'bol',
  'tasse' => 'tasse',
  'poignee' => 'poignée',
  'morceau' => 'morceau',
  'part' => 'part',
  'verre' => 'verre',
  'tranche' => 'tranche',
  'sachet' => 'sachet',
  'assiette' => 'assiette',
  'portion' => 'portion',
  'gramme' => 'g',
  _ => slug,
};
