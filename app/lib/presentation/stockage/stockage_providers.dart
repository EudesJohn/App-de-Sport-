/// Accès au stockage local depuis les providers Riverpod.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/local/stockage_local.dart';
import '../../data/auth/service_auth.dart';

/// Stockage en mémoire par défaut : les tests n'ont rien à configurer.
/// `main.dart` remplace ce provider par `StockagePreferences` au démarrage.
final stockageBaseProvider = Provider<StockageLocal>(
  (ref) => StockageMemoire(),
);

final _identifiantAuthentifieProvider = StreamProvider<String?>((ref) async* {
  if (!supabaseConfigure) {
    yield null;
    return;
  }
  final auth = Supabase.instance.client.auth;
  yield auth.currentUser?.id;
  yield* auth.onAuthStateChange.map((event) => event.session?.user.id);
});

/// Espace local isolé par compte. Le service d'authentification utilise la base
/// directement afin d'éviter une dépendance circulaire.
final stockageProvider = Provider<StockageLocal>((ref) {
  final idAuthentifie = ref.watch(
    _identifiantAuthentifieProvider.select((event) => event.valueOrNull),
  );
  final id = supabaseConfigure
      ? (idAuthentifie ??
            Supabase.instance.client.auth.currentUser?.id ??
            'visiteur')
      : 'visiteur';
  return StockageCadreUtilisateur(ref.watch(stockageBaseProvider), id);
});
