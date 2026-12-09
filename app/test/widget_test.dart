/// Vérifie que l'application propose la découverte offline puis ouvre le tableau de bord.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrisnap/main.dart';

void main() {
  testWidgets('l\'application s\'ouvre sur Aujourd\'hui', (tester) async {
    tester.view.physicalSize = const Size(1000, 2200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ProviderScope(child: NutriSnapApp()));
    await tester.pump();

    // Sans serveur, l'accueil explique le mode local au lieu d'exposer un faux login.
    expect(find.text('Ton assiette, à ta façon.'), findsOneWidget);
    await tester.tap(find.text('Découvrir NutriSnap'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Aujourd\'hui'), findsWidgets);
    expect(find.text('Commence par un repas'), findsOneWidget);
    expect(find.textContaining('Il te reste'), findsOneWidget);
    expect(find.text('Configure ton profil'), findsOneWidget);
    expect(find.text('Créer mon profil'), findsOneWidget);
  });
}
