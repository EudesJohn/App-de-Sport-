/// Ajout d'un repas à partir de la base locale : recherche tolérante, puis
/// portion choisie en mesure usuelle (louche, bol, cuillère…), jamais à la
/// balance. Les calories viennent toujours de la base, jamais d'une estimation
/// (règle fondamentale, §1.5).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/catalogue_loader.dart';
import '../../domain/models/food.dart';
import '../../domain/models/journal.dart';
import '../../domain/nutrition/nutrition_totals.dart';
import '../../domain/nutrition/portions_africaines.dart';
import '../pantry/pantry_providers.dart';

class AjoutRepasScreen extends ConsumerStatefulWidget {
  const AjoutRepasScreen({super.key});

  @override
  ConsumerState<AjoutRepasScreen> createState() => _AjoutRepasScreenState();
}

class _AjoutRepasScreenState extends ConsumerState<AjoutRepasScreen> {
  final _recherche = TextEditingController();
  String _requete = '';
  MealType _type = _repasCourant();

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final catalogue = ref.watch(catalogueProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Ajouter un repas')),
      body: catalogue.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (erreur, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Impossible de charger la base locale : $erreur'),
          ),
        ),
        data: (local) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final type in MealType.values)
                    ChoiceChip(
                      label: Text(type.label),
                      selected: _type == type,
                      onSelected: (_) => setState(() => _type = type),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: _recherche,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Chercher un aliment (riz, atassi, tomate…)',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _requete.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _recherche.clear();
                            setState(() => _requete = '');
                          },
                        ),
                  border: const OutlineInputBorder(),
                ),
                onChanged: (valeur) => setState(() => _requete = valeur.trim()),
              ),
            ),
            Expanded(
              child: Builder(
                builder: (context) {
                  final aliments = _requete.isEmpty
                      ? [
                          for (final id in alimentsCourants)
                            if (local.foodsById[id] != null)
                              local.foodsById[id]!,
                        ]
                      : local.catalog.search(_requete, limit: 30);

                  if (aliments.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Aucun aliment trouvé. Essaie un autre nom : riz, '
                        'igname, haricot, poisson…',
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: aliments.length,
                    itemBuilder: (context, index) {
                      final aliment = aliments[index];
                      return ListTile(
                        title: Text(aliment.name),
                        subtitle: Text(
                          '≈ ${aliment.kcalFor(portionCourante(aliment).grams).round()} '
                          'kcal par ${portionCourante(aliment).label.toLowerCase()} · '
                          '${aliment.category.label}',
                        ),
                        trailing: const Icon(Icons.add),
                        onTap: () => _choisirPortion(aliment),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _choisirPortion(Food aliment) async {
    final portion = await showModalBottomSheet<PortionChoisie>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (_) => _PortionSheet(aliment: aliment),
    );
    if (portion == null || !mounted) return;

    ref
        .read(journalProvider.notifier)
        .ajouterLigne(
          type: _type,
          source: MealSource.lightMode,
          ligne: JournalLine(
            foodId: aliment.id,
            foodName: aliment.name,
            grams: portion.grams,
            totals: portion.totals,
            measureLabel: portion.measureLabel,
            measureQuantity: portion.measureQuantity,
          ),
        );

    final messager = ScaffoldMessenger.of(context);
    final navigateur = Navigator.of(context);
    messager.showSnackBar(
      SnackBar(
        content: Text(
          '${aliment.name} ajouté au ${_type.label.toLowerCase()} '
          '(${portion.totals.kcal.round()} kcal).',
        ),
      ),
    );
    navigateur.pop();
  }
}

/// Portion retenue dans la feuille de sélection.
class PortionChoisie {
  const PortionChoisie({
    required this.grams,
    required this.totals,
    this.measureLabel,
    this.measureQuantity = 0,
  });

  final double grams;
  final NutritionTotals totals;
  final String? measureLabel;
  final double measureQuantity;
}

class _PortionSheet extends StatefulWidget {
  const _PortionSheet({required this.aliment});

  final Food aliment;

  @override
  State<_PortionSheet> createState() => _PortionSheetState();
}

class _PortionSheetState extends State<_PortionSheet> {
  late PortionUsuelle _portion;
  double _quantite = 1;

  @override
  void initState() {
    super.initState();
    _portion = portionsPour(widget.aliment).first;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final aliment = widget.aliment;
    final portions = portionsPour(aliment);
    final grammes = _portion.grammesPour(_quantite);
    final kcal = aliment.kcalFor(grammes).round();

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(aliment.name, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(
              'Comment tu le sers d\'habitude ?',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final portion in portions)
                  ChoiceChip(
                    label: Text(portion.label),
                    selected: portion.unite == _portion.unite,
                    onSelected: (_) => setState(() => _portion = portion),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  IconButton.filledTonal(
                    tooltip: 'Moins',
                    onPressed: _quantite <= 0.5
                        ? null
                        : () => setState(() => _quantite -= 0.5),
                    icon: const Icon(Icons.remove),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          textePortion(_quantite, _portion.label),
                          style: theme.textTheme.titleMedium,
                        ),
                        Text('≈ $kcal kcal', style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  IconButton.filled(
                    tooltip: 'Plus',
                    onPressed: _quantite >= 10
                        ? null
                        : () => setState(() => _quantite += 0.5),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.check),
                label: const Text('Ajouter au repas'),
                onPressed: () => Navigator.of(context).pop(
                  PortionChoisie(
                    grams: grammes,
                    totals: PortionCalculator.totalsForGrams(aliment, grammes),
                    measureLabel: _portion.label,
                    measureQuantity: _quantite,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                'Pas de balance : une louche, un bol, une cuillère suffisent.',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Moment de la journée → type de repas proposé par défaut.
MealType _repasCourant() {
  final heure = DateTime.now().hour;
  if (heure < 11) return MealType.breakfast;
  if (heure < 15) return MealType.lunch;
  if (heure < 21) return MealType.dinner;
  return MealType.snack;
}
