/// Compteur local d'analyses photo du jour (prévention du 429).
///
/// La source de vérité du quota reste le serveur (`quotas_ia`) ; ce compteur
/// évite d'envoyer une requête inutile et d'attendre une erreur. Il est remis à
/// zéro automatiquement au changement de jour.
library;

class QuotaLocal {
  const QuotaLocal({required this.jour, this.analyses = 0, this.limite = 3});

  /// Jour concerné (heure ignorée).
  final DateTime jour;
  final int analyses;
  final int limite;

  factory QuotaLocal.aujourdhui(DateTime date, {int limite = 3}) => QuotaLocal(
    jour: DateTime(date.year, date.month, date.day),
    limite: limite,
  );

  int get restantes {
    final reste = limite - analyses;
    return reste < 0 ? 0 : reste;
  }

  bool get epuise => restantes == 0;

  /// Consomme une analyse, en repartant de zéro si le jour a changé.
  QuotaLocal consommer(DateTime maintenant) {
    final aujourdhui = DateTime(
      maintenant.year,
      maintenant.month,
      maintenant.day,
    );
    if (aujourdhui != jour) {
      return QuotaLocal(jour: aujourdhui, analyses: 1, limite: limite);
    }
    return QuotaLocal(jour: jour, analyses: analyses + 1, limite: limite);
  }

  /// Aligne la limite sur l'offre de l'utilisateur (gratuit, premium…).
  QuotaLocal avecLimite(int nouvelleLimite) =>
      QuotaLocal(jour: jour, analyses: analyses, limite: nouvelleLimite);

  QuotaLocal auJour(DateTime date) {
    final cible = DateTime(date.year, date.month, date.day);
    if (cible == jour) return this;
    return QuotaLocal(jour: cible, limite: limite);
  }

  Map<String, dynamic> toJson() => {
    'jour': jour.toIso8601String(),
    'analyses': analyses,
    'limite': limite,
  };

  factory QuotaLocal.fromJson(Map<String, dynamic> json) => QuotaLocal(
    jour: DateTime.parse(json['jour'] as String),
    analyses: (json['analyses'] as num?)?.toInt() ?? 0,
    limite: (json['limite'] as num?)?.toInt() ?? 3,
  );
}
