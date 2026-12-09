/// État de l'abonnement côté application.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/auth/service_auth.dart';
import '../../data/payments/offres_locales.dart';
import '../../data/payments/paiement_api.dart';
import '../../domain/payments/abonnement.dart';
import '../auth/auth_providers.dart';

/// API de paiement (réelle ou simulée selon la configuration de compilation).
final paiementApiProvider = Provider<PaiementApi>(
  (ref) => paiementApiDepuisEnvironnement(
    lireJeton: () => ref.read(serviceAuthProvider).jeton,
  ),
);

/// Seule la base décide des prix en mode connecté. Une erreur réseau ne
/// remplace jamais un tarif par une valeur inventée par le téléphone.
final catalogueOffresProvider = FutureProvider<List<Offre>>((ref) async {
  if (!supabaseConfigure) return kReleaseMode ? const [] : offresParDefaut;
  final lignes = await Supabase.instance.client
      .from('plans')
      .select()
      .eq('actif', true)
      .order('ordre');
  return lignes.map(Offre.fromJson).toList();
});

final offresProvider = Provider<List<Offre>>(
  (ref) =>
      ref.watch(catalogueOffresProvider).valueOrNull ??
      (!supabaseConfigure && !kReleaseMode ? offresParDefaut : const []),
);

final limitesPlansProvider = FutureProvider<Map<String, Map<String, num?>>>((
  ref,
) async {
  if (!supabaseConfigure) return const {};
  final lignes = await Supabase.instance.client
      .from('plan_limites')
      .select('plan,fonctionnalite,limite_par_jour,limite_totale');
  final result = <String, Map<String, num?>>{};
  for (final ligne in lignes) {
    final plan = ligne['plan'] as String;
    result.putIfAbsent(plan, () => <String, num?>{})[ligne['fonctionnalite']
            as String] =
        (ligne['limite_par_jour'] as num?) ?? (ligne['limite_totale'] as num?);
  }
  return result;
});

final droitsDistantsProvider = FutureProvider<Map<String, dynamic>>((
  ref,
) async {
  final id = ref.watch(sessionProvider.select((u) => u?.id));
  if (!supabaseConfigure ||
      id == null ||
      ref.read(serviceAuthProvider).jeton == null) {
    return const {};
  }
  final etat = await Supabase.instance.client.rpc('mes_droits');
  return Map<String, dynamic>.from(etat as Map);
});

final historiquePaiementsProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  final id = ref.watch(sessionProvider.select((u) => u?.id));
  if (!supabaseConfigure ||
      id == null ||
      ref.read(serviceAuthProvider).jeton == null) {
    return const [];
  }
  return await Supabase.instance.client
      .from('paiements')
      .select('reference_interne,plan_ou_pack,montant,devise,statut,cree_le')
      .eq('utilisateur_id', id)
      .order('cree_le', ascending: false)
      .limit(50);
});

/// Abonnement courant. `null` = offre gratuite.
class AbonnementController extends Notifier<Abonnement?> {
  @override
  Abonnement? build() {
    final etat = ref.watch(droitsDistantsProvider).valueOrNull;
    final abonnement = etat?['abonnement'];
    return abonnement is Map
        ? Abonnement.fromJson(Map<String, dynamic>.from(abonnement))
        : null;
  }

  void definir(Abonnement? abonnement) => state = abonnement;

  void activer({required String plan, DateTime? fin}) {
    state = Abonnement(
      plan: plan,
      statut: StatutAbonnement.actif,
      fin: fin ?? DateTime.now().add(const Duration(days: 30)),
    );
  }

  void annuler() {
    final courant = state;
    if (courant == null) return;
    state = Abonnement(
      plan: courant.plan,
      statut: StatutAbonnement.annule,
      fin: courant.fin,
    );
  }
}

final abonnementProvider = NotifierProvider<AbonnementController, Abonnement?>(
  AbonnementController.new,
);

/// Essai gratuit déjà consommé ?
class EssaiController extends Notifier<bool> {
  @override
  bool build() =>
      ref.watch(droitsDistantsProvider).valueOrNull?['essai_deja_utilise'] ==
      true;

  void marquerUtilise() => state = true;

  void definirUtilise(bool utilise) => state = utilise;
}

final essaiUtiliseProvider = NotifierProvider<EssaiController, bool>(
  EssaiController.new,
);

/// Échéance calculée à partir de l'abonnement courant.
final echeanceProvider = Provider<Echeance>(
  (ref) => Echeance.evaluer(ref.watch(abonnementProvider)),
);

/// Plan effectif affiché (gratuit quand aucun abonnement vivant).
final planCourantProvider = Provider<String>((ref) {
  final echeance = ref.watch(echeanceProvider);
  if (echeance.situation == SituationEcheance.aucun ||
      echeance.situation == SituationEcheance.expire) {
    return 'gratuit';
  }
  return echeance.plan ?? 'gratuit';
});
