/// File d'attente persistée et synchronisation.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/stockage_local.dart';
import '../../data/remote/sync_service.dart';
import '../../domain/sync/outbox.dart';
import '../stockage/stockage_providers.dart';

/// Outbox persistée : chaque écriture hors ligne est immédiatement enregistrée
/// sur l'appareil, puis poussée par paquets quand le réseau le permet.
class OutboxController extends Notifier<Outbox> {
  @override
  Outbox build() {
    final stockage = ref.watch(stockageProvider);
    final brut = stockage.lireListe(ClesStockage.outbox);
    if (brut.isEmpty) return Outbox.vide;
    return Outbox.fromJson(brut);
  }

  void _sauver() {
    ref.read(stockageProvider).ecrireJson(ClesStockage.outbox, state.toJson());
  }

  /// Ajoute une écriture à envoyer. Le dédoublonnage par entité + identifiant
  /// évite d'envoyer deux fois la même fiche modifiée hors ligne.
  void enregistrer({
    required EntiteSync entite,
    required String entiteId,
    required Map<String, dynamic> payload,
    DateTime? creeLe,
  }) {
    state = state.enregistrer(
      entite: entite,
      entiteId: entiteId,
      payload: payload,
      creeLe: creeLe ?? DateTime.now(),
    );
    _sauver();
  }

  /// Envoie le prochain paquet. Ne lève jamais : l'erreur est renvoyée pour
  /// être affichée, et les données restent sur l'appareil.
  Future<ResultatSynchro> synchroniser() async {
    final lot = state.prochainLot();
    if (lot.isEmpty) {
      return ResultatSynchro(
        restants: 0,
        simule: ref.read(serviceSynchroProvider).estSimule,
      );
    }
    final ids = [for (final entree in lot) entree.id];
    bool accepte;
    try {
      accepte = await ref.read(serviceSynchroProvider).envoyer(lot);
    } catch (_) {
      accepte = false;
    }

    final maintenant = DateTime.now();
    state = accepte
        ? state.marquerEnvoye(ids, maintenant).purger(maintenant: maintenant)
        : state.marquerEchec(ids, 'Envoi impossible');
    _sauver();

    return ResultatSynchro(
      envoyes: accepte ? ids.length : 0,
      restants: state.tailleEnAttente,
      erreur: accepte
          ? null
          : 'Synchronisation impossible pour l\'instant. Tes données restent '
                'sur l\'appareil et repartiront plus tard.',
      simule: ref.read(serviceSynchroProvider).estSimule,
    );
  }

  /// Vide l'outbox (réglages, après avertissement).
  void vider() {
    state = Outbox.vide;
    _sauver();
  }
}

final outboxProvider = NotifierProvider<OutboxController, Outbox>(
  OutboxController.new,
);

/// Service d'envoi : simulé tant que l'application n'est pas reliée à un compte.
final serviceSynchroProvider = Provider<ServiceSynchro>(
  (ref) => SynchroSimulee(),
);
