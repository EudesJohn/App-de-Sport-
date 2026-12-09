/// Profil de l'utilisateur et objectif calorique calculé (étape 4).
///
/// Le profil est persisté sur l'appareil et mis dans la file de synchronisation
/// à chaque modification.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/stockage_local.dart';
import '../../domain/models/profile.dart';
import '../../domain/nutrition/calorie_plan.dart';
import '../../domain/sync/outbox.dart';
import '../stockage/stockage_providers.dart';
import '../sync/sync_providers.dart';

/// Profil unique de l'appareil, `null` tant que l'inscription n'est pas faite.
class ProfilController extends Notifier<UserProfile?> {
  static const String _entiteId = 'profil_local';

  @override
  UserProfile? build() {
    final json = ref.watch(stockageProvider).lireObjet(ClesStockage.profil);
    return json == null ? null : UserProfile.fromJson(json);
  }

  void _enregistrer(UserProfile? profil) {
    final stockage = ref.read(stockageProvider);
    if (profil == null) {
      stockage.ecrireJson(ClesStockage.profil, null);
    } else {
      stockage.ecrireJson(ClesStockage.profil, profil.toJson());
      ref
          .read(outboxProvider.notifier)
          .enregistrer(
            entite: EntiteSync.profil,
            entiteId: _entiteId,
            payload: profil.toJson(),
          );
    }
    state = profil;
  }

  void definir(UserProfile profil) => _enregistrer(profil);

  /// Modifie le profil existant (écran de paramètres).
  void modifier(UserProfile Function(UserProfile profil) transformation) {
    final actuel = state;
    if (actuel == null) return;
    _enregistrer(transformation(actuel));
  }

  void effacer() => _enregistrer(null);
}

final profilProvider = NotifierProvider<ProfilController, UserProfile?>(
  ProfilController.new,
);

/// Objectif du jour calculé à partir du profil, avec ses avertissements.
final planProvider = Provider<CaloriePlanOutcome?>((ref) {
  final profil = ref.watch(profilProvider);
  if (profil == null) return null;
  return const CaloriePlanCalculator().compute(profil);
});

/// Objectif calorique utilisé par le journal et les propositions de plats.
///
/// Tant qu'aucun profil n'est saisi, on garde un objectif provisoire : les
/// écrans restent utilisables avant l'inscription.
const double objectifProvisoireKcal = 2000;

final objectifKcalProvider = Provider<double>((ref) {
  final plan = ref.watch(planProvider);
  if (plan is CaloriePlanReady) return plan.plan.targetKcal;
  return objectifProvisoireKcal;
});

/// Seuil de sécurité de la journée (1 200 kcal femme, 1 500 kcal homme).
final plancherKcalProvider = Provider<double>((ref) {
  final profil = ref.watch(profilProvider);
  return profil?.sex == Sex.male ? minKcalMale : minKcalFemale;
});
