/// Appel de la fonction Edge `analyze-meal` (étape 5).
///
/// Aucune clé n'est embarquée dans l'application : la fonction Supabase détient
/// la clé Gemini. Sans configuration Supabase, `AnalyseApiSimule` prend le
/// relais pour que l'application reste démontrable (même principe que
/// `PaiementApiSimule`).
///
/// Les calories ne transitent **jamais** par le réseau : l'API ne renvoie que
/// des aliments, des quantités et des unités, comme le veut le domaine.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../domain/scan/analyse_photo.dart';

/// L'analyse n'a pas pu être faite (réseau, serveur, contenu illisible).
class AnalyseIndisponibleException implements Exception {
  const AnalyseIndisponibleException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Le quota d'analyses du jour est épuisé (HTTP 429).
class QuotaAtteintException implements Exception {
  const QuotaAtteintException([
    this.message =
        'Quota d\'analyses photo atteint pour aujourd\'hui. Réessaie demain, ou choisis le plat dans la liste.',
  ]);

  final String message;

  @override
  String toString() => message;
}

/// Contrat d'analyse d'une photo.
abstract class AnalyseApi {
  /// Envoie la photo compressée et récupère les aliments détectés.
  Future<AnalysePhoto> analyser({
    required Uint8List photo,
    required String empreinte,
  });

  /// Vrai si l'analyse est réelle (serveur configuré), faux en simulation.
  bool get estReelle;
}

/// Appel réel : POST multipart vers l'Edge Function Supabase.
class AnalyseApiSupabase implements AnalyseApi {
  AnalyseApiSupabase({
    required this.urlFonction,
    required this.anonKey,
    this.jeton,
    http.Client? client,
    this.delai = const Duration(seconds: 30),
  }) : _client = client ?? http.Client();

  static const String nomFonction = 'analyze-meal';

  final String urlFonction;
  final String anonKey;

  /// Jeton de la session connectée, lu à chaque appel (il se renouvelle).
  final String? Function()? jeton;
  final http.Client _client;
  final Duration delai;

  @override
  bool get estReelle => true;

  @override
  Future<AnalysePhoto> analyser({
    required Uint8List photo,
    required String empreinte,
  }) async {
    final acces = jeton?.call();
    final requete = http.MultipartRequest('POST', Uri.parse(urlFonction))
      ..headers.addAll({
        'Authorization': 'Bearer ${acces ?? anonKey}',
        'apikey': anonKey,
        'x-photo-hash': empreinte,
      })
      ..fields['empreinte'] = empreinte
      ..files.add(
        http.MultipartFile.fromBytes('photo', photo, filename: 'repas.jpg'),
      );

    http.StreamedResponse flux;
    try {
      flux = await _client.send(requete).timeout(delai);
    } on TimeoutException {
      throw const AnalyseIndisponibleException(
        'L\'analyse a pris trop de temps. Vérifie ta connexion, ou choisis le '
        'plat dans la liste.',
      );
    } catch (_) {
      throw const AnalyseIndisponibleException(
        'Pas de connexion : tu peux choisir ton plat dans la liste locale, '
        'sans consommer d\'analyse.',
      );
    }

    final reponse = await http.Response.fromStream(flux);

    if (reponse.statusCode == 429) {
      throw const QuotaAtteintException();
    }
    if (reponse.statusCode == 401 || reponse.statusCode == 403) {
      throw const AnalyseIndisponibleException(
        'Analyse refusée par le serveur. Vérifie ta connexion, ou choisis le '
        'plat dans la liste.',
      );
    }
    if (reponse.statusCode >= 500) {
      throw const AnalyseIndisponibleException(
        'L\'analyseur est momentanément indisponible. Tu peux choisir ton plat '
        'dans la liste locale.',
      );
    }
    if (reponse.statusCode != 200) {
      throw AnalyseIndisponibleException(
        'Réponse inattendue du serveur (${reponse.statusCode}).',
      );
    }

    final Object? decode;
    try {
      decode = jsonDecode(utf8.decode(reponse.bodyBytes));
    } on FormatException {
      throw const AnalyseIndisponibleException(
        'Réponse illisible du serveur. Choisis ton plat dans la liste.',
      );
    }
    if (decode is! Map<String, dynamic>) {
      throw const AnalyseIndisponibleException(
        'Réponse illisible du serveur. Choisis ton plat dans la liste.',
      );
    }

    final analyse = decode['analyse'];
    if (analyse is! Map<String, dynamic>) {
      throw const AnalyseIndisponibleException(
        'Aucun aliment reconnu. Choisis ton plat dans la liste locale.',
      );
    }
    final items = analyse['items'];
    if (items is! List || items.isEmpty) {
      throw const AnalyseIndisponibleException(
        'Aucun aliment reconnu. Choisis ton plat dans la liste locale.',
      );
    }
    return AnalysePhoto.fromJson(analyse);
  }
}

/// Analyse simulée : propose une assiette béninoise typique, sans calories.
///
/// Le choix dépend de l'empreinte de la photo pour rester stable d'un appel à
/// l'autre, comme le ferait un vrai serveur en cache.
class AnalyseApiSimule implements AnalyseApi {
  const AnalyseApiSimule({this.delai = const Duration(milliseconds: 700)});

