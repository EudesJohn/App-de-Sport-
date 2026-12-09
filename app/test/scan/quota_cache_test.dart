/// Quota local et cache d'assiette du scan photo (étape 5).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrisnap/domain/scan/analyse_photo.dart';
import 'package:nutrisnap/domain/scan/cache_photo.dart';
import 'package:nutrisnap/domain/scan/quota_local.dart';

void main() {
  group('QuotaLocal', () {
    test('trois analyses par jour, puis épuisement', () {
      final jour = DateTime(2026, 11, 15);
      var quota = QuotaLocal.aujourdhui(jour);

      expect(quota.limite, 3);
      expect(quota.restantes, 3);

      quota = quota.consommer(jour);
      quota = quota.consommer(jour);
      quota = quota.consommer(jour);

      expect(quota.analyses, 3);
      expect(quota.restantes, 0);
      expect(quota.epuise, isTrue);
    });

    test('le compteur repart de zéro le lendemain', () {
      final veille = DateTime(2026, 11, 15, 23, 50);
      final lendemain = DateTime(2026, 11, 16, 0, 5);
      final quota = QuotaLocal.aujourdhui(veille)
          .consommer(veille)
          .consommer(veille)
          .consommer(veille)
          .consommer(lendemain);

      expect(quota.analyses, 1);
      expect(quota.restantes, 2);
    });

    test('une limite serveur plus basse est respectée', () {
      final jour = DateTime(2026, 11, 15);
      final quota = QuotaLocal.aujourdhui(jour, limite: 1).consommer(jour);

      expect(quota.epuise, isTrue);
      expect(quota.avecLimite(5).restantes, 4);
    });

    test('sérialisation stable', () {
      final jour = DateTime(2026, 11, 15);
      final quota = QuotaLocal.aujourdhui(jour).consommer(jour);
      final relu = QuotaLocal.fromJson(quota.toJson());

      expect(relu.jour, quota.jour);
      expect(relu.analyses, 1);
      expect(relu.limite, 3);
    });
  });

  group('CacheAnalyses', () {
    const analyse = AnalysePhoto(
      plat: 'Atassi',
      items: [AnalyseItem(nom: 'Atassi', quantite: 2, unite: 'louche')],
    );

    test('retrouve une assiette identique par sa signature', () {
      final cache = CacheAnalyses()
        ..memoriser(empreinte: 'aaa', analyse: analyse);

      final retrouvee = cache.lire(
        empreinte: 'bbb',
        signature: analyse.signature,
      );

      expect(retrouvee, isNotNull);
      expect(retrouvee!.plat, 'Atassi');
      expect(retrouvee.depuisCache, isTrue);
    });

    test('ignore une photo et une assiette inconnues', () {
      final cache = CacheAnalyses()
        ..memoriser(empreinte: 'aaa', analyse: analyse);

      expect(cache.lire(empreinte: 'zzz'), isNull);
      expect(cache.lire(empreinte: 'zzz', signature: 'autre'), isNull);
    });

    test('l\'empreinte de photo est stable et dépend du contenu', () {
      final a = empreintePhoto([1, 2, 3]);
      final b = empreintePhoto([1, 2, 3]);
      final c = empreintePhoto([3, 2, 1]);

      expect(a, b);
      expect(a, isNot(c));
      expect(a, hasLength(16));
    });

    test('tailleMax évince la plus ancienne entrée', () {
      final cache = CacheAnalyses(tailleMax: 1)
        ..memoriser(empreinte: 'une', analyse: analyse)
        ..memoriser(
          empreinte: 'deux',
          analyse: const AnalysePhoto(
            plat: 'Igame',
            items: [AnalyseItem(nom: 'Igame', quantite: 1, unite: 'assiette')],
          ),
        );

      expect(cache.taille, 1);
      expect(cache.lire(empreinte: 'une'), isNull);
      expect(cache.lire(empreinte: 'deux'), isNotNull);
    });
  });
}
