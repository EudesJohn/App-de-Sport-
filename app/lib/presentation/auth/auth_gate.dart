/// Aiguillage d'entrée : connexion ou application.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../home_shell.dart';
import 'auth_providers.dart';
import 'connexion_screen.dart';
import 'reinitialiser_mot_de_passe_screen.dart';

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final recuperation = ref.watch(recuperationMotDePasseProvider);

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      switchInCurve: Curves.easeOutCubic,
      child: recuperation
          ? const ReinitialiserMotDePasseScreen(key: ValueKey('recuperation'))
          : session == null
          ? const ConnexionScreen(key: ValueKey('connexion'))
          : const HomeShell(key: ValueKey('application')),
    );
  }
}
