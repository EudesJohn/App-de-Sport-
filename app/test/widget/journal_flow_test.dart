/// Parcours du tableau de bord : ajout d'un repas depuis la base locale et
/// création du profil qui fixe l'objectif calorique.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrisnap/data/catalogue_loader.dart';
import 'package:nutrisnap/domain/catalog/food_catalog.dart';
import 'package:nutrisnap/domain/models/food.dart';
import 'package:nutrisnap/domain/models/recipe.dart';
import 'package:nutrisnap/main.dart';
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
  final recipes = [
    for (final brut in recettes) Recipe.fromJson(brut as Map<String, dynamic>),
  ];
  return CatalogueLocal(
    catalog: FoodCatalog(foods: foods, version: 1),
    recipes: recipes,
    foodsById: {for (final food in foods) food.id: food},
  );
}

Future<void> _demarrer(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1000, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final local = _catalogue();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [catalogueProvider.overrideWith((ref) async => local)],
      child: const NutriSnapApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Découvrir NutriSnap'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('ajouter un repas depuis la base locale puis le supprimer', (
    tester,
  ) async {
    await _demarrer(tester);

    expect(find.textContaining('Rien de noté'), findsOneWidget);

    await tester.tap(find.widgetWithText(FloatingActionButton, 'Ajouter'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'riz');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Riz blanc cru').first);
    await tester.pumpAndSettle();

    expect(find.text('Comment tu le sers d\'habitude ?'), findsOneWidget);
    await tester.tap(find.text('Ajouter au repas'));
    await tester.pumpAndSettle();

    // De retour au tableau de bord, le repas compte dans les apports.
    expect(find.textContaining('Riz blanc cru ajouté'), findsOneWidget);
    expect(find.text('Riz blanc cru'), findsOneWidget);
    expect(find.textContaining('Choix dans la liste'), findsOneWidget);
    expect(find.textContaining('Rien de noté'), findsNothing);

    await tester.tap(find.byTooltip('Supprimer ce repas'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Rien de noté'), findsOneWidget);
  });

  testWidgets('créer son profil remplace l\'objectif provisoire', (
    tester,
  ) async {
    await _demarrer(tester);

    await tester.tap(find.text('Créer mon profil'));
    await tester.pumpAndSettle();
    expect(find.text('Mon profil'), findsOneWidget);

    await tester.ensureVisible(find.text('Calculer mon objectif'));
    await tester.tap(find.text('Calculer mon objectif'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Objectif enregistré'), findsOneWidget);
    expect(find.text('Modifier'), findsOneWidget);
    expect(find.textContaining('Objectif calculé pour toi'), findsOneWidget);
  });

  testWidgets('un adolescent ne peut pas recevoir d\'objectif', (tester) async {
    await _demarrer(tester);

    await tester.tap(find.text('Créer mon profil'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(1), '16');
    await tester.ensureVisible(find.text('Calculer mon objectif'));
    await tester.tap(find.text('Calculer mon objectif'));
    await tester.pumpAndSettle();

    expect(find.text('Application réservée aux adultes'), findsOneWidget);
    expect(find.textContaining('18 ans'), findsWidgets);
  });
}
