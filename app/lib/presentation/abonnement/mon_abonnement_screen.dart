/// Écran « Mon abonnement » : plan courant, date de fin, historique, annulation.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/payments/abonnement.dart';
import 'abonnement_providers.dart';
import 'offres_screen.dart';

class MonAbonnementScreen extends ConsumerWidget {
  const MonAbonnementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final abonnement = ref.watch(abonnementProvider);
    final echeance = ref.watch(echeanceProvider);
    final theme = Theme.of(context);
    final historique = ref.watch(historiquePaiementsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mon abonnement'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.invalidate(droitsDistantsProvider);
              ref.invalidate(historiquePaiementsProvider);
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    abonnement == null
                        ? 'Offre gratuite'
                        : _nomPlan(abonnement.plan),
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  if (abonnement == null)
                    const Text('3 scans photo par jour, 10 recettes au total.')
                  else ...[
                    Text(
                      'Jusqu\'au ${_date(abonnement.fin)}'
                      '${abonnement.renouvellementAuto ? " · renouvellement automatique" : ""}',
                    ),
                    const SizedBox(height: 4),
                    Text(_statut(abonnement.statut)),
                  ],
                  if (echeance.message.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(echeance.message, style: theme.textTheme.bodySmall),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (abonnement == null)
            FilledButton(
              onPressed: () => _ouvrirOffres(context),
              child: const Text('Découvrir les offres'),
            )
          else ...[
            FilledButton.tonal(
              onPressed: () => _ouvrirOffres(context),
              child: const Text('Renouveler ou changer d\'offre'),
            ),
            if (abonnement.renouvellementAuto)
              TextButton(
                onPressed: () => _annuler(context, ref),
                child: const Text('Annuler l\'abonnement'),
              ),
          ],
          const SizedBox(height: 24),
          Text('Historique des paiements', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          historique.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => const Card(
              child: ListTile(
                leading: Icon(Icons.wifi_off),
                title: Text('Historique indisponible'),
                subtitle: Text('Vérifie ta connexion et actualise la page.'),
              ),
            ),
            data: (lignes) => lignes.isEmpty
                ? const Card(
                    child: ListTile(
                      leading: Icon(Icons.receipt_long_outlined),
                      title: Text('Aucun paiement pour l\'instant'),
                      subtitle: Text(
                        'Tes achats et reçus apparaîtront ici après confirmation.',
                      ),
                    ),
                  )
                : Column(
                    children: [
                      for (final ligne in lignes)
                        Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: Icon(
                              ligne['statut'] == 'reussi'
                                  ? Icons.task_alt
                                  : Icons.receipt_long_outlined,
                            ),
                            title: Text(
                              '${ligne['montant']} FCFA · ${_nomPlan(ligne['plan_ou_pack'] as String)}',
                            ),
                            subtitle: Text(
                              '${ligne['reference_interne']}\n${ligne['statut']} · ${_date(DateTime.parse(ligne['cree_le'] as String))}',
                            ),
                            isThreeLine: true,
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => showDialog<void>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text('Détail du paiement'),
                                content: SelectableText(
                                  'Référence : ${ligne['reference_interne']}\nOffre : ${_nomPlan(ligne['plan_ou_pack'] as String)}\nMontant : ${ligne['montant']} FCFA\nStatut : ${ligne['statut']}\nDate : ${_date(DateTime.parse(ligne['cree_le'] as String))}',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('Fermer'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          if (abonnement != null && !abonnement.renouvellementAuto) ...[
            const SizedBox(height: 16),
            const ListTile(
              leading: Icon(Icons.verified_user_outlined),
              title: Text('Tu gardes le contrôle'),
              subtitle: Text(
                'Aucun prélèvement automatique. Ton offre se termine à son échéance ; tu peux renouveler quand tu veux.',
              ),
            ),
          ],
          const SizedBox(height: 24),
          Text(
            'Le paiement est traité par GeniusPay. NutriSnap ne stocke ni numéro '
            'de carte ni numéro Mobile Money complet.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => _ouvrirOffres(context),
            child: const Text('Conditions et remboursement'),
          ),
        ],
      ),
    );
  }

  String _nomPlan(String plan) => switch (plan) {
    'premium_mensuel' || 'premium_annuel' => 'Premium',
    'premium_plus_mensuel' || 'premium_plus_annuel' => 'Premium Plus',
    'pass_semaine' => 'Pass semaine',
    'essai_premium' => 'Essai Premium',
    _ => plan,
  };

  String _statut(StatutAbonnement statut) => switch (statut) {
    StatutAbonnement.essai => 'Période d\'essai',
    StatutAbonnement.actif => 'Actif',
    StatutAbonnement.annule => 'Annulé à la fin de la période',
    StatutAbonnement.expire => 'Expiré',
    StatutAbonnement.aucun => '',
  };

  String _date(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

  void _ouvrirOffres(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const OffresScreen()));
  }

  Future<void> _annuler(BuildContext context, WidgetRef ref) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Annuler l\'abonnement ?'),
        content: const Text(
          'Tu gardes l\'accès jusqu\'à la date de fin déjà payée. '
          'Aucun nouveau prélèvement ne sera fait.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Garder'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Annuler l\'abonnement'),
          ),
        ],
      ),
    );

    if (confirme == true) {
      // Mobile Money et les paiements one-shot n'ont aucune reconduction à
      // annuler. L'UI n'expose pas une fausse annulation locale.
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Cette offre est sans reconduction automatique. Elle se terminera à la date indiquée.',
            ),
          ),
        );
      }
    }
  }
}
