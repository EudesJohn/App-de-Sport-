/// Authentification de NutriSnap.
///
/// Deux implémentations derrière le même contrat :
///  * `AuthSupabase` : vraie connexion (e-mail + mot de passe) quand le projet
///    Supabase est configuré au build ;
///  * `AuthDecouverte` : session locale, pour que l'application reste utilisable
///    et démontrable sans serveur.
///
/// Les écrans ne connaissent que ce contrat : brancher un autre fournisseur
/// (Google, téléphone) ne demandera pas de toucher à l'interface.
library;

import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../local/stockage_local.dart';

/// Personne connectée à l'application.
class Utilisateur {
  const Utilisateur({required this.id, required this.email, this.nom});

  final String id;
  final String email;
  final String? nom;

  /// Prénom affiché dans l'interface (« Awa »), sinon la partie avant l'arobase.
  String get prenom {
    final brut = (nom ?? '').trim();
    if (brut.isNotEmpty) return brut.split(' ').first;
    final prefixe = email.split('@').first.trim();
    return prefixe.isEmpty ? 'Invité' : prefixe;
  }

  Utilisateur copyWith({String? nom}) =>
      Utilisateur(id: id, email: email, nom: nom ?? this.nom);
}

enum EvenementSession { changement, recuperationMotDePasse }

class MiseAJourSession {
  const MiseAJourSession(this.utilisateur, this.evenement);

  final Utilisateur? utilisateur;
  final EvenementSession evenement;
}

