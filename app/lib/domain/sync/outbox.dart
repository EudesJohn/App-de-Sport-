/// File d'attente de synchronisation (cf. §6.3).
///
/// Toute écriture faite hors ligne est d'abord enregistrée localement, puis
/// poussée vers Supabase par paquets dès que le réseau revient. L'outbox est du
/// Dart pur : elle est testable avec `dart test` et ne dépend d'aucun client.
library;

/// Nature de l'objet à synchroniser.
enum EntiteSync {
  repas,
  poids,
  eau,
  marche,
  profil,
  gardeManger,
  listeCourses;

  static EntiteSync? depuisNom(String? nom) {
    for (final valeur in EntiteSync.values) {
      if (valeur.name == nom) return valeur;
    }
    return null;
  }

  String get libelle => switch (this) {
    EntiteSync.repas => 'repas',
    EntiteSync.poids => 'pesée',
    EntiteSync.eau => 'eau',
    EntiteSync.marche => 'marche',
    EntiteSync.profil => 'profil',
    EntiteSync.gardeManger => 'garde-manger',
    EntiteSync.listeCourses => 'liste de courses',
  };
}

/// Une écriture en attente d'envoi.
class EntreeOutbox {
  const EntreeOutbox({
    required this.id,
    required this.entite,
    required this.entiteId,
    required this.payload,
    required this.creeLe,
    this.tentatives = 0,
    this.derniereErreur,
    this.envoyeLe,
  });

  /// Identifiant local de l'entrée (unique dans l'outbox).
  final String id;
  final EntiteSync entite;

  /// Identifiant de l'objet métier concerné, stable côté serveur.
  final String entiteId;
  final Map<String, dynamic> payload;
  final DateTime creeLe;
  final int tentatives;
  final String? derniereErreur;
  final DateTime? envoyeLe;

  bool get enAttente => envoyeLe == null;

  EntreeOutbox copyWith({
    int? tentatives,
    String? derniereErreur,
    DateTime? envoyeLe,
  }) => EntreeOutbox(
    id: id,
    entite: entite,
    entiteId: entiteId,
    payload: payload,
    creeLe: creeLe,
    tentatives: tentatives ?? this.tentatives,
    derniereErreur: derniereErreur ?? this.derniereErreur,
    envoyeLe: envoyeLe ?? this.envoyeLe,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'entite': entite.name,
    'entiteId': entiteId,
    'payload': payload,
    'creeLe': creeLe.toIso8601String(),
    'tentatives': tentatives,
    if (derniereErreur != null) 'derniereErreur': derniereErreur,
    if (envoyeLe != null) 'envoyeLe': envoyeLe!.toIso8601String(),
  };

  /// Retourne `null` si l'entrée est illisible (donnée corrompue ou ancienne
  /// version) : l'outbox ignore alors la ligne au lieu de planter.
  static EntreeOutbox? fromJson(Map<String, dynamic> json) {
    final entite = EntiteSync.depuisNom(json['entite'] as String?);
    final id = json['id'] as String?;
    final entiteId = json['entiteId'] as String?;
    final creeLe = DateTime.tryParse(json['creeLe'] as String? ?? '');
    if (entite == null || id == null || entiteId == null || creeLe == null) {
      return null;
    }
    return EntreeOutbox(
      id: id,
      entite: entite,
      entiteId: entiteId,
      payload: Map<String, dynamic>.from(
        json['payload'] as Map? ?? const <String, dynamic>{},
      ),
      creeLe: creeLe,
      tentatives: (json['tentatives'] as num?)?.toInt() ?? 0,
      derniereErreur: json['derniereErreur'] as String?,
      envoyeLe: DateTime.tryParse(json['envoyeLe'] as String? ?? ''),
    );
  }
}

/// File d'attente locale, immuable.
class Outbox {
  const Outbox({this.entries = const <EntreeOutbox>[]});

  /// Outbox vide, état de départ d'une installation neuve.
  static const Outbox vide = Outbox();

  /// Après ce nombre d'échecs, l'entrée est considérée comme bloquée : elle
  /// reste visible dans les réglages mais n'est plus renvoyée automatiquement.
  static const int tentativesMax = 5;

  /// Nombre d'entrées envoyées à chaque paquet.
  static const int taillePaquet = 20;

