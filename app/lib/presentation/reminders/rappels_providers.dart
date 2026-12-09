/// Rappels : préférences persistées, prochaine échéance et rappel du moment.
///
/// Les rappels sont affichés dans l'application (bandeau sur le tableau de
/// bord) : pas de permission système à demander, et le comportement reste
/// vérifiable dans les tests.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/stockage_local.dart';
import '../../domain/reminders/rappels.dart';
import '../stockage/stockage_providers.dart';

class RappelsController extends Notifier<PreferencesRappels> {
  @override
  PreferencesRappels build() {
    final json = ref.watch(stockageProvider).lireObjet(ClesStockage.rappels);
    if (json == null) return PreferencesRappels.parDefaut;
    return PreferencesRappels.fromJson(json);
  }

  void _sauver() {
    ref.read(stockageProvider).ecrireJson(ClesStockage.rappels, state.toJson());
  }

  void basculerTous(bool actifs) {
    state = state.avecActifs(actifs);
    _sauver();
  }

  void changerHeure(RappelType type, int heure, int minute) {
    final actuel = state.pour(type) ?? Rappel.parDefaut(type, actif: false);
    state = state.avec(
      actuel.copyWith(heure: heure.clamp(0, 23), minute: minute.clamp(0, 59)),
    );
    _sauver();
  }

  void basculer(RappelType type, bool actif) {
    final actuel = state.pour(type) ?? Rappel.parDefaut(type, actif: false);
    state = state.avec(actuel.copyWith(actif: actif));
    _sauver();
  }
}

final rappelsProvider = NotifierProvider<RappelsController, PreferencesRappels>(
  RappelsController.new,
);

/// Prochain rappel actif, pour l'afficher dans les réglages.
final prochainRappelProvider = Provider<({Rappel rappel, DateTime quand})?>((
  ref,
) {
  final prefs = ref.watch(rappelsProvider);
  final prochaines = prefs.prochaines(depuis: DateTime.now(), jours: 1);
  return prochaines.isEmpty ? null : prochaines.first;
});

/// Rappel à afficher maintenant : un rappel actif dont l'heure est passée
/// depuis moins de 90 minutes. `null` sinon.
final rappelDuMomentProvider = Provider<Rappel?>((ref) {
  final prefs = ref.watch(rappelsProvider);
  if (!prefs.actifs) return null;
  final maintenant = DateTime.now();
  for (final rappel in prefs.rappelsActifs) {
    final heure = DateTime(
      maintenant.year,
      maintenant.month,
      maintenant.day,
      rappel.heure,
      rappel.minute,
    );
    final ecart = maintenant.difference(heure).inMinutes;
    if (ecart >= 0 && ecart <= 90) return rappel;
  }
  return null;
});
