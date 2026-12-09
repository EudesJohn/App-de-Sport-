/// Portions usuelles d'Afrique de l'Ouest.
///
/// Personne ne pèse son assiette : on compte des louches, des bols, des
/// cuillères, des morceaux. Ce fichier donne les portions proposées quand un
/// aliment n'a pas encore ses propres mesures, et une phrase lisible pour
/// chaque quantité.
library;

import '../models/food.dart';

/// Une portion que l'utilisateur peut choisir.
class PortionUsuelle {
  const PortionUsuelle({
    required this.label,
    required this.grams,
    required this.unite,
  });

  /// Nom affiché : « Louche », « Bol », « Cuillère à soupe ».
  final String label;

  /// Équivalent en grammes, utilisé uniquement pour le calcul local.
  final double grams;

  /// Clé technique enregistrée avec la ligne de journal.
  final String unite;

  double grammesPour(double quantite) => grams * (quantite <= 0 ? 1 : quantite);
}

/// Portions génériques, dans l'ordre où elles sont proposées.
const List<PortionUsuelle> portionsGeneriques = [
  PortionUsuelle(label: 'Louche', grams: 120, unite: 'louche'),
  PortionUsuelle(label: 'Bol', grams: 250, unite: 'bol'),
  PortionUsuelle(label: 'Assiette', grams: 300, unite: 'assiette'),
  PortionUsuelle(label: 'Cuillère à soupe', grams: 13, unite: 'cuillere_soupe'),
  PortionUsuelle(label: 'Cuillère à café', grams: 5, unite: 'cuillere_cafe'),
  PortionUsuelle(label: 'Tasse', grams: 200, unite: 'tasse'),
  PortionUsuelle(label: 'Verre', grams: 200, unite: 'verre'),
  PortionUsuelle(label: 'Morceau', grams: 100, unite: 'morceau'),
  PortionUsuelle(label: 'Tranche', grams: 30, unite: 'tranche'),
  PortionUsuelle(label: 'Part', grams: 200, unite: 'part'),
  PortionUsuelle(label: 'Pincée', grams: 2, unite: 'pincee'),
  PortionUsuelle(label: 'Sachet', grams: 50, unite: 'sachet'),
];

/// Portions proposées pour un aliment : ses propres mesures d'abord, sinon les
/// portions génériques. Une mesure du catalogue devient une portion usuelle.
List<PortionUsuelle> portionsPour(Food? aliment) {
  final mesures = aliment?.measures ?? const <FoodMeasure>[];
  if (mesures.isEmpty) return portionsGeneriques;
  return [
    for (final mesure in mesures)
      PortionUsuelle(
        label: mesure.displayLabel,
        grams: mesure.grams,
        unite: _uniteDe(mesure.label),
      ),
  ];
}

/// La portion la plus parlante pour résumer un aliment dans une liste.
PortionUsuelle portionCourante(Food? aliment) {
  final portions = portionsPour(aliment);
  for (final portion in portions) {
    if (portion.unite == 'louche' || portion.unite == 'bol') return portion;
  }
  return portions.first;
}

/// « 2 louches », « 1,5 bol », « 3 cuillères à soupe ».
String textePortion(double quantite, String label) {
  final nombre = quantite == quantite.roundToDouble()
      ? quantite.toStringAsFixed(0)
      : quantite.toStringAsFixed(1).replaceAll('.', ',');
  final mot = label.toLowerCase();
  if (quantite <= 1) return '$nombre $mot';
  return '$nombre ${_pluriel(mot)}';
}

/// Pluriel des portions : « louches », « morceaux », « pincées ».
String _pluriel(String mot) {
  final dernierMot = mot.split(' ').last;
  final pluriels = <String, String>{
    'morceau': 'morceaux',
    'pincée': 'pincées',
    'pincee': 'pincees',
    'part': 'parts',
  };
  if (pluriels.containsKey(dernierMot)) {
    return mot.substring(0, mot.length - dernierMot.length) +
        pluriels[dernierMot]!;
  }
  return mot.endsWith('s') ? mot : '${mot}s';
}

String _uniteDe(String label) {
  final minuscule = label.toLowerCase();
  if (minuscule.contains('louche')) return 'louche';
  if (minuscule.contains('bol')) return 'bol';
  if (minuscule.contains('assiette')) return 'assiette';
  if (minuscule.contains('cuillère à soupe') ||
      minuscule.contains('cuillere a soupe')) {
    return 'cuillere_soupe';
  }
  if (minuscule.contains('cuillère à café') ||
      minuscule.contains('cuillere a cafe')) {
    return 'cuillere_cafe';
  }
  if (minuscule.contains('tasse')) return 'tasse';
  if (minuscule.contains('verre')) return 'verre';
  if (minuscule.contains('tranche')) return 'tranche';
  if (minuscule.contains('part')) return 'part';
  if (minuscule.contains('pincée') || minuscule.contains('pincee')) {
    return 'pincee';
  }
  if (minuscule.contains('sachet')) return 'sachet';
  return 'morceau';
}
