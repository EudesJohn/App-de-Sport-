import 'dart:io';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrisnap/presentation/auth/auth_providers.dart';
import 'package:nutrisnap/presentation/auth/connexion_screen.dart';
import 'package:nutrisnap/presentation/dashboard/dashboard_screen.dart';
import 'package:nutrisnap/presentation/demarrage/ecran_demarrage.dart';
import 'package:nutrisnap/presentation/theme/app_theme.dart';
import 'package:nutrisnap/presentation/reminders/rappels_providers.dart';

void main() {
  testWidgets('le démarrage affiche le visuel fourni et le chargement', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.clair(), home: const EcranDemarrage()),
    );
    await tester.pump();
    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as AssetImage).assetName, 'assets/brand/splash.png');
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('le démarrage interrompu permet de réessayer', (tester) async {
    var tentatives = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.clair(),
        home: EcranDemarrage(onReessayer: () => tentatives++),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.tap(find.text('Réessayer'));
    expect(tentatives, 1);
    expect(tester.takeException(), isNull);
  });

  setUpAll(() async {
    // FlutterTest/Ahem remplace les glyphes par des rectangles. Les aperçus
    // doivent utiliser les mêmes polices que l'application Android.
    final config =
        jsonDecode(await File('.dart_tool/package_config.json').readAsString())
            as Map<String, dynamic>;
    final packages = config['packages'] as List<dynamic>;
    final flutter = packages.cast<Map<String, dynamic>>().firstWhere(
      (p) => p['name'] == 'flutter',
    );
    final root = Uri.parse(flutter['rootUri'] as String);
    final sdk = Directory.fromUri(root).parent.parent;
    final fonts = Directory('${sdk.path}/bin/cache/artifacts/material_fonts');
    final roboto = FontLoader('Roboto');
    for (final name in [
      'roboto-regular.ttf',
      'roboto-medium.ttf',
      'roboto-bold.ttf',
    ]) {
      roboto.addFont(
        File('${fonts.path}/$name').readAsBytes().then(ByteData.sublistView),
      );
    }
    await roboto.load();
    await (FontLoader('MaterialIcons')..addFont(
          File(
            '${fonts.path}/materialicons-regular.otf',
          ).readAsBytes().then(ByteData.sublistView),
        ))
        .load();
  });

  Future<void> preparer(
    WidgetTester tester,
    Widget ecran, {
    bool auth = false,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (auth) modeReelProvider.overrideWithValue(true),
          rappelDuMomentProvider.overrideWithValue(null),
        ],
        child: RepaintBoundary(
          key: const ValueKey('capture'),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.clair(),
            home: ecran,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    if (images.isNotEmpty) {
      final contexte = tester.element(find.byType(Image).first);
      await tester.runAsync(() async {
        for (final image in images) {
          await precacheImage(image.image, contexte);
        }
      });
      await tester.pumpAndSettle();
      for (final image in tester.widgetList<RawImage>(find.byType(RawImage))) {
        expect(image.image, isNotNull, reason: 'Le visuel doit être décodé.');
      }
    }
    expect(tester.takeException(), isNull);
  }

  testWidgets('accueil sur téléphone compact', (tester) async {
    await preparer(
      tester,
      DashboardScreen(maintenant: DateTime(2026, 11, 18, 10)),
    );
    await expectLater(
      find.byKey(const ValueKey('capture')),
      matchesGoldenFile('goldens/accueil_mobile.png'),
    );
  });

  testWidgets('connexion sur téléphone compact', (tester) async {
    await preparer(tester, const ConnexionScreen(), auth: true);
    await expectLater(
      find.byKey(const ValueKey('capture')),
      matchesGoldenFile('goldens/connexion_mobile.png'),
    );
  });

  testWidgets('découverte sur téléphone compact', (tester) async {
    await preparer(tester, const ConnexionScreen());
    await expectLater(
      find.byKey(const ValueKey('capture')),
      matchesGoldenFile('goldens/decouverte_mobile.png'),
    );
  });
}