  /// Durée pendant laquelle une entrée envoyée reste en base (purge ensuite).
  static const Duration retentionEnvoyees = Duration(days: 7);

  final List<EntreeOutbox> entries;

  /// Entrées jamais tentées ou réessayables.
  List<EntreeOutbox> get enAttente => entries
      .where((e) => e.enAttente && e.tentatives < tentativesMax)
      .toList(growable: false);

  /// Entrées qui ont échoué trop de fois : à traiter à la main.
  List<EntreeOutbox> get bloquees => entries
      .where((e) => e.enAttente && e.tentatives >= tentativesMax)
      .toList(growable: false);

  List<EntreeOutbox> get envoyees =>
      entries.where((e) => !e.enAttente).toList(growable: false);

  int get tailleEnAttente => entries.where((e) => e.enAttente).length;
  bool get estVideEnAttente => tailleEnAttente == 0;

  /// Enregistre une écriture. Si la même entité et le même identifiant sont
  /// déjà en attente, le payload est remplacé au lieu d'être dupliqué : une
  /// fiche modifiée deux fois hors ligne ne part qu'une fois.
  Outbox enregistrer({
    required EntiteSync entite,
    required String entiteId,
    required Map<String, dynamic> payload,
    required DateTime creeLe,
    String? id,
  }) {
    final existante = entries.indexWhere(
      (e) => e.entite == entite && e.entiteId == entiteId && e.enAttente,
    );
    final entreeId = id ?? '$entiteId:${creeLe.microsecondsSinceEpoch}';
    if (existante >= 0) {
      final remplacee = entries[existante];
      final nouvelles = List<EntreeOutbox>.from(entries);
      nouvelles[existante] = EntreeOutbox(
        id: remplacee.id,
        entite: entite,
        entiteId: entiteId,
        payload: payload,
        creeLe: remplacee.creeLe,
        tentatives: remplacee.tentatives,
      );
      return Outbox(entries: nouvelles);
    }
    return Outbox(
      entries: [
        ...entries,
        EntreeOutbox(
          id: entreeId,
          entite: entite,
          entiteId: entiteId,
          payload: payload,
          creeLe: creeLe,
        ),
      ],
    );
  }

  /// Lot à envoyer maintenant, dans l'ordre chronologique.
  List<EntreeOutbox> prochainLot({int taille = taillePaquet}) {
    final triees = enAttente.toList(growable: false)
      ..sort((a, b) => a.creeLe.compareTo(b.creeLe));
    return triees.take(taille).toList(growable: false);
  }

  /// Marque un lot comme accepté par le serveur.
  Outbox marquerEnvoye(Iterable<String> ids, DateTime quand) {
    final ensemble = ids.toSet();
    return Outbox(
      entries: [
        for (final entree in entries)
          ensemble.contains(entree.id)
              ? entree.copyWith(envoyeLe: quand)
              : entree,
      ],
    );
  }

  /// Marque un lot en échec : le compteur de tentatives augmente et l'erreur
  /// est conservée pour l'afficher dans les réglages.
  Outbox marquerEchec(Iterable<String> ids, String erreur) {
    final ensemble = ids.toSet();
    return Outbox(
      entries: [
        for (final entree in entries)
          ensemble.contains(entree.id)
              ? entree.copyWith(
                  tentatives: entree.tentatives + 1,
                  derniereErreur: erreur,
                )
              : entree,
      ],
    );
  }

  /// Retire les entrées envoyées depuis plus de [retentionEnvoyees].
  Outbox purger({required DateTime maintenant}) {
    final limite = maintenant.subtract(retentionEnvoyees);
    return Outbox(
      entries: [
        for (final entree in entries)
          if (entree.envoyeLe == null || entree.envoyeLe!.isAfter(limite))
            entree,
      ],
    );
  }

  List<Map<String, dynamic>> toJson() => [
    for (final entree in entries) entree.toJson(),
  ];

  /// Reconstruit l'outbox en ignorant les entrées illisibles.
  factory Outbox.fromJson(List<dynamic> json) => Outbox(
    entries: [
      for (final item in json)
        if (item is Map)
          if (EntreeOutbox.fromJson(Map<String, dynamic>.from(item))
              case final entree?)
            entree,
    ],
  );
}
