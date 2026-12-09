import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrisnap/data/auth/service_auth.dart';
import 'package:nutrisnap/data/local/stockage_local.dart';
import 'package:nutrisnap/presentation/auth/auth_providers.dart';

class _AuthTest implements ServiceAuth {
  final events = StreamController<MiseAJourSession>.broadcast();
  Utilisateur? courant;

  @override
  Utilisateur? get utilisateur => courant;
  @override
  bool get estReel => true;
  @override
  String? get jeton => courant == null ? null : 'test-token';
  @override
  Stream<MiseAJourSession> get changements => events.stream;
  @override
  Future<void> connexionGoogle() async {}
  @override
  Future<Utilisateur> connexion({
    required String email,
    required String motDePasse,
  }) async => courant = Utilisateur(id: 'test-user', email: email);
  @override
  Future<Utilisateur> inscription({
    required String email,
    required String motDePasse,
    required String nom,
  }) async => courant = Utilisateur(id: 'test-user', email: email, nom: nom);
  @override
  Future<Utilisateur> continuerSansCompte() async =>
      const Utilisateur(id: 'local', email: '', nom: 'Invité');
  @override
  Future<void> deconnexion() async {
    courant = null;
    events.add(const MiseAJourSession(null, EvenementSession.changement));
  }

  @override
  Future<void> motDePasseOublie(String email) async {}
  @override
  Future<void> definirNouveauMotDePasse(String motDePasse) async {}
}

void main() {
  test(
    'OAuth attend le retour authentifié et la session suit le serveur',
    () async {
      final auth = _AuthTest();
      final container = ProviderContainer(
        overrides: [serviceAuthProvider.overrideWithValue(auth)],
      );
      addTearDown(container.dispose);
      addTearDown(auth.events.close);
      expect(container.read(sessionProvider), isNull);
      await container.read(sessionProvider.notifier).connexionGoogle();
      expect(container.read(sessionProvider), isNull);
      auth.courant = const Utilisateur(
        id: 'compte-a',
        email: 'a@nutrisnap.test',
      );
      auth.events.add(
        MiseAJourSession(auth.courant, EvenementSession.changement),
      );
      await Future<void>.delayed(Duration.zero);
      expect(container.read(sessionProvider)?.id, 'compte-a');
      await container.read(sessionProvider.notifier).deconnexion();
      expect(container.read(sessionProvider), isNull);
    },
  );

  test(
    'le renouvellement du token ne ferme pas le parcours de récupération',
    () async {
      final auth = _AuthTest();
      final container = ProviderContainer(
        overrides: [serviceAuthProvider.overrideWithValue(auth)],
      );
      addTearDown(container.dispose);
      addTearDown(auth.events.close);
      container.read(sessionProvider);
      auth.courant = const Utilisateur(
        id: 'compte-a',
        email: 'a@nutrisnap.test',
      );
      auth.events.add(
        MiseAJourSession(auth.courant, EvenementSession.recuperationMotDePasse),
      );
      await Future<void>.delayed(Duration.zero);
      expect(container.read(recuperationMotDePasseProvider), isTrue);
      auth.events.add(
        MiseAJourSession(auth.courant, EvenementSession.changement),
      );
      await Future<void>.delayed(Duration.zero);
      expect(container.read(recuperationMotDePasseProvider), isTrue);
      await container
          .read(sessionProvider.notifier)
          .definirNouveauMotDePasse('UnNouveauMotDePasse123!');
      expect(container.read(sessionProvider), isNull);
      expect(container.read(recuperationMotDePasseProvider), isFalse);
    },
  );

  test(
    'le mode découverte ne simule jamais une authentification par mot de passe',
    () async {
      final service = AuthDecouverte(StockageMemoire());
      await expectLater(
        service.connexion(
          email: 'a@nutrisnap.test',
          motDePasse: 'nimportequoi',
        ),
        throwsA(isA<EchecAuth>()),
      );
      await expectLater(
        service.inscription(
          email: 'a@nutrisnap.test',
          motDePasse: 'nimportequoi',
          nom: 'Awa',
        ),
        throwsA(isA<EchecAuth>()),
      );
      final visiteur = await service.continuerSansCompte();
      expect(visiteur.id, 'decouverte');
      expect(service.jeton, isNull);
    },
  );
}
