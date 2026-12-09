/// Cache local des analyses photo (aucun appel réseau en double, §4).
///
/// Deux clés sont conservées : l'empreinte de la photo compressée (rejeu
/// exact) et la signature de l'assiette (plat + aliments + portions), pour
/// qu'une même assiette photographiée deux fois ne consomme qu'une analyse.
library;

import 'analyse_photo.dart';

/// Empreinte stable et courte d'une photo, sans dépendance cryptographique.
///
/// FNV-1a 64 bits : suffisant pour une clé de cache locale (une collision
/// n'aurait d'autre effet que de réutiliser une proposition, corrigeable à la
/// main). Écrit en BigInt pour rester identique sur toutes les plateformes.
String empreintePhoto(List<int> octets) {
  var hash = BigInt.parse('14695981039346656037');
  final prime = BigInt.parse('1099511628211');
  final masque = BigInt.parse('FFFFFFFFFFFFFFFF', radix: 16);
  for (final octet in octets) {
    hash = (hash ^ BigInt.from(octet)) * prime & masque;
  }
  return hash.toRadixString(16).padLeft(16, '0');
}

/// Cache en mémoire, vidé au redémarrage de l'application.
class CacheAnalyses {
  CacheAnalyses({this.tailleMax = 50});

  final int tailleMax;
  final Map<String, AnalysePhoto> _parEmpreinte = {};
  final Map<String, AnalysePhoto> _parSignature = {};

  int get taille => _parEmpreinte.length;

  /// Résultat déjà connu pour cette photo ou cette assiette.
  AnalysePhoto? lire({required String empreinte, String? signature}) {
    final trouvee =
        _parEmpreinte[empreinte] ??
        (signature == null ? null : _parSignature[signature]);
    return trouvee?.copyWith(depuisCache: true);
  }

  void memoriser({required String empreinte, required AnalysePhoto analyse}) {
    if (tailleMax <= 0) return;
    if (_parEmpreinte.length >= tailleMax) {
      final plusAncienne = _parEmpreinte.keys.first;
      _parEmpreinte.remove(plusAncienne);
    }
    _parEmpreinte[empreinte] = analyse;
    _parSignature[analyse.signature] = analyse;
  }

  void vider() {
    _parEmpreinte.clear();
    _parSignature.clear();
  }
}
