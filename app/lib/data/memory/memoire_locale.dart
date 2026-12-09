/// Modèles des écrans « Mes vivres » stockés en mémoire.
///
/// Le stockage réel (Drift + Supabase) arrive à l'étape 3 : les contrôleurs
/// Riverpod de `pantry_providers.dart` remplaceront alors simplement leur état
/// par une lecture en base, sans toucher aux écrans.
library;

/// Une ligne de la liste de courses.
class LigneCourses {
  const LigneCourses({
    required this.nom,
    required this.quantite,
    required this.unite,
    this.alimentId,
    this.coche = false,
  });

  final String? alimentId;
  final String nom;
  final double quantite;
  final String unite;
  final bool coche;

  Map<String, dynamic> toJson() => {
    'aliment_id': alimentId,
    'nom': nom,
    'quantite': quantite,
    'unite': unite,
    'coche': coche,
  };

  factory LigneCourses.fromJson(Map<String, dynamic> json) => LigneCourses(
    alimentId: json['aliment_id'] as String?,
    nom: json['nom'] as String,
    quantite: (json['quantite'] as num).toDouble(),
    unite: json['unite'] as String,
    coche: json['coche'] as bool? ?? false,
  );

  LigneCourses copyWith({bool? coche}) => LigneCourses(
    alimentId: alimentId,
    nom: nom,
    quantite: quantite,
    unite: unite,
    coche: coche ?? this.coche,
  );
}
