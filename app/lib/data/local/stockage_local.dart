/// Stockage local de l'application (étape 5-6).
///
/// Une seule interface, deux implémentations : `shared_preferences` sur
/// l'appareil, et une carte en mémoire pour les tests et les widgets tests.
/// Tout est stocké en JSON, ce qui garde les modèles du domaine inchangés.
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Clés de stockage. Centralisées pour éviter les fautes de frappe.
class ClesStockage {
  const ClesStockage._();

  static const String profil = 'nutrisnap.profil.v1';
  static const String repas = 'nutrisnap.repas.v1';
  static const String suivi = 'nutrisnap.suivi.v1';
  static const String pesees = 'nutrisnap.pesees.v1';
  static const String eau = 'nutrisnap.eau.v1';
  static const String marches = 'nutrisnap.marches.v1';
  static const String outbox = 'nutrisnap.outbox.v1';
  static const String rappels = 'nutrisnap.rappels.v1';
  static const String quota = 'nutrisnap.quota.v1';
  static const String gardeManger = 'nutrisnap.garde_manger.v1';
  static const String courses = 'nutrisnap.courses.v1';
  static const String favoris = 'nutrisnap.favoris.v1';
}

/// Contrat minimal de persistance.
abstract class StockageLocal {
  String? lire(String cle);
  Future<void> ecrire(String cle, String valeur);
  Future<void> supprimer(String cle);

  /// Décode un objet JSON ; `null` si absent ou illisible.
  Map<String, dynamic>? lireObjet(String cle) {
    final brut = lire(cle);
    if (brut == null) return null;
    try {
      final decode = jsonDecode(brut);
      return decode is Map<String, dynamic> ? decode : null;
    } on FormatException {
      return null;
    }
  }

  /// Décode une liste JSON ; liste vide si absente ou illisible.
  List<dynamic> lireListe(String cle) {
    final brut = lire(cle);
    if (brut == null) return const [];
    try {
      final decode = jsonDecode(brut);
      return decode is List ? decode : const [];
    } on FormatException {
      return const [];
    }
  }

  Future<void> ecrireJson(String cle, Object? valeur) =>
      ecrire(cle, jsonEncode(valeur));
}

/// Implémentation réelle, sur `shared_preferences`.
class StockagePreferences extends StockageLocal {
  StockagePreferences(this._preferences);

  final SharedPreferences _preferences;

  /// Ouvre le stockage du système. À appeler une fois au démarrage.
  static Future<StockagePreferences> ouvrir() async =>
      StockagePreferences(await SharedPreferences.getInstance());

  @override
  String? lire(String cle) => _preferences.getString(cle);

  @override
  Future<void> ecrire(String cle, String valeur) =>
      _preferences.setString(cle, valeur);

  @override
  Future<void> supprimer(String cle) => _preferences.remove(cle);
}

/// Implémentation en mémoire : tests unitaires et widgets tests.
class StockageMemoire extends StockageLocal {
  StockageMemoire([Map<String, String>? donnees])
    : _donnees = Map<String, String>.from(donnees ?? const {});

  final Map<String, String> _donnees;

  Map<String, String> get contenu => Map.unmodifiable(_donnees);

  @override
  String? lire(String cle) => _donnees[cle];

  @override
  Future<void> ecrire(String cle, String valeur) async {
    _donnees[cle] = valeur;
  }

  @override
  Future<void> supprimer(String cle) async {
    _donnees.remove(cle);
  }
}

/// Vue isolée des préférences d'un compte.
///
/// Les données du journal, du profil, de la file hors ligne et du suivi restent
/// sur l'appareil, mais deux comptes ne partagent jamais les mêmes clés. Le nom
/// d'utilisateur n'est pas utilisé directement comme chemin ou contenu.
class StockageCadreUtilisateur extends StockageLocal {
  StockageCadreUtilisateur(this._base, String utilisateurId)
    : _prefixe = 'nutrisnap.compte.${Uri.encodeComponent(utilisateurId)}.',
      _visiteur = utilisateurId == 'visiteur';

  final StockageLocal _base;
  final String _prefixe;
  final bool _visiteur;

  String _cle(String cle) => '$_prefixe$cle';

  @override
  String? lire(String cle) =>
      _base.lire(_cle(cle)) ?? (_visiteur ? _base.lire(cle) : null);

  @override
  Future<void> ecrire(String cle, String valeur) =>
      _base.ecrire(_cle(cle), valeur);

  @override
  Future<void> supprimer(String cle) async {
    await _base.supprimer(_cle(cle));
    if (_visiteur) await _base.supprimer(cle);
  }
}
