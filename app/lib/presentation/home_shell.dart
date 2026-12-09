/// Coque de l'application : aujourd'hui, vivres, offres, abonnement.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'abonnement/bandeau_echeance.dart';
import 'abonnement/abonnement_providers.dart';
import 'abonnement/mon_abonnement_screen.dart';
import 'abonnement/offres_screen.dart';
import 'dashboard/dashboard_screen.dart';
import 'pantry/pantry_screen.dart';
import 'sync/sync_providers.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell>
    with WidgetsBindingObserver {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Tentative silencieuse au démarrage : ce qui reste à envoyer repart sans
    // bloquer l'interface ni afficher d'erreur.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(outboxProvider.notifier).synchroniser();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      // Le retour du navigateur relit les droits et reçus serveur ; il n'est
      // jamais traité comme une preuve de succès de paiement.
      ref.invalidate(droitsDistantsProvider);
      ref.invalidate(historiquePaiementsProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          const BandeauEcheance(),
          Expanded(
            child: IndexedStack(
              index: _index,
              children: const [
                DashboardScreen(),
                PantryScreen(),
                OffresScreen(),
                MonAbonnementScreen(),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.today_outlined),
            selectedIcon: Icon(Icons.today),
            label: 'Aujourd\'hui',
          ),
          NavigationDestination(
            icon: Icon(Icons.kitchen_outlined),
            selectedIcon: Icon(Icons.kitchen),
            label: 'Mes vivres',
          ),
          NavigationDestination(
            icon: Icon(Icons.workspace_premium_outlined),
            selectedIcon: Icon(Icons.workspace_premium),
            label: 'Offres',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Abonnement',
          ),
        ],
      ),
    );
  }
}
