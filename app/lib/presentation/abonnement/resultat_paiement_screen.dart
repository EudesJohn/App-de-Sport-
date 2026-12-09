/// Écran de succès ou d'échec du paiement.
library;

import 'package:flutter/material.dart';

import '../../domain/payments/abonnement.dart';
import 'offres_screen.dart';

class ResultatPaiementScreen extends StatelessWidget {
  const ResultatPaiementScreen({
    super.key,
    required this.succes,
    required this.message,
    required this.offre,
  });

  final bool succes;
  final String message;
  final Offre offre;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final couleur = succes
        ? theme.colorScheme.primary
        : theme.colorScheme.error;

    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(
          title: Text(succes ? 'Paiement réussi' : 'Paiement non abouti'),
          automaticallyImplyLeading: false,
        ),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 32),
              Icon(
                succes ? Icons.check_circle_outline : Icons.error_outline,
                size: 72,
                color: couleur,
              ),
              const SizedBox(height: 16),
              Text(
                succes ? 'Merci !' : 'Le paiement n\'a pas abouti',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center),
              if (succes) ...[
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text(offre.nom, style: theme.textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text('${offre.prixFcfa} FCFA'),
                        const SizedBox(height: 8),
                        const Text(
                          'Un reçu est disponible dans « Mon abonnement ».',
                          style: TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              ] else ...[
                const SizedBox(height: 16),
                const Text(
                  'Si tu as été débité, conserve ta référence et consulte l’historique avant de réessayer. La confirmation de l’opérateur peut arriver plus tard.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13),
                ),
              ],
              const Spacer(),
              FilledButton(
                onPressed: () =>
                    Navigator.of(context).popUntil((route) => route.isFirst),
                child: const Text('Retour à l\'application'),
              ),
              const SizedBox(height: 8),
              if (!succes)
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const OffresScreen()),
                  ),
                  child: const Text('Réessayer'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
