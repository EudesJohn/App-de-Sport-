/// Accès au paiement, côté application.
///
/// L'application ne parle jamais à GeniusPay : elle appelle nos Edge Functions
/// (`creer-paiement`, `verifier-paiement`) qui seules détiennent les clés.
///
/// Deux implémentations :
///   * [PaiementApiEdge]     — réelle, via HTTPS et le JWT Supabase ;
///   * [PaiementApiSimule]   — démonstration et tests, sans réseau.
///
/// `paiementApiDepuisEnvironnement()` choisit automatiquement : si l'URL
/// Supabase n'est pas fournie à la compilation (`--dart-define`), on reste en
/// mode simulé, ce qui permet de lancer l'application sans configuration.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../auth/service_auth.dart'
    show cleSupabase, supabaseConfigure, urlSupabase;
import 'offres_locales.dart';

/// Paiement créé, prêt à être ouvert dans le navigateur.
class PaiementCree {
  const PaiementCree({
    required this.referenceInterne,
    required this.urlPaiement,
    required this.expireLe,
  });

  final String referenceInterne;
  final String urlPaiement;
  final DateTime expireLe;
}

enum StatutPaiement {
  enAttente,
  reussi,
  echoue,
  expire;

  static StatutPaiement depuis(String brut) => switch (brut) {
    'reussi' => StatutPaiement.reussi,
    'echoue' => StatutPaiement.echoue,
    'expire' => StatutPaiement.expire,
    _ => StatutPaiement.enAttente,
  };
}

class ResultatVerification {
  const ResultatVerification({
    required this.statut,
    this.plan,
    this.fin,
    this.message,
    this.reessayer = false,
  });

  final StatutPaiement statut;
  final String? plan;
  final DateTime? fin;
  final String? message;
  final bool reessayer;
}

abstract class PaiementApi {
  /// Démarre l'essai unique côté serveur, après authentification.
  Future<DateTime> demarrerEssai();

  /// Demande la création d'un paiement et renvoie le lien à ouvrir.
  Future<PaiementCree> creerPaiement({
    required String planId,
    required MoyenPaiementUi moyen,
    String? telephone,
  });

  /// Relit l'état réel du paiement côté serveur.
  Future<ResultatVerification> verifierPaiement(String referenceInterne);
}

/// Implémentation réelle : appelle les Edge Functions Supabase.
class PaiementApiEdge implements PaiementApi {
  PaiementApiEdge({
    required this.baseUrl,
    required this.lireJeton,
    required this.clePublique,
    HttpClient? client,
  }) : _client =
           client ??
           (HttpClient()..connectionTimeout = const Duration(seconds: 20));

  final String baseUrl;
  final String? Function() lireJeton;
  final String clePublique;
  final HttpClient _client;

  @override
  Future<DateTime> demarrerEssai() async {
    final reponse = await _post('demarrer-essai', const {});
    if (reponse.statusCode != 200 || reponse.corps is! Map<String, dynamic>) {
      final corps = reponse.corps;
      throw PaiementException(
        corps is Map<String, dynamic>
            ? (corps['erreur'] as String? ?? 'Essai gratuit indisponible.')
            : 'Essai gratuit indisponible.',
      );
    }
    final fin = (reponse.corps as Map<String, dynamic>)['fin'] as String?;
    if (fin == null) throw PaiementException('Date de fin d’essai invalide.');
    return DateTime.parse(fin);
  }

  @override
  Future<PaiementCree> creerPaiement({
    required String planId,
    required MoyenPaiementUi moyen,
    String? telephone,
  }) async {
    final reponse = await _post('creer-paiement', {
      'planId': planId,
      'moyen': moyen.codeServeur,
      if (telephone != null) 'telephone': telephone,
    });

    if (reponse.statusCode != 201) {
      throw PaiementException(
        _messageErreur(reponse.corps) ?? 'Création du paiement impossible.',
      );
    }

    final data = reponse.corps as Map<String, dynamic>;
    return PaiementCree(
      referenceInterne: data['referenceInterne'] as String,
      urlPaiement: data['urlPaiement'] as String,
      expireLe: DateTime.parse(data['expireLe'] as String),
    );
  }

  @override
  Future<ResultatVerification> verifierPaiement(String referenceInterne) async {
    final reponse = await _post('verifier-paiement', {
      'referenceInterne': referenceInterne,
    });
    final corps = reponse.corps as Map<String, dynamic>? ?? const {};

    return ResultatVerification(
      statut: StatutPaiement.depuis(corps['statut'] as String? ?? 'en_attente'),
      plan: corps['plan'] as String?,
      fin: corps['fin'] == null ? null : DateTime.parse(corps['fin'] as String),
      message: corps['message'] as String? ?? corps['erreur'] as String?,
      reessayer: corps['reessayer'] as bool? ?? false,
    );
  }

