/// Fiche recette : ingrédients en cuillères et bols, étapes, calories par part
/// calculées par la base, et les trois actions du parcours.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/memory/memoire_locale.dart';
import '../../domain/models/food.dart';
import '../../domain/models/journal.dart';
import '../../domain/models/recipe.dart';
import '../../domain/pantry/pantry_item.dart';
import '../../domain/pantry/recipe_matcher.dart';
import 'pantry_providers.dart';

class RecipeDetailScreen extends ConsumerWidget {
  const RecipeDetailScreen({super.key, required this.suggestion});

  final RecipeSuggestion suggestion;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalogue = ref.watch(catalogueProvider);
    final theme = Theme.of(context);

    return catalogue.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (erreur, _) =>
          Scaffold(body: Center(child: Text('Erreur : $erreur'))),
      data: (local) {
        const calculateur = RecipeCalculator();
        final calcul = calculateur.calculate(
          recipe: suggestion.recipe,
          foodsById: local.foodsById,
        );
        final match = suggestion.match;

        return Scaffold(
          appBar: AppBar(
            title: Text(suggestion.recipe.name),
            actions: [
              IconButton(
                tooltip:
                    ref.watch(favorisProvider).contains(suggestion.recipe.id)
                    ? 'Retirer des favoris'
                    : 'Enregistrer la recette',
                icon: Icon(
                  ref.watch(favorisProvider).contains(suggestion.recipe.id)
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                ),
                onPressed: () => ref
                    .read(favorisProvider.notifier)
                    .basculer(suggestion.recipe.id),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // --- En-tête : calories et portion -----------------------------
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${suggestion.kcalParPart.round()} kcal par part',
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${suggestion.recipe.servings} parts · '
                        '${suggestion.recipe.cookMinutes} min · '
                        '${suggestion.recipe.portionLabel}',
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Calories calculées à partir des quantités et de la base '
                        'd\'aliments, pas estimées.',
                        style: theme.textTheme.bodySmall,
                      ),
                      if (suggestion.recipe.description.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(suggestion.recipe.description),
                      ],
                      const SizedBox(height: 8),
                      Chip(
                        avatar: Icon(
                          match.aTout
                              ? Icons.check_circle
                              : Icons.shopping_basket,
                          size: 18,
                        ),
                        label: Text(suggestion.badge),
                      ),
                      const SizedBox(height: 8),
                      Text(suggestion.fit.message),
                    ],
                  ),
                ),
              ),

