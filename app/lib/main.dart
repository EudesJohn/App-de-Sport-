/// NutriSnap — point d'entrée.
///
/// Le stockage local est ouvert avant le premier écran : le profil, le journal
/// et le suivi sont relus depuis l'appareil dès le démarrage. Supabase est
/// initialisé seulement quand le build fournit l'URL et la clé publique.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/auth/service_auth.dart';
import 'data/auth/secure_supabase_storage.dart';
import 'data/local/stockage_local.dart';
import 'presentation/auth/auth_gate.dart';
import 'presentation/demarrage/ecran_demarrage.dart';
import 'presentation/stockage/stockage_providers.dart';
import 'presentation/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Barre d'état transparente : le fond clair de l'application monte jusqu'en
  // haut de l'écran au lieu de laisser une bande grise vide.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: CouleursNutriSnap.fond,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  runApp(const DemarrageNutriSnap());
}

/// Prépare le stockage et la session sans bloquer la première image Flutter.
/// Aucun délai artificiel n'est ajouté à l'écran de démarrage.
class DemarrageNutriSnap extends StatefulWidget {
  const DemarrageNutriSnap({super.key});

  @override
  State<DemarrageNutriSnap> createState() => _DemarrageNutriSnapState();
}

class _DemarrageNutriSnapState extends State<DemarrageNutriSnap> {
  late Future<StockageLocal> _preparation;
  bool _supabaseInitialise = false;

  @override
  void initState() {
    super.initState();
    _preparation = _preparer();
  }

  Future<StockageLocal> _preparer() async {
    StockageLocal stockage;
    try {
      stockage = await StockagePreferences.ouvrir();
    } catch (_) {
      // Stockage indisponible : l'application reste utilisable pour la session.
      stockage = StockageMemoire();
    }

    if (supabaseConfigure && !_supabaseInitialise) {
      // Les retours OAuth (Google) arrivent par le lien profond
      // `com.nutrisnap.nutrisnap://login-callback`, écouté automatiquement.
      await Supabase.initialize(
        url: urlSupabase,
        publishableKey: cleSupabase,
        authOptions: FlutterAuthClientOptions(
          localStorage: SecureSupabaseStorage(preferencesExistantes: stockage),
        ),
      );
      _supabaseInitialise = true;
    }
    return stockage;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<StockageLocal>(
    future: _preparation,
    builder: (context, snapshot) {
      if (snapshot.hasData) {
        return ProviderScope(
          overrides: [
            stockageBaseProvider.overrideWithValue(snapshot.requireData),
          ],
          child: const NutriSnapApp(),
        );
      }
      return MaterialApp(
        title: 'NutriSnap',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.clair(),
        home: EcranDemarrage(
          onReessayer: snapshot.hasError
              ? () => setState(() => _preparation = _preparer())
              : null,
        ),
      );
    },
  );
}

class NutriSnapApp extends StatelessWidget {
  const NutriSnapApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NutriSnap',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.clair(),
      home: const AuthGate(),
    );
  }
}
