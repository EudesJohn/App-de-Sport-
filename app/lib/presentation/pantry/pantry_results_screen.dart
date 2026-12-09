/// Résultats : les plats réalisables avec les vivres saisis, classés et
/// filtrés par ce qu'il reste à manger aujourd'hui.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/pantry/recipe_matcher.dart';
import 'pantry_providers.dart';
import 'recipe_detail_screen.dart';

class PantryResultsScreen extends ConsumerStatefulWidget {
  const PantryResultsScreen({super.key});

  @override
  ConsumerState<PantryResultsScreen> createState() =>
      _PantryResultsScreenState();
}

class _PantryResultsScreenState extends ConsumerState<PantryResultsScreen> {
  bool _favoris = false;
  bool _rapides = false;

  @override
  Widget build(BuildContext context) {
    final suggestions = ref.watch(suggestionsProvider);
    final budget = ref.watch(budgetProvider);
    final favoris = ref.watch(favorisProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Plats possibles')),
      body: suggestions.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (erreur, _) => Center(child: Text('Erreur : $erreur')),
        data: (liste) {
          if (liste.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Aucune recette pour l\'instant. Ajoute quelques vivres '
                  '(riz, tomate, oignon, poisson…).',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          final filtrees = liste.where(
            (s) =>
                (!_favoris || favoris.contains(s.recipe.id)) &&
                (!_rapides || s.recipe.cookMinutes <= 20),
          );
          final realisables = filtrees.where(
            (s) => s.status == MatchStatus.realisable,
          );
          final presque = filtrees.where(
            (s) => s.status == MatchStatus.presque,
          );
          final autres = filtrees.where((s) => s.status == MatchStatus.non);

          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              _BandeauBudget(budget: budget),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChip(
                    avatar: const Icon(Icons.favorite_border, size: 18),
                    label: const Text('Mes favoris'),
                    selected: _favoris,
                    onSelected: (value) => setState(() => _favoris = value),
                  ),
                  FilterChip(
                    avatar: const Icon(Icons.timer_outlined, size: 18),
                    label: const Text('20 min maximum'),
                    selected: _rapides,
                    onSelected: (value) => setState(() => _rapides = value),
                  ),
                ],
              ),
              if (filtrees.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Text(
                    'Aucune recette pour ces filtres. Enregistre tes premières recettes avec le cœur.',
                    textAlign: TextAlign.center,
                  ),
                ),
              if (realisables.isNotEmpty) ...[
                _Titre('Tu as tout (${realisables.length})'),
                for (final suggestion in realisables)
                  _CartePlat(suggestion: suggestion),
              ],
              if (presque.isNotEmpty) ...[
                _Titre('Presque (${presque.length})'),
                for (final suggestion in presque)
                  _CartePlat(suggestion: suggestion),
              ],
              if (autres.isNotEmpty) ...[
                _Titre('Autres idées'),
                for (final suggestion in autres.take(10))
                  _CartePlat(suggestion: suggestion),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _BandeauBudget extends StatelessWidget {
  const _BandeauBudget({required this.budget});

  final dynamic budget;

  @override
  Widget build(BuildContext context) {
    final restant = (budget.restant as num).round();
    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const Icon(Icons.local_fire_department_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Il te reste $restant kcal aujourd\'hui. '
                'Les plats sont classés en fonction.',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Titre extends StatelessWidget {
  const _Titre(this.texte);

  final String texte;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
    child: Text(texte, style: Theme.of(context).textTheme.titleMedium),
  );
}

class _CartePlat extends StatelessWidget {
  const _CartePlat({required this.suggestion});

  final RecipeSuggestion suggestion;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tout = suggestion.match.aTout;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Row(
          children: [
            Expanded(child: Text(suggestion.recipe.name)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: tout
                    ? theme.colorScheme.primaryContainer
                    : theme.colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(suggestion.badge, style: theme.textTheme.labelSmall),
            ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              '${suggestion.kcalParPart.round()} kcal / part · '
              '${suggestion.recipe.cookMinutes} min · '
              '${suggestion.recipe.servings} parts',
            ),
            const SizedBox(height: 2),
            Text(suggestion.fit.message, style: theme.textTheme.bodySmall),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => RecipeDetailScreen(suggestion: suggestion),
          ),
        ),
      ),
    );
  }
}
