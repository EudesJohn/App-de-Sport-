/// État du scan photo : cache, quota, appel de l'IA, correction manuelle.
library;

import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/auth/service_auth.dart';
import '../../data/local/stockage_local.dart';
import '../../data/remote/analyse_api.dart';
import '../../domain/models/food.dart';
import '../../domain/nutrition/nutrition_totals.dart';
import '../../domain/scan/cache_photo.dart';
import '../../domain/scan/quota_local.dart';
import '../../domain/scan/scan_mapper.dart';
import '../auth/auth_providers.dart';
import '../pantry/pantry_providers.dart';
import '../stockage/stockage_providers.dart';

/// Ce que l'écran de scan affiche.
class ScanEtat {
  const ScanEtat({
    this.enCours = false,
    this.resultat,
    this.erreur,
    this.quotaMessage,
  });

  final bool enCours;
  final ScanResultat? resultat;

  /// Message d'erreur récupérable (réseau, serveur).
  final String? erreur;

  /// Message quand le quota est atteint : le mode liste reste disponible.
  final String? quotaMessage;

  bool get aResultat => resultat != null;

  ScanEtat copyWith({
    bool? enCours,
    ScanResultat? resultat,
    String? erreur,
    String? quotaMessage,
  }) => ScanEtat(
    enCours: enCours ?? this.enCours,
    resultat: resultat ?? this.resultat,
    erreur: erreur,
    quotaMessage: quotaMessage,
  );
}

class ScanController extends Notifier<ScanEtat> {
  static const int limiteParJour = 3;

  QuotaLocal _quota = QuotaLocal.aujourdhui(
    DateTime.now(),
    limite: limiteParJour,
  );

  QuotaLocal get quota => _quota;

  @override
  ScanEtat build() {
    _quota = QuotaLocal.aujourdhui(DateTime.now(), limite: limiteParJour);
    final json = ref.watch(stockageProvider).lireObjet(ClesStockage.quota);
    if (json != null) {
      _quota = QuotaLocal.fromJson(json).auJour(DateTime.now());
    }
    return const ScanEtat();
  }

  void _sauverQuota() {
    ref.read(stockageProvider).ecrireJson(ClesStockage.quota, _quota.toJson());
  }

  /// Analyse une photo. Le cache est consulté avant le quota : revoir la même
  /// assiette ne coûte rien.
  Future<void> analyser(Uint8List photo) async {
    final catalogue = await ref.read(catalogueProvider.future);
    final empreinte = empreintePhoto(photo);
    final cache = ref.read(cacheAnalysesProvider);

    final enCache = cache.lire(empreinte: empreinte);
    if (enCache != null) {
      state = ScanEtat(
        resultat: const ScanMapper().mapper(
          analyse: enCache,
          catalogue: catalogue.catalog,
        ),
      );
      return;
    }

    _quota = _quota.auJour(DateTime.now());
    // Le cache local peut expliquer un quota offline, mais il ne doit jamais
    // bloquer un abonné : le serveur arbitre le quota réel et les packs.
    if (!supabaseConfigure && _quota.epuise) {
      state = ScanEtat(
        quotaMessage:
            'Tu as utilisé tes ${_quota.limite} analyses photo du jour. Choisis '
            'ton plat dans la liste locale — les calories sont calculées de la '
            'même façon.',
      );
      return;
    }

    state = const ScanEtat(enCours: true);
    try {
      final analyse = await ref
          .read(apiAnalyseProvider)
          .analyser(photo: photo, empreinte: empreinte);
      cache.memoriser(empreinte: empreinte, analyse: analyse);
      _quota = _quota.consommer(DateTime.now());
      _sauverQuota();
      state = ScanEtat(
        resultat: const ScanMapper().mapper(
          analyse: analyse,
          catalogue: catalogue.catalog,
        ),
      );
    } on QuotaAtteintException catch (erreur) {
      _quota = QuotaLocal(
        jour: _quota.jour,
        analyses: _quota.limite,
        limite: _quota.limite,
      );
      _sauverQuota();
      state = ScanEtat(quotaMessage: erreur.message);
    } on AnalyseIndisponibleException catch (erreur) {
      state = ScanEtat(erreur: erreur.message);
    } catch (_) {
      state = const ScanEtat(
        erreur:
            'L\'analyse a échoué. Tu peux réessayer ou choisir ton plat '
            'dans la liste locale.',
      );
    }
  }

