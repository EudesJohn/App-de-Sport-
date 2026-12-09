/// Abonnements, offres et échéances.
///
/// Toute la logique d'échéance est ici, en Dart pur : elle est testée sans
/// Flutter et ne dépend pas du réseau. Le serveur reste la seule autorité sur
/// les droits ; ce module explique simplement à l'utilisateur où il en est.
library;

/// Type d'offre, aligné sur `plans.type` côté serveur.
enum TypeOffre { abonnement, pass, packScans, essai }

/// Une offre commerciale (prix en FCFA, jamais codé dans l'interface).
class Offre {
  const Offre({
    required this.id,
    required this.nom,
    required this.description,
    required this.prixFcfa,
    required this.dureeJours,
    required this.type,
    this.creditsScans = 0,
    this.actif = true,
  });

  final String id;
  final String nom;
  final String description;
  final int prixFcfa;
  final int dureeJours;
  final TypeOffre type;
  final int creditsScans;
  final bool actif;

  bool get estAbonnement =>
      type == TypeOffre.abonnement || type == TypeOffre.pass;
  bool get estPack => type == TypeOffre.packScans;

  /// Prix par mois, pour comparer mensuel et annuel.
  double get prixMensuelEquivalent =>
      dureeJours <= 0 ? prixFcfa.toDouble() : prixFcfa * 30 / dureeJours;

  factory Offre.fromJson(Map<String, dynamic> json) => Offre(
    id: json['id'] as String,
    nom: json['nom'] as String,
    description: (json['description'] as String?) ?? '',
    prixFcfa: (json['prix_fcfa'] as num).toInt(),
    dureeJours: (json['duree_jours'] as num?)?.toInt() ?? 0,
    type: switch (json['type']) {
      'pass' => TypeOffre.pass,
      'pack_scans' => TypeOffre.packScans,
      'essai' => TypeOffre.essai,
      _ => TypeOffre.abonnement,
    },
    creditsScans: (json['credits_scans'] as num?)?.toInt() ?? 0,
    actif: json['actif'] as bool? ?? true,
  );
}

/// Statut d'abonnement, aligné sur `abonnements.statut`.
enum StatutAbonnement { essai, actif, expire, annule, aucun }

/// L'abonnement courant tel que le serveur le décrit.
class Abonnement {
  const Abonnement({
    required this.plan,
    required this.statut,
    required this.fin,
    this.renouvellementAuto = false,
  });

  final String plan;
  final StatutAbonnement statut;
  final DateTime fin;
  final bool renouvellementAuto;

  bool get vivant =>
      (statut == StatutAbonnement.actif || statut == StatutAbonnement.essai) &&
      fin.isAfter(DateTime.now());

  factory Abonnement.fromJson(Map<String, dynamic> json) => Abonnement(
    plan: json['plan'] as String,
    statut: switch (json['statut']) {
      'essai' => StatutAbonnement.essai,
      'actif' => StatutAbonnement.actif,
      'expire' => StatutAbonnement.expire,
      'annule' => StatutAbonnement.annule,
      _ => StatutAbonnement.aucun,
    },
    fin: DateTime.parse(json['fin'] as String),
    renouvellementAuto: json['renouvellement_auto'] as bool? ?? false,
  );
}

/// Où en est l'abonnement par rapport à aujourd'hui.
enum SituationEcheance { aucun, loin, proche, imminent, grace, expire }

/// Analyse d'échéance : rappels J-3 / J-1, période de grâce de 2 jours.
class Echeance {
  const Echeance({
    required this.situation,
    required this.joursRestants,
    this.plan,
  });

  final SituationEcheance situation;

  /// Jours restants avant la fin (négatif après la fin).
  final int joursRestants;

  final String? plan;

  /// L'utilisateur garde ses droits pendant la grâce (2 jours).
  static const int joursDeGrace = 2;

  /// Calcule l'état à une date donnée (injectable pour les tests).
  static Echeance evaluer(Abonnement? abonnement, {DateTime? maintenant}) {
    if (abonnement == null || abonnement.statut == StatutAbonnement.aucun) {
      return const Echeance(
        situation: SituationEcheance.aucun,
        joursRestants: 0,
      );
    }

    final reference = maintenant ?? DateTime.now();
    final fin = DateTime(
      abonnement.fin.year,
      abonnement.fin.month,
      abonnement.fin.day,
    );
    final jour = DateTime(reference.year, reference.month, reference.day);
    final jours = fin.difference(jour).inDays;

    final situation = switch (jours) {
      < -joursDeGrace => SituationEcheance.expire,
      < 0 => SituationEcheance.grace,
      0 || 1 => SituationEcheance.imminent,
      2 || 3 => SituationEcheance.proche,
      _ => SituationEcheance.loin,
    };

    return Echeance(
      situation: situation,
      joursRestants: jours,
      plan: abonnement.plan,
    );
  }

  /// Vrai si le bandeau doit s'afficher dans l'application.
  bool get afficherBandeau =>
      situation == SituationEcheance.proche ||
      situation == SituationEcheance.imminent ||
      situation == SituationEcheance.grace;

  /// Phrase du bandeau, en français simple. Aucune culpabilisation.
  String get message => switch (situation) {
    SituationEcheance.proche =>
      'Ton offre se termine dans $joursRestants jours. Renouvelle quand tu veux.',
    SituationEcheance.imminent =>
      joursRestants <= 0
          ? 'Ton offre se termine aujourd\'hui.'
          : 'Ton offre se termine demain.',
    SituationEcheance.grace =>
      'Ton offre est terminée, mais tu gardes l\'accès encore ${joursRestants + joursDeGrace} jours.',
    SituationEcheance.expire =>
      'Ton offre a expiré : retour à l\'offre gratuite.',
    _ => '',
  };

  /// Le renouvellement doit-il être proposé (bouton « Renouveler ») ?
  bool get proposerRenouvellement =>
      situation == SituationEcheance.proche ||
      situation == SituationEcheance.imminent ||
      situation == SituationEcheance.grace;

  /// Faut-il rappeler par notification ? (J-3 et J-1, une fois chacun)
  bool get rappelDuJour =>
      situation == SituationEcheance.proche && joursRestants == 3 ||
      situation == SituationEcheance.imminent && joursRestants == 1;
}

/// Économie d'un abonnement annuel par rapport à 12 mensualités.
class EconomieAnnuelle {
  const EconomieAnnuelle({required this.mensuel, required this.annuel});

  final Offre mensuel;
  final Offre annuel;

  double get economieFcfa =>
      (mensuel.prixFcfa * 12 - annuel.prixFcfa).toDouble();

  double get pourcentage =>
      mensuel.prixFcfa == 0 ? 0 : economieFcfa / (mensuel.prixFcfa * 12) * 100;

  String get libelle =>
      'Économise ${economieFcfa.round()} FCFA '
      '(${pourcentage.round()} %)';
}
