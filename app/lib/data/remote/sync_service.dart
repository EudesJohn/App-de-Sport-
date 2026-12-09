/// Envoi de l'outbox vers le cloud (étape 6).
///
/// La synchronisation réelle utilisera Supabase avec authentification ; tant
/// que la connexion au compte n'est pas branchée dans l'application, un
/// service simulé accepte les paquets pour que le parcours reste complet et
/// testable (même approche que les paiements simulés).
library;

import '../../domain/sync/outbox.dart';

/// Résultat d'une tentative de synchronisation, affiché dans les réglages.
class ResultatSynchro {
  const ResultatSynchro({
    this.envoyes = 0,
    this.restants = 0,
    this.erreur,
    this.simule = true,
  });

  final int envoyes;
  final int restants;
  final String? erreur;

  /// Vrai quand aucun serveur n'est configuré (synchro simulée).
  final bool simule;

  bool get reussi => erreur == null;

  String get message {
    if (erreur != null) return erreur!;
    if (envoyes == 0) return 'Tout est déjà synchronisé.';
    return '$envoyes élément${envoyes > 1 ? 's' : ''} envoyé${envoyes > 1 ? 's' : ''}, '
        '$restants en attente.';
  }
}

/// Contrat d'envoi d'un paquet d'écritures.
abstract class ServiceSynchro {
  /// Retourne `true` si le serveur a accepté le paquet.
  Future<bool> envoyer(List<EntreeOutbox> lot);

  bool get estSimule;
}

/// Service simulé : accepte tous les paquets, sauf panne forcée.
class SynchroSimulee implements ServiceSynchro {
  SynchroSimulee({
    this.enPanne = false,
    this.delai = const Duration(milliseconds: 400),
  });

  bool enPanne;
  final Duration delai;
  int appels = 0;

  @override
  bool get estSimule => true;

  @override
  Future<bool> envoyer(List<EntreeOutbox> lot) async {
    appels++;
    await Future<void>.delayed(delai);
    return !enPanne && lot.isNotEmpty;
  }
}