  /// Corrige la quantité d'une ligne (curseur de portions).
  void corrigerGrammes(int index, double grammes) {
    final resultat = state.resultat;
    if (resultat == null || index < 0 || index >= resultat.lignes.length) {
      return;
    }
    final ligne = resultat.lignes[index];
    final aliment = ligne.aliment;
    if (aliment == null) return;
    final lignes = [...resultat.lignes];
    lignes[index] = ligne.copyWith(
      grams: grammes,
      totals: PortionCalculator.totalsForGrams(aliment, grammes),
      mesureQuantite: 0,
      mesureLabel: null,
    );
    state = ScanEtat(resultat: resultat.avecLignes(lignes));
  }

  /// Remplace un aliment non reconnu par un aliment choisi dans la base locale.
  void definirAliment(int index, Food aliment, {double? grammes}) {
    final resultat = state.resultat;
    if (resultat == null || index < 0 || index >= resultat.lignes.length) {
      return;
    }
    final ligne = resultat.lignes[index];
    final poids = grammes ?? (ligne.grams > 0 ? ligne.grams : 150);
    final lignes = [...resultat.lignes];
    lignes[index] = LigneDetectee(
      item: ligne.item,
      aliment: aliment,
      grams: poids,
      totals: PortionCalculator.totalsForGrams(aliment, poids),
      mesureLabel: null,
      mesureQuantite: 0,
    );
    state = ScanEtat(resultat: resultat.avecLignes(lignes));
  }

  void retirerLigne(int index) {
    final resultat = state.resultat;
    if (resultat == null || index < 0 || index >= resultat.lignes.length) {
      return;
    }
    final lignes = [...resultat.lignes]..removeAt(index);
    state = ScanEtat(resultat: resultat.avecLignes(lignes));
  }

  /// Recherche locale pour remplacer un aliment non reconnu.
  List<Food> rechercher(String texte) {
    final catalogue = ref.read(catalogueProvider).valueOrNull;
    if (catalogue == null || texte.trim().isEmpty) return const [];
    return catalogue.catalog.search(texte, limit: 12);
  }

  void reinitialiser() => state = const ScanEtat();
}

final scanProvider = NotifierProvider<ScanController, ScanEtat>(
  ScanController.new,
);

/// Quota du jour, exposé pour les réglages.
final quotaProvider = Provider<QuotaLocal>((ref) {
  ref.watch(scanProvider);
  return ref.read(scanProvider.notifier).quota;
});

/// Cache d'analyses, en mémoire pour toute la session.
final cacheAnalysesProvider = Provider<CacheAnalyses>((ref) {
  ref.watch(stockageProvider);
  return CacheAnalyses();
});

/// Vrai quand le scan interroge un vrai serveur, faux en simulation.
final scanReelProvider = Provider<bool>(
  (ref) => ref.watch(apiAnalyseProvider).estReelle,
);

/// API d'analyse : réelle si Supabase est configuré, simulée sinon.
/// Le jeton de la session connectée est joint à chaque appel pour que le
/// serveur compte le quota sur le bon compte.
final apiAnalyseProvider = Provider<AnalyseApi>((ref) {
  if (!supabaseConfigure) return const AnalyseApiSimule();
  final auth = ref.watch(serviceAuthProvider);
  final base = urlSupabase.replaceAll(RegExp(r'/+$'), '');
  return AnalyseApiSupabase(
    urlFonction: '$base/functions/v1/${AnalyseApiSupabase.nomFonction}',
    anonKey: cleSupabase,
    jeton: () => auth.jeton,
  );
});
