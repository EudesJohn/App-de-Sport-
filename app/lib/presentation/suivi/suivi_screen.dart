/// Suivi du jour : eau, poids et marche (F5.5, F6.x).
///
/// La marche est proposée comme complément, plafonnée à 45 minutes par jour :
/// l'application ne suggère jamais de sauter un repas.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/nutrition/hydration.dart';
import '../../domain/nutrition/walking.dart';
import 'suivi_providers.dart';

class SuiviScreen extends ConsumerStatefulWidget {
  const SuiviScreen({super.key});

  @override
  ConsumerState<SuiviScreen> createState() => _SuiviScreenState();
}

class _SuiviScreenState extends ConsumerState<SuiviScreen> {
  final _poids = TextEditingController();
  double _minutes = 20;

  @override
  void initState() {
    super.initState();
    final pesee =
        ref.read(peseeDuJourProvider) ?? ref.read(suiviProvider).dernierPoids;
    if (pesee != null) {
      _poids.text = pesee.toStringAsFixed(1).replaceAll('.', ',');
    }
  }

  @override
  void dispose() {
    _poids.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final verres = ref.watch(eauDuJourProvider);
    final objectif = ref.watch(objectifEauProvider);
    final suivi = ref.watch(suiviProvider);
    final aujourdhui = DateTime.now();
    final minutesMarche = suivi.minutesDeMarche(aujourdhui);
    final kcalMarche = suivi.kcalDeMarche(aujourdhui);
    final historique = suivi.historique.reversed.take(10).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Suivi du jour')),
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
                  Text('Eau', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    '$verres / $objectif verres · ${HydrationPlan.litresText(verres)}',
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: objectif == 0
                        ? 0
                        : (verres / objectif).clamp(0, 1).toDouble(),
                    minHeight: 8,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    HydrationPlan.message(bus: verres, objectif: objectif),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      IconButton.filledTonal(
                        tooltip: 'Retirer un verre',
                        onPressed: verres == 0
                            ? null
                            : () => ref
                                  .read(suiviProvider.notifier)
                                  .modifierEau(-1),
                        icon: const Icon(Icons.remove),
                      ),
                      const SizedBox(width: 12),
                      FilledButton.icon(
                        onPressed: () =>
                            ref.read(suiviProvider.notifier).modifierEau(1),
                        icon: const Icon(Icons.water_drop_outlined),
                        label: const Text('J\'ai bu un verre'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Poids', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    'Une pesée par jour suffit. Le poids varie naturellement : '
                    'regarde la tendance, pas le chiffre du jour.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _poids,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9.,]'),
                            ),
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Poids',
                            suffixText: 'kg',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton(
                        onPressed: _enregistrerPoids,
                        child: const Text('Enregistrer'),
                      ),
                    ],
                  ),
                  if (suivi.dernierPoids != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Dernière pesée : ${_kg(suivi.dernierPoids!)}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Marche', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    '$minutesMarche min aujourd\'hui · ${kcalMarche.round()} kcal '
                    '(plafond ${WalkCompensationCalculator.maxMinutesPerDay} min).',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Slider(
                    value: _minutes.clamp(
                      5,
                      WalkCompensationCalculator.maxMinutesPerDay.toDouble(),
                    ),
                    min: 5,
                    max: WalkCompensationCalculator.maxMinutesPerDay.toDouble(),
                    divisions: 8,
                    label: '${_minutes.round()} min',
                    onChanged: (valeur) => setState(() => _minutes = valeur),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed:
                          minutesMarche >=
                              WalkCompensationCalculator.maxMinutesPerDay
                          ? null
                          : _enregistrerMarche,
                      icon: const Icon(Icons.directions_walk),
                      label: const Text('J\'ai marché'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (historique.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('Pesées récentes', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            for (final pesee in historique)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.monitor_weight_outlined),
                title: Text(_kg(pesee.weightKg)),
                subtitle: Text(_dateCourte(pesee.date)),
              ),
          ],
        ],
      ),
    );
  }

  void _enregistrerPoids() {
    final valeur = double.tryParse(_poids.text.trim().replaceAll(',', '.'));
    if (valeur == null || valeur <= 20 || valeur >= 350) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Entre un poids réaliste en kilos (par exemple 68,5).'),
        ),
      );
      return;
    }
    ref.read(suiviProvider.notifier).enregistrerPoids(valeur);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Pesée enregistrée : ${_kg(valeur)}.')),
    );
  }

  void _enregistrerMarche() {
    final marche = ref
        .read(suiviProvider.notifier)
        .enregistrerMarche(
          minutes: _minutes.round(),
          compensation:
              ref.read(suiviProvider).minutesDeMarche(DateTime.now()) == 0,
        );
    if (marche == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Plafond de marche du jour atteint. Repose-toi, c\'est mérité.',
          ),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${marche.minutes} min de marche enregistrées '
          '(≈ ${marche.kcalBurned.round()} kcal).',
        ),
      ),
    );
  }
}

String _kg(double poids) =>
    '${poids.toStringAsFixed(1).replaceAll('.', ',')} kg';

String _dateCourte(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}';
