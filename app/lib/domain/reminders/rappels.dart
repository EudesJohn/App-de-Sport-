/// Rappels locaux : repas et eau (F6.1, F6.2).
///
/// Le domaine ne connaît ni les notifications ni les fuseaux horaires : il
/// calcule seulement les heures de rappel à programmer. L'écran de réglages et
/// le service de notifications s'appuient dessus.
library;

/// Ce pour quoi on rappelle l'utilisateur.
enum RappelType {
  petitDejeuner('Petit-déjeuner', 7, 30),
  dejeuner('Déjeuner', 12, 30),
  diner('Dîner', 19, 30),
  eau('De l\'eau', 10, 0);

  const RappelType(this.label, this.heureParDefaut, this.minuteParDefaut);

  final String label;
  final int heureParDefaut;
  final int minuteParDefaut;
}

/// Un rappel quotidien, à une heure fixe.
class Rappel {
  const Rappel({
    required this.type,
    required this.heure,
    required this.minute,
    this.actif = true,
  });

  final RappelType type;
  final int heure;
  final int minute;
  final bool actif;

  /// Rappel par défaut d'un type (désactivé hors repas, activable par
  /// l'utilisateur).
  factory Rappel.parDefaut(RappelType type, {bool actif = true}) => Rappel(
    type: type,
    heure: type.heureParDefaut,
    minute: type.minuteParDefaut,
    actif: actif,
  );

  String get heureText =>
      '${heure.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  String get libelle => '${type.label} · $heureText';

  /// Prochaine occurrence après [depuis] (aujourd'hui si l'heure n'est pas
  /// encore passée, sinon demain).
  DateTime prochaineOccurrence(DateTime depuis) {
    final candidat = DateTime(
      depuis.year,
      depuis.month,
      depuis.day,
      heure,
      minute,
    );
    if (candidat.isAfter(depuis)) return candidat;
    return candidat.add(const Duration(days: 1));
  }

  Rappel copyWith({int? heure, int? minute, bool? actif}) => Rappel(
    type: type,
    heure: heure ?? this.heure,
    minute: minute ?? this.minute,
    actif: actif ?? this.actif,
  );

  /// Corps du message de notification.
  String get message => switch (type) {
    RappelType.petitDejeuner =>
      'Petit-déjeuner : note ce que tu manges, même approximativement.',
    RappelType.dejeuner =>
      'Déjeuner : prends ta portion habituelle, sans te priver.',
    RappelType.diner =>
      'Dîner : une assiette équilibrée, puis note-la dans NutriSnap.',
    RappelType.eau => 'Un verre d\'eau ? Pense à boire régulièrement.',
  };

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'heure': heure,
    'minute': minute,
    'actif': actif,
  };

  factory Rappel.fromJson(Map<String, dynamic> json) => Rappel(
    type: RappelType.values.firstWhere(
      (type) => type.name == json['type'],
      orElse: () => RappelType.dejeuner,
    ),
    heure: (json['heure'] as num?)?.toInt() ?? 12,
    minute: (json['minute'] as num?)?.toInt() ?? 30,
    actif: json['actif'] as bool? ?? true,
  );
}

/// Préférences de rappel de l'appareil.
class PreferencesRappels {
  const PreferencesRappels({this.rappels = const [], this.actifs = true});

  final List<Rappel> rappels;

  /// Interrupteur général : coupe tous les rappels sans les oublier.
  final bool actifs;

  /// Trois rappels de repas activés, eau désactivée : valeur par défaut.
  static final PreferencesRappels parDefaut = PreferencesRappels(
    rappels: [
      Rappel.parDefaut(RappelType.petitDejeuner),
      Rappel.parDefaut(RappelType.dejeuner),
      Rappel.parDefaut(RappelType.diner),
      Rappel.parDefaut(RappelType.eau, actif: false),
    ],
  );

  List<Rappel> get rappelsActifs => actifs
      ? rappels.where((rappel) => rappel.actif).toList(growable: false)
      : const [];

  bool get aDesRappelsActifs => rappelsActifs.isNotEmpty;

  Rappel? pour(RappelType type) {
    for (final rappel in rappels) {
      if (rappel.type == type) return rappel;
    }
    return null;
  }

  PreferencesRappels avec(Rappel rappel) => PreferencesRappels(
    actifs: actifs,
    rappels: [
      for (final existant in rappels)
        if (existant.type == rappel.type) rappel else existant,
    ],
  );

  PreferencesRappels avecActifs(bool valeur) =>
      PreferencesRappels(rappels: rappels, actifs: valeur);

  /// Prochains rappels, triés, sur les [jours] prochains jours.
  List<({Rappel rappel, DateTime quand})> prochaines({
    required DateTime depuis,
    int jours = 2,
  }) {
    final resultat = <({Rappel rappel, DateTime quand})>[];
    for (final rappel in rappelsActifs) {
      var quand = rappel.prochaineOccurrence(depuis);
      for (var jour = 0; jour < jours; jour++) {
        resultat.add((rappel: rappel, quand: quand));
        quand = quand.add(const Duration(days: 1));
      }
    }
    resultat.sort((a, b) => a.quand.compareTo(b.quand));
    return resultat;
  }

  Map<String, dynamic> toJson() => {
    'rappels': rappels.map((rappel) => rappel.toJson()).toList(),
    'actifs': actifs,
  };

  factory PreferencesRappels.fromJson(Map<String, dynamic> json) {
    final bruts = (json['rappels'] as List<dynamic>?) ?? const [];
    final rappels = [
      for (final brut in bruts) Rappel.fromJson(brut as Map<String, dynamic>),
    ];
    if (rappels.isEmpty) return PreferencesRappels.parDefaut;
    return PreferencesRappels(
      rappels: rappels,
      actifs: json['actifs'] as bool? ?? true,
    );
  }
}