  final Duration delai;

  @override
  bool get estReelle => false;

  static const List<AnalysePhoto> assiettes = [
    AnalysePhoto(
      plat: 'Atassi et sauce tomate',
      confiance: 0.74,
      items: [
        AnalyseItem(
          nom: 'Atassi (riz et haricot)',
          quantite: 2,
          unite: 'louche',
          confiance: 0.8,
        ),
        AnalyseItem(
          nom: 'Sauce tomate',
          quantite: 1,
          unite: 'louche',
          confiance: 0.62,
          sauce: true,
        ),
        AnalyseItem(
          nom: 'Poisson frit',
          quantite: 1,
          unite: 'piece',
          confiance: 0.55,
        ),
      ],
      questions: ['La sauce contient-elle de l\'huile de palme ?'],
    ),
    AnalysePhoto(
      plat: 'Igname pilée, sauce arachide',
      confiance: 0.58,
      items: [
        AnalyseItem(
          nom: 'Igname pilée',
          quantite: 2,
          unite: 'louche',
          confiance: 0.7,
        ),
        AnalyseItem(
          nom: 'Sauce arachide',
          quantite: 1,
          unite: 'louche',
          confiance: 0.6,
          sauce: true,
        ),
        AnalyseItem(nom: 'Poulet', quantite: 1, unite: 'piece', confiance: 0.5),
      ],
      questions: ['Combien de morceaux de viande dans l\'assiette ?'],
    ),
    AnalysePhoto(
      plat: 'Riz au gras et légumes',
      confiance: 0.8,
      items: [
        AnalyseItem(
          nom: 'Riz au gras',
          quantite: 1,
          unite: 'assiette',
          confiance: 0.85,
        ),
        AnalyseItem(
          nom: 'Tomate',
          quantite: 3,
          unite: 'tranche',
          confiance: 0.6,
        ),
        AnalyseItem(
          nom: 'Oignon',
          quantite: 1,
          unite: 'cuillere_soupe',
          confiance: 0.5,
        ),
      ],
      questions: [],
    ),
    AnalysePhoto(
      plat: 'Pâte rouge et haricot',
      confiance: 0.47,
      items: [
        AnalyseItem(
          nom: 'Pâte rouge',
          quantite: 2,
          unite: 'louche',
          confiance: 0.65,
        ),
        AnalyseItem(
          nom: 'Haricot rouge',
          quantite: 1,
          unite: 'louche',
          confiance: 0.55,
        ),
        AnalyseItem(
          nom: 'Huile de palme',
          quantite: 1,
          unite: 'cuillere_soupe',
          confiance: 0.4,
          sauce: true,
        ),
        AnalyseItem(
          nom: 'Gari',
          quantite: 2,
          unite: 'cuillere_soupe',
          confiance: 0.35,
        ),
      ],
      questions: ['As-tu ajouté du sucre ou du lait ?'],
    ),
  ];

  @override
  Future<AnalysePhoto> analyser({
    required Uint8List photo,
    required String empreinte,
  }) async {
    await Future<void>.delayed(delai);
    final index = empreinte.isNotEmpty
        ? empreinte.codeUnits.fold<int>(0, (sum, code) => sum + code) %
              assiettes.length
        : 0;
    return assiettes[index];
  }
}
