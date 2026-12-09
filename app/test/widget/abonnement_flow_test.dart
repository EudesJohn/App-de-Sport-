/// Parcours d'abonnement : offres → moyen de paiement → attente → succès.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrisnap/data/catalogue_loader.dart';
import 'package:nutrisnap/data/payments/offres_locales.dart';
import 'package:nutrisnap/data/payments/paiement_api.dart';
import 'package:nutrisnap/domain/catalog/food_catalog.dart';
import 'package:nutrisnap/domain/models/food.dart';
import 'package:nutrisnap/domain/models/recipe.dart';
import 'package:nutrisnap/main.dart';
import 'package:nutrisnap/presentation/abonnement/abonnement_providers.dart';
import 'package:nutrisnap/presentation/pantry/pantry_providers.dart';

CatalogueLocal _catalogue() {
  final aliments =
      jsonDecode(File('assets/db/aliments.json').readAsStringSync())
          as List<dynamic>;
  final recettes =
      jsonDecode(File('assets/db/recettes.json').readAsStringSync())
          as List<dynamic>;
  final foods = [
    for (final brut in aliments) Food.fromJson(brut as Map<String, dynamic>),
  ];
  return CatalogueLocal(
    catalog: FoodCatalog(foods: foods, version: 1),
    recipes: [
      for (final brut in recettes)
        Recipe.fromJson(brut as Map<String, dynamic>),
    ],
    foodsById: {for (final food in foods) food.id: food},
  );
}

Future<ProviderContainer> _demarrer(
  WidgetTester tester, {
  PaiementApi? api,
}) async {
  tester.view.physicalSize = const Size(1000, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final local = _catalogue();
  final container = ProviderContainer(
    overrides: [
      catalogueProvider.overrideWith((ref) async => local),
      paiementApiProvider.overrideWithValue(
        api ?? PaiementApiSimule(reussiApres: 1),
      ),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const NutriSnapApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Découvrir NutriSnap'));
  await tester.pumpAndSettle();
  return container;
}

Future<void> _ouvrirOffres(WidgetTester tester) async {
  await tester.tap(find.text('Offres').last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('les offres affichent les prix en FCFA et l\'économie annuelle', (
    tester,
  ) async {
    await _demarrer(tester);
    await _ouvrirOffres(tester);

    expect(find.text('1000 FCFA/mois'), findsOneWidget);
    expect(find.text('2000 FCFA/mois'), findsOneWidget);

    await tester.tap(find.text('Annuel'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Économise 4000 FCFA'), findsOneWidget);
    expect(find.textContaining('8000 FCFA/an'), findsOneWidget);
  });

  testWidgets('Celtiis est visible mais désactivé (non supporté)', (
    tester,
  ) async {
    await _demarrer(tester);
    await _ouvrirOffres(tester);
    await tester.tap(find.text('Choisir Premium').first);
    await tester.pumpAndSettle();

    expect(find.text('Celtiis Cash'), findsOneWidget);
    expect(find.text('Indisponible actuellement'), findsOneWidget);

    final radio = tester.widget<RadioListTile<MoyenPaiementUi>>(
      find.widgetWithText(RadioListTile<MoyenPaiementUi>, 'Celtiis Cash'),
    );
    expect(
      radio.enabled,
      isFalse,
      reason: 'Celtiis ne doit pas être sélectionnable',
    );
  });

  testWidgets('paiement simulé : attente puis succès et abonnement actif', (
    tester,
  ) async {
    final container = await _demarrer(
      tester,
      api: PaiementApiSimule(reussiApres: 2),
    );
    await _ouvrirOffres(tester);
    await tester.tap(find.text('Choisir Premium').first);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '+22997123456');
    await tester.tap(find.textContaining('Payer 1000 FCFA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Paiement en cours'), findsOneWidget);
    expect(find.textContaining('Référence : NUTRI-SIM'), findsOneWidget);
    expect(find.textContaining('Temps restant'), findsOneWidget);

    // Deuxième vérification → succès (le premier passage est "en attente").
    await tester.pump(const Duration(seconds: 9));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Paiement réussi'), findsOneWidget);
    expect(container.read(abonnementProvider), isNotNull);
    expect(container.read(planCourantProvider), 'premium_mensuel');
  });

  testWidgets('l\'essai gratuit ne peut être utilisé qu\'une fois', (
    tester,
  ) async {
    await _demarrer(tester);
    await _ouvrirOffres(tester);

    await tester.tap(find.text('Essayer Premium 7 jours gratuitement'));
    await tester.pumpAndSettle();

    expect(find.text('Tu as déjà utilisé ton essai gratuit.'), findsOneWidget);
    expect(find.text('Essayer Premium 7 jours gratuitement'), findsNothing);
  });
}