/// Erreur d'authentification, déjà formulée pour l'utilisateur.
class EchecAuth implements Exception {
  const EchecAuth(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Contrat d'authentification.
abstract class ServiceAuth {
  /// Session en cours, `null` si personne n'est connecté.
  Utilisateur? get utilisateur;

  /// Vrai si un vrai serveur d'authentification est branché.
  bool get estReel;

  /// Jeton d'accès à joindre aux appels serveur (analyse photo, synchro).
  String? get jeton;

  /// Notifications de session : nécessaires pour OAuth et le retour après
  /// expiration/renouvellement d'un JWT. L'interface évite que l'UI devine
  /// l'état d'une session à partir du résultat d'un bouton.
  Stream<MiseAJourSession> get changements;

  Future<Utilisateur> connexion({
    required String email,
    required String motDePasse,
  });

  Future<Utilisateur> inscription({
    required String email,
    required String motDePasse,
    required String nom,
  });

  /// Connexion avec un compte Google (navigateur puis retour dans l'app).
  Future<void> connexionGoogle();

  /// Envoie un lien de récupération sans révéler si l'adresse existe.
  Future<void> motDePasseOublie(String email);

  Future<void> definirNouveauMotDePasse(String motDePasse);

  Future<void> deconnexion();

  /// Connexion locale sans compte (mode découverte).
  Future<Utilisateur> continuerSansCompte();
}

/// Traduit les erreurs Supabase en phrases utiles, en français.
String _messageAuth(Object erreur) {
  if (erreur is EchecAuth) return erreur.message;
  if (erreur is AuthException) {
    final code = erreur.code ?? '';
    final brut = erreur.message.toLowerCase();
    if (code == 'invalid_credentials' || brut.contains('invalid login')) {
      return 'E-mail ou mot de passe incorrect.';
    }
    if (code == 'email_not_confirmed' || brut.contains('not confirmed')) {
      return 'Confirme ton adresse : un e-mail t\'a été envoyé.';
    }
    if (code == 'user_already_exists' ||
        code == 'email_exists' ||
        brut.contains('already registered')) {
      return 'Un compte existe déjà avec cet e-mail. Connecte-toi.';
    }
    if (code == 'weak_password' || brut.contains('password')) {
      return 'Mot de passe trop simple : 12 caractères minimum, avec majuscule, minuscule et chiffre.';
    }
    if (brut.contains('email')) return 'Adresse e-mail invalide.';
    return 'Connexion impossible pour le moment. Réessaie dans un instant.';
  }
  return 'Pas de connexion au serveur. Vérifie ton réseau et réessaie.';
}

/// Vraie authentification Supabase.
class AuthSupabase implements ServiceAuth {
  AuthSupabase(this._client);

  final SupabaseClient _client;

  @override
  bool get estReel => true;

  @override
  String? get jeton => _client.auth.currentSession?.accessToken;

  @override
  Stream<MiseAJourSession> get changements =>
      _client.auth.onAuthStateChange.map(
        (data) => MiseAJourSession(
          _utilisateurDepuis(data.session?.user),
          data.event == AuthChangeEvent.passwordRecovery
              ? EvenementSession.recuperationMotDePasse
              : EvenementSession.changement,
        ),
      );

  Utilisateur? _utilisateurDepuis(User? user) {
    if (user == null) return null;
    return Utilisateur(
      id: user.id,
      email: user.email ?? '',
      nom:
          user.userMetadata?['nom'] as String? ??
          user.userMetadata?['full_name'] as String? ??
          user.userMetadata?['name'] as String?,
    );
  }

  @override
  Utilisateur? get utilisateur {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    final nom = user.userMetadata?['nom'] as String?;
    return Utilisateur(id: user.id, email: user.email ?? '', nom: nom);
  }

  @override
  Future<Utilisateur> connexion({
    required String email,
    required String motDePasse,
  }) async {
    try {
      final reponse = await _client.auth.signInWithPassword(
        email: email,
        password: motDePasse,
      );
      final user = reponse.user;
      if (user == null) throw const EchecAuth('Connexion impossible.');
      return _utilisateurDepuis(user)!;
    } catch (erreur) {
      throw EchecAuth(_messageAuth(erreur));
    }
  }

  @override
  Future<Utilisateur> inscription({
    required String email,
    required String motDePasse,
    required String nom,
  }) async {
    try {
      final reponse = await _client.auth.signUp(
        email: email,
        password: motDePasse,
        data: {'nom': nom},
        // La confirmation par e-mail revient dans l'application.
        emailRedirectTo: redirectGoogle,
      );
      final user = reponse.user;
      if (user == null) {
        throw const EchecAuth(
          'Compte créé : confirme ton adresse e-mail pour te connecter.',
        );
      }
      // Confirmation d'e-mail activée : pas encore de session, on le dit.
      if (reponse.session == null) {
        throw const EchecAuth(
          'Compte créé ! Ouvre l\'e-mail de confirmation, puis connecte-toi.',
        );
      }
      return Utilisateur(id: user.id, email: user.email ?? email, nom: nom);
    } catch (erreur) {
      throw EchecAuth(_messageAuth(erreur));
    }
  }

  @override
  Future<void> connexionGoogle() async {
    try {
      final lance = await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: redirectGoogle,
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
      if (!lance) {
        throw const EchecAuth(
          'Connexion Google interrompue. Réessaie dans un instant.',
        );
      }
    } on EchecAuth {
      rethrow;
    } catch (erreur) {
      throw EchecAuth(_messageAuth(erreur));
    }
  }

  @override
  Future<void> motDePasseOublie(String email) async {
    try {
      await _client.auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: redirectGoogle,
      );
    } catch (erreur) {
      // Réponse volontairement générique : ne pas permettre l'énumération des
      // comptes par l'écran de récupération.
      throw EchecAuth(_messageAuth(erreur));
    }
  }

  @override
  Future<void> definirNouveauMotDePasse(String motDePasse) async {
    try {
      await _client.auth.updateUser(UserAttributes(password: motDePasse));
    } catch (erreur) {
      throw EchecAuth(_messageAuth(erreur));
    }
  }

  @override
  Future<void> deconnexion() => _client.auth.signOut();

  @override
  Future<Utilisateur> continuerSansCompte() => Future.value(
    const Utilisateur(
      id: 'local',
      email: 'decouverte@nutrisnap.app',
      nom: 'Ami',
    ),
  );
}

/// Session locale : l'application reste utilisable sans serveur configuré.
class AuthDecouverte implements ServiceAuth {
  AuthDecouverte(this._stockage);

  static const String _cle = 'nutrisnap.session.v1';

  final StockageLocal _stockage;

  Utilisateur? _utilisateur;

