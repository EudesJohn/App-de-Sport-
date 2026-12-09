/// Stockage chiffré de la session Supabase.
///
/// Le journal métier reste dans les préférences locales, mais le JWT et le
/// refresh token Supabase sont délégués à Android Keystore / iOS Keychain via
/// flutter_secure_storage. Aucun token d'authentification n'est écrit en clair.
library;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../local/stockage_local.dart';

class SecureSupabaseStorage extends LocalStorage {
  SecureSupabaseStorage({
    required StockageLocal preferencesExistantes,
    FlutterSecureStorage? storage,
  }) : _preferencesExistantes = preferencesExistantes,
       _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  final StockageLocal _preferencesExistantes;

  @override
  Future<void> initialize() async {
    if (await hasAccessToken()) return;
    // Migre la session v2 existante une fois vers Keystore/Keychain afin de ne
    // pas déconnecter les comptes déjà authentifiés lors de cette mise à jour.
    final sessionExistante = _preferencesExistantes.lire(
      supabasePersistSessionKey,
    );
    if (sessionExistante == null || sessionExistante.isEmpty) return;
    await persistSession(sessionExistante);
    await _preferencesExistantes.supprimer(supabasePersistSessionKey);
  }

  @override
  Future<String?> accessToken() =>
      _storage.read(key: supabasePersistSessionKey);

  @override
  Future<bool> hasAccessToken() =>
      _storage.containsKey(key: supabasePersistSessionKey);

  @override
  Future<void> persistSession(String persistSessionString) => _storage.write(
    key: supabasePersistSessionKey,
    value: persistSessionString,
  );

  @override
  Future<void> removePersistedSession() =>
      _storage.delete(key: supabasePersistSessionKey);
}
