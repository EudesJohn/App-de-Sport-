/// Écran affiché uniquement après un lien de récupération Supabase.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/auth/service_auth.dart';
import 'auth_providers.dart';

class ReinitialiserMotDePasseScreen extends ConsumerStatefulWidget {
  const ReinitialiserMotDePasseScreen({super.key});

  @override
  ConsumerState<ReinitialiserMotDePasseScreen> createState() =>
      _ReinitialiserMotDePasseScreenState();
}

class _ReinitialiserMotDePasseScreenState
    extends ConsumerState<ReinitialiserMotDePasseScreen> {
  final _formulaire = GlobalKey<FormState>();
  final _motDePasse = TextEditingController();
  final _confirmation = TextEditingController();
  bool _obscur = true;
  bool _enCours = false;
  String? _erreur;

  @override
  void dispose() {
    _motDePasse.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formulaire,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.lock_reset,
                          size: 42,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Nouveau mot de passe',
                          style: theme.textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Choisis un mot de passe unique pour sécuriser ton compte NutriSnap.',
                          style: theme.textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 22),
                        TextFormField(
                          controller: _motDePasse,
                          obscureText: _obscur,
                          autofocus: true,
                          decoration: InputDecoration(
                            labelText: 'Nouveau mot de passe',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              tooltip: _obscur ? 'Afficher' : 'Masquer',
                              onPressed: () =>
                                  setState(() => _obscur = !_obscur),
                              icon: Icon(
                                _obscur
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                          validator: (valeur) =>
                              _validerMotDePasse(valeur ?? ''),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _confirmation,
                          obscureText: _obscur,
                          decoration: const InputDecoration(
                            labelText: 'Confirmer le mot de passe',
                            prefixIcon: Icon(Icons.verified_user_outlined),
                          ),
                          validator: (valeur) => valeur != _motDePasse.text
                              ? 'Les deux mots de passe sont différents.'
                              : null,
                        ),
                        if (_erreur != null) ...[
                          const SizedBox(height: 14),
                          Text(
                            _erreur!,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ],
                        const SizedBox(height: 22),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _enCours ? null : _enregistrer,
                            child: _enCours
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Enregistrer et continuer'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String? _validerMotDePasse(String valeur) {
    if (valeur.length < 12) return 'Au moins 12 caractères.';
    if (!RegExp(r'[A-Z]').hasMatch(valeur) ||
        !RegExp(r'[a-z]').hasMatch(valeur) ||
        !RegExp(r'\d').hasMatch(valeur)) {
      return 'Ajoute une majuscule, une minuscule et un chiffre.';
    }
    return null;
  }

  Future<void> _enregistrer() async {
    if (!(_formulaire.currentState?.validate() ?? false)) return;
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .definirNouveauMotDePasse(_motDePasse.text);
    } on EchecAuth catch (erreur) {
      if (mounted) setState(() => _erreur = erreur.message);
    } catch (_) {
      if (mounted) {
        setState(() => _erreur = 'Impossible de modifier le mot de passe.');
      }
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }
}