              // --- Ingrédients ----------------------------------------------
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 20, 4, 6),
                child: Text('Ingrédients', style: theme.textTheme.titleMedium),
              ),
              for (final check in match.checks)
                _LigneIngredient(
                  check: check,
                  nom:
                      local.foodsById[check.ingredient.foodId]?.name ??
                      check.ingredient.foodId,
                  quantite: check.ingredient.quantity,
                  unite: uniteLabel(check.ingredient.measureLabel),
                ),
              if (match.substitutionsPossibles.isNotEmpty) ...[
                const SizedBox(height: 8),
                Card(
                  color: theme.colorScheme.secondaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Substitutions possibles',
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        for (final ligne in match.substitutionsPossibles)
                          Text('• $ligne', style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                ),
              ],

              // --- Étapes ---------------------------------------------------
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 20, 4, 6),
                child: Text('Préparation', style: theme.textTheme.titleMedium),
              ),
              for (var i = 0; i < suggestion.recipe.steps.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 12,
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(suggestion.recipe.steps[i])),
                    ],
                  ),
                ),

              // --- Actions --------------------------------------------------
              const SizedBox(height: 24),
              FilledButton.icon(
                icon: const Icon(Icons.restaurant),
                label: Text(
                  'Je cuisine ça (${suggestion.fit.kcalPortion.round()} kcal)',
                ),
                onPressed: () => _ajouterAuJournal(context, ref, calcul),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.add_shopping_cart),
                label: Text(
                  match.manquants.isEmpty
                      ? 'Tout est dans mes vivres'
                      : 'Ajouter les ${match.manquants.length} manquants '
                            'à la liste de courses',
                ),
                onPressed: match.manquants.isEmpty
                    ? null
                    : () => _ajouterAuxCourses(context, ref),
              ),
              if (suggestion.recetteLegere != null) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.eco),
                  label: Text(
                    'Version plus légère '
                    '(-${suggestion.economieKcal.round()} kcal)',
                  ),
                  onPressed: () => _ouvrirVersionLegere(context, ref),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                'Total de la recette : ${calcul.total.kcal.round()} kcal '
                'pour ${calcul.servings} parts.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        );
      },
    );
  }

  void _ajouterAuJournal(
    BuildContext context,
    WidgetRef ref,
    RecipeCalculation calcul,
  ) {
    final fit = suggestion.fit;
    final facteur = fit.facteurPortion;
    final totalGrams = calcul.ingredients.fold(0.0, (sum, i) => sum + i.grams);
    final gramsParPart = calcul.servings > 0
        ? totalGrams / calcul.servings * facteur
        : totalGrams * facteur;

    ref
        .read(journalProvider.notifier)
        .ajouterRecette(
          recetteId: suggestion.recipe.id,
          nom: suggestion.recipe.name,
          totalsParPart: calcul.perServing.scaled(facteur),
          gramsParPart: gramsParPart,
          type: _typeRepasCourant(),
        );
    final messager = ScaffoldMessenger.of(context);
    messager.showSnackBar(
      SnackBar(
        content: Text(
          'Ajouté au journal : ${suggestion.recipe.name} '
          '(${fit.kcalPortion.round()} kcal).',
        ),
      ),
    );
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _ajouterAuxCourses(BuildContext context, WidgetRef ref) {
    final lignes = [
      for (final manquant in suggestion.match.manquants)
        LigneCourses(
          alimentId: manquant.ingredient.foodId,
          nom: manquant.nom,
          quantite: manquant.ingredient.quantity,
          unite: uniteLabel(manquant.ingredient.measureLabel),
        ),
    ];
    final ajouts = ref.read(listeCoursesProvider.notifier).ajouter(lignes);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ajouts == 0
              ? 'Ces ingrédients sont déjà dans la liste.'
              : '$ajouts ingrédient(s) ajouté(s) à la liste de courses.',
        ),
      ),
    );
  }

  void _ouvrirVersionLegere(BuildContext context, WidgetRef ref) {
    final legere = suggestion.recetteLegere!;
    final toutes = ref.read(suggestionsProvider).valueOrNull ?? const [];
    RecipeSuggestion? cible;
    for (final s in toutes) {
      if (s.recipe.id == legere.id) {
        cible = s;
        break;
      }
    }
    if (cible == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Version allégée indisponible pour l\'instant.'),
        ),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => RecipeDetailScreen(suggestion: cible!)),
    );
  }
}

/// Moment de la journée → type de repas proposé par défaut.
MealType _typeRepasCourant() {
  final heure = DateTime.now().hour;
  if (heure < 11) return MealType.breakfast;
  if (heure < 15) return MealType.lunch;
  if (heure < 21) return MealType.dinner;
  return MealType.snack;
}

class _LigneIngredient extends StatelessWidget {
  const _LigneIngredient({
    required this.check,
    required this.nom,
    required this.quantite,
    required this.unite,
  });

  final IngredientCheck check;
  final String nom;
  final double quantite;
  final String unite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final present = check.disponibleDirectement || check.estDeBase;

    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        present ? Icons.check_circle_outline : Icons.radio_button_unchecked,
        size: 20,
        color: present ? theme.colorScheme.primary : theme.colorScheme.outline,
      ),
      title: Text('${formatQuantity(quantite)} $unite de $nom'),
      subtitle: present
          ? (check.estDeBase ? const Text('Ingrédient de base') : null)
          : Text(
              check.substituts.isEmpty
                  ? 'Manquant'
                  : 'Manquant — remplaçable par '
                        '${check.substituts.map((f) => f.name).join(', ')}',
            ),
    );
  }
}