  Future<({int statusCode, Object? corps})> _post(
    String fonction,
    Map<String, dynamic> corps,
  ) async {
    final jeton = lireJeton();
    if (jeton == null || jeton.isEmpty) {
      throw PaiementException('Connecte-toi pour continuer le paiement.');
    }
    final uri = Uri.parse('$baseUrl/functions/v1/$fonction');
    final requete = await _client
        .postUrl(uri)
        .timeout(const Duration(seconds: 25));
    requete.headers
      ..set('Content-Type', 'application/json')
      ..set('Authorization', 'Bearer $jeton')
      ..set('apikey', clePublique);
    requete.write(jsonEncode(corps));

    final reponse = await requete.close().timeout(const Duration(seconds: 35));
    final texte = await reponse
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 15));
    Object? json;
    try {
      json = texte.isEmpty ? null : jsonDecode(texte);
    } catch (_) {
      json = null;
    }
    return (statusCode: reponse.statusCode, corps: json);
  }

  String? _messageErreur(Object? corps) =>
      corps is Map<String, dynamic> ? corps['erreur'] as String? : null;
}

/// Implémentation de démonstration : simule un paiement Mobile Money.
///
/// Elle sert aux tests et au premier lancement sans Supabase configuré. Elle
/// n'est jamais utilisée quand `SUPABASE_URL` est fourni à la compilation.
class PaiementApiSimule implements PaiementApi {
  PaiementApiSimule({
    this.echoueApres = 1,
    this.reussiApres = 2,
    this.dureeVerification = const Duration(milliseconds: 10),
  });

  /// Nombre de vérifications avant de répondre « échoué » (scénario d'échec).
  final int echoueApres;

  /// Nombre de vérifications avant de répondre « réussi ».
  final int reussiApres;

  final Duration dureeVerification;

  final Map<String, int> _compteurs = {};
  bool simulerEchec = false;
  bool _essaiUtilise = false;

  @override
  Future<DateTime> demarrerEssai() async {
    if (_essaiUtilise) {
      throw PaiementException('Tu as déjà utilisé ton essai gratuit.');
    }
    _essaiUtilise = true;
    return DateTime.now().add(const Duration(days: 7));
  }

  @override
  Future<PaiementCree> creerPaiement({
    required String planId,
    required MoyenPaiementUi moyen,
    String? telephone,
  }) async {
    if (!moyen.disponible) {
      throw PaiementException('${moyen.libelle} n\'est pas encore disponible.');
    }
    final reference = 'NUTRI-SIM-${_compteurs.length + 1}';
    _compteurs[reference] = 0;

    return PaiementCree(
      referenceInterne: reference,
      urlPaiement: 'https://exemple.test/payer/$reference',
      expireLe: DateTime.now().add(const Duration(minutes: 10)),
    );
  }

  @override
  Future<ResultatVerification> verifierPaiement(String referenceInterne) async {
    await Future<void>.delayed(dureeVerification);
    final compteur = (_compteurs[referenceInterne] ?? 0) + 1;
    _compteurs[referenceInterne] = compteur;

    if (simulerEchec || compteur > reussiApres + 3) {
      return const ResultatVerification(
        statut: StatutPaiement.echoue,
        message: 'Le paiement n\'a pas abouti. Tu peux réessayer.',
      );
    }
    if (compteur >= reussiApres) {
      return ResultatVerification(
        statut: StatutPaiement.reussi,
        fin: DateTime.now().add(const Duration(days: 30)),
      );
    }
    return const ResultatVerification(
      statut: StatutPaiement.enAttente,
      message: 'En attente de confirmation de l\'opérateur.',
      reessayer: true,
    );
  }
}

class PaiementException implements Exception {
  PaiementException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Le JWT vient de la session Supabase courante, jamais d'une valeur de build.
/// Les simulations ne servent qu'en debug/test : un build release incomplet
/// refuse le paiement au lieu de simuler une réussite.
PaiementApi paiementApiDepuisEnvironnement({String? Function()? lireJeton}) {
  if (supabaseConfigure) {
    return PaiementApiEdge(
      baseUrl: urlSupabase,
      lireJeton: lireJeton ?? () => null,
      clePublique: cleSupabase,
    );
  }
  return kReleaseMode ? PaiementApiIndisponible() : PaiementApiSimule();
}

class PaiementApiIndisponible implements PaiementApi {
  @override
  Future<DateTime> demarrerEssai() async => throw PaiementException(
    'L’essai gratuit nécessite un compte et le serveur NutriSnap.',
  );

  @override
  Future<PaiementCree> creerPaiement({
    required String planId,
    required MoyenPaiementUi moyen,
    String? telephone,
  }) => throw PaiementException(
    'Le paiement est désactivé : NutriSnap doit être relié à son serveur sécurisé.',
  );

  @override
  Future<ResultatVerification> verifierPaiement(
    String referenceInterne,
  ) async => const ResultatVerification(
    statut: StatutPaiement.enAttente,
    message: 'Connecte le serveur NutriSnap pour vérifier le paiement.',
  );
}
