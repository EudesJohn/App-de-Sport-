/// Bilan des sept derniers jours (F5.6) : tendance, régularité, poids, eau et
/// marche. Aucun jugement, aucune moyenne présentée comme une note.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'journal_providers.dart';

class BilanHebdoScreen extends ConsumerWidget {
  const BilanHebdoScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final bilan = ref.watch(bilanHebdoProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Bilan de la semaine')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Card(
            color: theme.colorScheme.surfaceContainerHigh,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tendance sur 7 jours',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    bilan.averageKcal <= 0
                        ? 'Pas encore assez de repas notés pour une tendance.'
                        : '${bilan.averageKcal.round()} kcal en moyenne les jours notés',
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    bilan.totalDays == 0
                        ? 'Note un repas pour commencer à voir ta semaine.'
                        : '${bilan.successfulDays} jour${bilan.successfulDays > 1 ? 's' : ''} '
                              'dans la limite sur ${bilan.totalDays} jour${bilan.totalDays > 1 ? 's' : ''} noté${bilan.totalDays > 1 ? 's' : ''}.',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(bilan.comment, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Tuile(
                icone: Icons.water_drop_outlined,
                titre: 'Eau',
                valeur:
                    '${bilan.averageWaterGlasses.toStringAsFixed(1).replaceAll('.', ',')} verres/jour',
              ),
              _Tuile(
                icone: Icons.directions_walk,
                titre: 'Marche',
                valeur: '${bilan.walkedMinutes} min',
              ),
              _Tuile(
                icone: Icons.monitor_weight_outlined,
                titre: 'Poids',
                valeur: switch (bilan.weightChangeKg) {
                  null => 'pas assez de pesées',
                  final change when change.abs() < 0.1 => 'stable',
                  final change =>
                    '${change > 0 ? '+' : '−'}'
                        '${change.abs().toStringAsFixed(1).replaceAll('.', ',')} kg',
                },
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Jour par jour', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final jour in bilan.days)
            _LigneJour(
              date: jour.date,
              kcal: jour.consumed.kcal,
              objectif: jour.targetKcal,
              eau: jour.waterGlasses,
              over: jour.isOverLimit,
            ),
          const SizedBox(height: 16),
          Text(
            'Ce bilan sert à repérer des tendances, pas à te noter. Une semaine '
            'irrégulière reste une semaine normale.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _Tuile extends StatelessWidget {
  const _Tuile({
    required this.icone,
    required this.titre,
    required this.valeur,
  });

  final IconData icone;
  final String titre;
  final String valeur;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 160,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icone, size: 20),
              const SizedBox(height: 6),
              Text(valeur, style: theme.textTheme.titleSmall),
              Text(titre, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

class _LigneJour extends StatelessWidget {
  const _LigneJour({
    required this.date,
    required this.kcal,
    required this.objectif,
    required this.eau,
    required this.over,
  });

  final DateTime date;
  final double kcal;
  final double objectif;
  final int eau;
  final bool over;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = objectif <= 0
        ? 0.0
        : (kcal / objectif).clamp(0, 1).toDouble();
    const jours = ['lun', 'mar', 'mer', 'jeu', 'ven', 'sam', 'dim'];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Text(
              jours[date.weekday - 1],
              style: theme.textTheme.bodySmall,
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                color: over
                    ? theme.colorScheme.error
                    : theme.colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 92,
            child: Text(
              kcal <= 0 ? '—' : '${kcal.round()} kcal',
              textAlign: TextAlign.right,
              style: theme.textTheme.bodySmall,
            ),
          ),
          SizedBox(
            width: 34,
            child: Text(
              eau <= 0 ? '' : '$eau💧',
              textAlign: TextAlign.right,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
