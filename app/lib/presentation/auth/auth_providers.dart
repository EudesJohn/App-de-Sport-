/// Session de l'utilisateur : connexion, inscription, déconnexion.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/auth/service_auth.dart';
import '../stockage/stockage_providers.dart';

/// Service d'authentification du build courant (Supabase ou local).
final serviceAuthProvider = Provider<ServiceAuth>(
  (ref) => creerServiceAuth(ref.watch(stockageBaseProvider)),
);

/// Personne connectée, `null` tant que personne ne l'est.
final sessionProvider = NotifierProvider<SessionController, Utilisateur?>(
  SessionController.new,
);

final recuperationMotDePasseProvider = StateProvider<bool>((ref) => false);

class SessionController extends Notifier<Utilisateur?> {
  ServiceAuth get _service => ref.read(serviceAuthProvider);

  @override
  Utilisateur? build() {
    final service = ref.watch(serviceAuthProvider);
    final initial = service.utilisateur;
    final abonnement = service.changements.listen(
      (miseAJour) {
        if (miseAJour.evenement == EvenementSession.recuperationMotDePasse) {
          ref.read(recuperationMotDePasseProvider.notifier).state = true;
        } else if (miseAJour.utilisateur == null) {
          ref.read(recuperationMotDePasseProvider.notifier).state = false;
        }
        state = miseAJour.utilisateur;
      },
      onError: (Object erreur, StackTrace trace) {
        // Un renouvellement hors réseau ne doit pas faire planter l'application.
      },
    );
    ref.onDispose(() => abonnement.cancel());
    return initial;
  }

  Future<void> connexion({
    required String email,
    required String motDePasse,
  }) async {
    state = await _service.connexion(
      email: email.trim(),
      motDePasse: motDePasse,
    );
  }

  Future<void> inscription({
    required String email,
    required String motDePasse,
    required String nom,
  }) async {
    state = await _service.inscription(
      email: email.trim(),
      motDePasse: motDePasse,
      nom: nom.trim(),
    );
  }

  Future<void> connexionGoogle() async {
    await _service.connexionGoogle();
    // Le retour OAuth est asynchrone : l'événement Supabase fait foi.
  }

  Future<void> motDePasseOublie(String email) async {
    await _service.motDePasseOublie(email.trim());
  }

  Future<void> definirNouveauMotDePasse(String motDePasse) async {
    await _service.definirNouveauMotDePasse(motDePasse);
    ref.read(recuperationMotDePasseProvider.notifier).state = false;
    await _service.deconnexion();
    state = null;
  }

  Future<void> continuerSansCompte() async {
    state = await _service.continuerSansCompte();
  }

  Future<void> deconnexion() async {
    await _service.deconnexion();
    state = null;
  }
}

/// Vrai si l'application parle à un vrai serveur (auth + analyse réelles).
final modeReelProvider = Provider<bool>(
  (ref) => ref.watch(serviceAuthProvider).estReel,
);
