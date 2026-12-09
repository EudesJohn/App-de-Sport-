/// Bandeau discret affiché quand l'essai ou l'abonnement se termine bientôt.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'abonnement_providers.dart';
import 'offres_screen.dart';

class BandeauEcheance extends ConsumerWidget {
  const BandeauEcheance({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final echeance = ref.watch(echeanceProvider);
    if (!echeance.afficherBandeau) return const SizedBox.shrink();

    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      color: theme.colorScheme.tertiaryContainer,
      padding: EdgeInsets.fromLTRB(
        16,
        MediaQuery.paddingOf(context).top + 8,
        8,
        8,
      ),
      child: Row(
        children: [
          const Icon(Icons.schedule, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(echeance.message, style: theme.textTheme.bodySmall),
          ),
          if (echeance.proposerRenouvellement)
            TextButton(
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const OffresScreen())),
              child: const Text('Renouveler'),
            ),
        ],
      ),
    );
  }
}