  Utilisateur? get _relu {
    if (_utilisateur != null) return _utilisateur;
    final brut = _stockage.lire(_cle);
    if (brut == null) return null;
    try {
      final json = jsonDecode(brut);
      if (json is! Map<String, dynamic>) return null;
      final email = json['email'] as String?;
      if (email == null) return null;
      return Utilisateur(
        id: json['id'] as String? ?? 'local',
        email: email,
        nom: json['nom'] as String?,
      );
    } on FormatException {
      return null;
    }
  }

  Future<Utilisateur> _enregistrer(Utilisateur utilisateur) async {
    _utilisateur = utilisateur;
    await _stockage.ecrireJson(_cle, {
      'id': utilisateur.id,
      'email': utilisateur.email,
      'nom': utilisateur.nom,
    });
    return utilisateur;
  }

  @override
  bool get estReel => false;

  @override
  String? get jeton => null;

  @override
  Stream<MiseAJourSession> get changements =>
      const Stream<MiseAJourSession>.empty();

  @override
  Utilisateur? get utilisateur => _relu;

  @override
  Future<Utilisateur> connexion({
    required String email,
    required String motDePasse,
  }) async {
    throw const EchecAuth(
      'La connexion sécurisée nécessite le serveur NutriSnap. Utilise « Découvrir sans compte » en attendant.',
    );
  }

  @override
  Future<Utilisateur> inscription({
    required String email,
    required String motDePasse,
    required String nom,
  }) async {
    throw const EchecAuth(
      'La création d’un compte sécurisé nécessite le serveur NutriSnap. Tu peux découvrir l’app sans compte.',
    );
  }

  @override
  Future<void> connexionGoogle() async {
    throw const EchecAuth(
      'La connexion Google a besoin du serveur NutriSnap. '
      'Utilise « Découvrir sans compte » en attendant.',
    );
  }

  @override
  Future<void> motDePasseOublie(String email) async {
    throw const EchecAuth(
      'La récupération du compte a besoin du serveur NutriSnap.',
    );
  }

  @override
  Future<void> definirNouveauMotDePasse(String motDePasse) async {
    throw const EchecAuth(
      'La récupération du compte a besoin du serveur NutriSnap.',
    );
  }

  @override
  Future<void> deconnexion() async {
    _utilisateur = null;
    await _stockage.supprimer(_cle);
  }

  @override
  Future<Utilisateur> continuerSansCompte() => _enregistrer(
    const Utilisateur(
      id: 'decouverte',
      email: 'decouverte@nutrisnap.app',
      nom: 'Ami',
    ),
  );
}

/// Configuration publique du serveur, fournie au build :
/// `--dart-define=APP_SUPABASE_URL=... --dart-define=APP_SUPABASE_ANON_KEY=...`
const String urlSupabase = String.fromEnvironment('APP_SUPABASE_URL');
const String _cleAnon = String.fromEnvironment('APP_SUPABASE_ANON_KEY');
const String _clePublique = String.fromEnvironment(
  'APP_SUPABASE_PUBLISHABLE_KEY',
);

/// Clé publique du projet (ancien ou nouveau nom de variable).
String get cleSupabase => _cleAnon.isNotEmpty ? _cleAnon : _clePublique;

/// Vrai si un serveur Supabase est configuré pour ce build.
bool get supabaseConfigure => urlSupabase.isNotEmpty && cleSupabase.isNotEmpty;

/// Adresse de retour après la connexion Google (déclarée dans le manifeste
/// Android et dans les URL de redirection autorisées du projet Supabase).
const String redirectGoogle = 'com.nutrisnap.nutrisnap://login-callback';

/// Afficher le bouton uniquement pour les builds dont le fournisseur Google
/// est effectivement activé dans Supabase.
const bool googleAuthActive = bool.fromEnvironment('APP_GOOGLE_AUTH_ENABLED');

/// Construit le service d'authentification adapté au build.
ServiceAuth creerServiceAuth(StockageLocal stockage) {
  if (!supabaseConfigure) return AuthDecouverte(stockage);
  return AuthSupabase(Supabase.instance.client);
}
