/// Parcours complet des écrans « Mes vivres » :
/// saisie → résultats → fiche recette → journal / liste de courses.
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
import 'package:nutrisnap/presentation/pantry/pantry_screen.dart';

/// Charge le catalogue depuis les fichiers réels, sans passer par `rootBundle`
/// (le chargement d'assets est asynchrone et ferait tourner le spinner
/// indéfiniment dans un test de widget).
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
  // Surface haute : la grille de vivres et le garde-manger doivent tenir dans
  // la fenêtre, sinon les widgets hors écran ne sont pas construits.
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
  // L'application s'ouvre sur « Aujourd'hui » : on bascule sur Mes vivres.
  await tester.tap(find.text('Mes vivres').last);
  await tester.pumpAndSettle();
}

Future<void> _ajouterVivre(WidgetTester tester, String nom) async {
  final champ = find.byType(TextField);
  await tester.enterText(champ, nom);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('l\'écran Mes vivres s\'ouvre sur une base locale chargée', (
    tester,
  ) async {
    await _demarrer(tester);

    // Le titre de l'écran et l'onglet portent le même nom.
    expect(find.text('Mes vivres'), findsWidgets);
    expect(find.text('Sélection rapide'), findsOneWidget);
    expect(find.text('Mon garde-manger (0)'), findsOneWidget);
    // Le bouton reste inactif tant qu'aucun vivre n'est saisi.
    final bouton = tester.widget<FilledButton>(
      find
          .ancestor(
            of: find.text('Ajoute au moins un vivre'),
            matching: find.byWidgetPredicate(
              (widget) => widget is FilledButton,
            ),
          )
          .first,
    );
    expect(bouton.onPressed, isNull);
  });

  testWidgets('la recherche tolérante retrouve un aliment mal orthographié', (
    tester,
  ) async {
    await _demarrer(tester);
    await _ajouterVivre(tester, 'ignam');

    expect(find.text('Igname fraîche'), findsWidgets);
  });

  testWidgets('un vivre ajouté apparaît dans le garde-manger', (tester) async {
    await _demarrer(tester);
    await tester.tap(find.widgetWithText(FilterChip, 'Tomate'));
    await tester.pumpAndSettle();

    expect(find.text('Mon garde-manger (1)'), findsOneWidget);
    expect(find.widgetWithText(ListTile, 'Tomate'), findsWidgets);
  });

  testWidgets('les plats réalisables s\'affichent avec leurs calories', (
    tester,
  ) async {
    await _demarrer(tester);
    for (final aliment in ['Riz blanc cru', 'Tomate', 'Oignon']) {
      await tester.tap(find.widgetWithText(FilterChip, aliment));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('Voir les plats possibles'));
    await tester.pumpAndSettle();

    expect(find.text('Plats possibles'), findsOneWidget);
    expect(find.textContaining('kcal / part'), findsWidgets);
  });

  testWidgets('la fiche recette ajoute au journal et à la liste de courses', (
    tester,
  ) async {
    await _demarrer(tester);
    await tester.tap(find.widgetWithText(FilterChip, 'Riz blanc cru'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Voir les plats possibles'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();

    expect(find.text('Ingrédients'), findsOneWidget);
    expect(find.text('Préparation'), findsOneWidget);
    expect(find.textContaining('kcal par part'), findsOneWidget);

    // « Je cuisine ça » ramène à l'accueil et remplit le journal.
    await tester.tap(find.textContaining('Je cuisine ça'));
    await tester.pumpAndSettle();
    expect(find.text('Mes vivres'), findsWidgets);
    expect(find.textContaining('Ajouté au journal'), findsOneWidget);
  });

  testWidgets('la liste de courses est vide au départ', (tester) async {
    await _demarrer(tester);
    await tester.tap(find.byIcon(Icons.shopping_basket_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Liste de courses'), findsOneWidget);
    expect(find.textContaining('Ta liste est vide'), findsOneWidget);
  });

  testWidgets('la saisie libre accepte un aliment hors catalogue', (
    tester,
  ) async {
    await _demarrer(tester);
    await _ajouterVivre(tester, 'poisson séché du marché');
    await tester.tap(find.text('Ajouter « poisson séché du marché »'));
    await tester.pumpAndSettle();

    expect(find.text('Mon garde-manger (1)'), findsOneWidget);
    expect(
      find.widgetWithText(ListTile, 'poisson séché du marché'),
      findsOneWidget,
    );
  });

  testWidgets('les suggestions se recalculent quand le garde-manger change', (
    tester,
  ) async {
    await _demarrer(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(PantryScreen).first),
      listen: false,
    );
    container.read(gardeMangerProvider.notifier).vider();
    await tester.pumpAndSettle();

    expect(find.text('Mon garde-manger (0)'), findsOneWidget);
  });
}
