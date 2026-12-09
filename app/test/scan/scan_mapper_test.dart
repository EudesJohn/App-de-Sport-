/// Conversion d'une analyse photo en calories locales (étape 5).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrisnap/domain/catalog/food_catalog.dart';
import 'package:nutrisnap/domain/models/food.dart';
import 'package:nutrisnap/domain/scan/analyse_photo.dart';
import 'package:nutrisnap/domain/scan/scan_mapper.dart';

FoodCatalog _catalogue() => FoodCatalog(
  foods: [
    Food(
      id: 'riz_gras',
      name: 'Riz au gras',
      category: FoodCategory.platsComposes,
      kcalPer100g: 180,
      proteinPer100g: 5,
      carbsPer100g: 28,
      fatPer100g: 5,
      measures: [FoodMeasure(label: 'assiette', grams: 300)],
    ),
    const Food(
      id: 'huile_palme',
      name: 'Huile de palme',
      category: FoodCategory.huiles,
      kcalPer100g: 900,
      proteinPer100g: 0,
      carbsPer100g: 0,
      fatPer100g: 100,
    ),
  ],
);

void main() {
  const mapper = ScanMapper();
  final catalogue = _catalogue();

  test('les calories viennent uniquement du catalogue local', () {
    final resultat = mapper.mapper(
      analyse: const AnalysePhoto(
        plat: 'Riz au gras',
        confiance: 0.8,
        items: [
          AnalyseItem(nom: 'Riz au gras', quantite: 1, unite: 'assiette'),
        ],
      ),
      catalogue: catalogue,
    );

    expect(resultat.lignes, hasLength(1));
    expect(resultat.lignes.first.reconnue, isTrue);
    expect(resultat.lignes.first.grams, 300);
    // 180 kcal / 100 g × 300 g / 100 = 540 kcal.
    expect(resultat.totals.kcal, closeTo(540, 0.01));
  });

  test('un aliment inconnu reste à zéro et est proposé à la correction', () {
    final resultat = mapper.mapper(
      analyse: const AnalysePhoto(
        confiance: 0.5,
        items: [
          AnalyseItem(nom: 'Riz au gras', quantite: 1, unite: 'assiette'),
          AnalyseItem(nom: 'Wagasi fumé', quantite: 2, unite: 'piece'),
        ],
      ),
      catalogue: catalogue,
    );

    expect(resultat.hasLignes, isTrue);
    expect(resultat.nonReconnus, hasLength(1));
    expect(resultat.nonReconnus.first.nom, 'Wagasi fumé');
    expect(resultat.totals.kcal, closeTo(540, 0.01));
  });

  test('la fourchette s\'élargit quand la confiance est faible', () {
    const analyse = AnalysePhoto(
      confiance: 0.4,
      items: [AnalyseItem(nom: 'Riz au gras', quantite: 1, unite: 'assiette')],
    );
    final resultat = mapper.mapper(analyse: analyse, catalogue: catalogue);

    expect(resultat.minKcal, closeTo(540 * 0.7, 0.01));
    expect(resultat.maxKcal, closeTo(540 * 1.3, 0.01));
  });

  test('« 2 cuillères à soupe » d\'huile suit l\'équivalence générique', () {
    expect(
      portionEnGrammes(
        aliment: catalogue.byId('huile_palme'),
        quantite: 2,
        unite: 'cuillere_soupe',
      ),
      26,
    );
  });

  test(
    'une unité inconnue retombe sur une portion prudente, jamais extrême',
    () {
      expect(
        portionEnGrammes(
          aliment: catalogue.byId('riz_gras'),
          quantite: 1,
          unite: 'poignee mysterieuse',
        ),
        150,
      );
    },
  );

  test('la ligne de journal reprend le nom, les grammes et les totaux', () {
    final resultat = mapper.mapper(
      analyse: const AnalysePhoto(
        items: [
          AnalyseItem(nom: 'Riz au gras', quantite: 0.5, unite: 'assiette'),
        ],
      ),
      catalogue: catalogue,
    );
    final ligne = resultat.lignes.first.toJournalLine();

    expect(ligne.foodName, 'Riz au gras');
    expect(ligne.grams, 150);
    expect(ligne.totals.kcal, closeTo(270, 0.01));
    expect(ligne.measureLabel, 'assiette');
  });
}
