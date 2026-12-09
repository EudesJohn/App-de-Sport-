/// Écran « Mes vivres » : ce que j'ai à la maison.
///
/// Trois façons de saisir, dans l'ordre de simplicité :
///   1. sélection rapide dans une grille d'aliments courants ;
///   2. recherche tolérante aux fautes (même moteur que la recherche d'aliments) ;
///   3. saisie libre : « poisson séché du marché ».
/// La dictée et la photo d'ingrédients arrivent avec le module photo (étape 5).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/catalogue_loader.dart';
import '../../domain/models/food.dart';
import '../../domain/nutrition/portions_africaines.dart';
import '../../domain/pantry/pantry_item.dart';
import '../shopping/shopping_list_screen.dart';
import 'pantry_providers.dart';
import 'pantry_results_screen.dart';

class PantryScreen extends ConsumerStatefulWidget {
  const PantryScreen({super.key});

  @override
  ConsumerState<PantryScreen> createState() => _PantryScreenState();
}

class _PantryScreenState extends ConsumerState<PantryScreen> {
  final _recherche = TextEditingController();
  String _requete = '';

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  IconData _icone(FoodCategory categorie) => switch (categorie) {
    FoodCategory.cerealesTubercules => Icons.rice_bowl,
    FoodCategory.legumineuses => Icons.grain,
    FoodCategory.legumesFeuilles => Icons.eco,
    FoodCategory.viandes => Icons.set_meal,
    FoodCategory.poissons => Icons.phishing,
    FoodCategory.oeufs => Icons.egg,
    FoodCategory.huiles => Icons.water_drop,
    FoodCategory.sauces => Icons.soup_kitchen,
    FoodCategory.fruits => Icons.apple,
    FoodCategory.boissons => Icons.local_drink,
    FoodCategory.sucres => Icons.cake,
    FoodCategory.platsComposes => Icons.restaurant,
  };

  @override
  Widget build(BuildContext context) {
    final catalogue = ref.watch(catalogueProvider);
    final vivres = ref.watch(gardeMangerProvider);
    final suggestions = ref.watch(suggestionsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mes vivres'),
        actions: [
          IconButton(
            tooltip: 'Liste de courses',
            icon: const Icon(Icons.shopping_basket_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ShoppingListScreen()),
            ),
          ),
        ],
      ),
      body: catalogue.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (erreur, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Impossible de charger la base locale : $erreur'),
          ),
        ),
        data: (local) => _contenu(context, local, vivres, suggestions),
      ),
    );
  }

  Widget _contenu(
    BuildContext context,
    CatalogueLocal local,
    List<PantryItem> vivres,
    AsyncValue<List<dynamic>> suggestions,
  ) {
    final resultats = _requete.isEmpty
        ? const <Food>[]
        : local.catalog.search(_requete, limit: 8);
    final courants = [
      for (final id in alimentsCourants)
        if (local.foodsById[id] != null) local.foodsById[id]!,
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: TextField(
            controller: _recherche,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              hintText: 'Chercher un aliment (riz, ignam, tomate…)',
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
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onChanged: (valeur) => setState(() => _requete = valeur.trim()),
            onSubmitted: (valeur) {
              if (valeur.trim().isEmpty) return;
              // Entrée sans résultat : on propose d'ajouter la saisie libre.
              if (local.catalog.search(valeur, limit: 1).isEmpty) {
                ref.read(gardeMangerProvider.notifier).ajouterParNom(valeur);
                _recherche.clear();
                setState(() => _requete = '');
              }
            },
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              if (_requete.isNotEmpty) ...[
                if (resultats.isEmpty)
                  ListTile(
                    leading: const Icon(Icons.add_circle_outline),
                    title: Text('Ajouter « $_requete »'),
                    subtitle: const Text(
                      'Saisie libre, sans valeurs nutritionnelles',
                    ),
                    onTap: () {
                      ref
                          .read(gardeMangerProvider.notifier)
                          .ajouterParNom(_requete);
                      _recherche.clear();
                      setState(() => _requete = '');
                    },
                  )
                else
                  for (final aliment in resultats)
                    ListTile(
                      leading: Icon(_icone(aliment.category)),
                      title: Text(aliment.name),
                      subtitle: Text(
                        '≈ ${aliment.kcalFor(portionCourante(aliment).grams).round()} '
                        'kcal par ${portionCourante(aliment).label.toLowerCase()}',
                      ),
                      trailing: const Icon(Icons.add),
                      onTap: () => ref
                          .read(gardeMangerProvider.notifier)
                          .ajouter(aliment),
                    ),
                const Divider(height: 1),
              ],
              if (_requete.isEmpty) ...[
                const _SectionTitre('Sélection rapide'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final aliment in courants)
                        FilterChip(
                          avatar: Icon(_icone(aliment.category), size: 18),
                          label: Text(aliment.name),
                          selected: vivres.any((v) => v.foodId == aliment.id),
                          onSelected: (_) => ref
                              .read(gardeMangerProvider.notifier)
                              .ajouter(aliment),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
              _SectionTitre('Mon garde-manger (${vivres.length})'),
              if (vivres.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Text(
                    'Ajoute ce que tu as chez toi : riz, tomates, œufs… '
                    'L\'application te dira quoi cuisiner.',
                  ),
                )
              else ...[
                for (final vivre in vivres)
                  ListTile(
                    leading: Icon(
                      vivre.prioritaire ? Icons.priority_high : Icons.kitchen,
                      color: vivre.prioritaire
                          ? Theme.of(context).colorScheme.error
                          : null,
                    ),
                    title: Text(vivre.nom),
                    subtitle: Text(
                      vivre.aSaisirUneQuantite
                          ? vivre.affichageQuantite
                          : 'quantité non précisée',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'À utiliser en premier',
                          icon: Icon(
                            vivre.prioritaire ? Icons.star : Icons.star_border,
                          ),
                          onPressed: () => ref
                              .read(gardeMangerProvider.notifier)
                              .basculerPrioritaire(vivre.id),
                        ),
                        IconButton(
                          tooltip: 'Retirer',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => ref
                              .read(gardeMangerProvider.notifier)
                              .retirer(vivre.id),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
        SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              icon: const Icon(Icons.restaurant_menu),
              label: Text(
                vivres.isEmpty
                    ? 'Ajoute au moins un vivre'
                    : 'Voir les plats possibles',
              ),
              onPressed: vivres.isEmpty
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const PantryResultsScreen(),
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionTitre extends StatelessWidget {
  const _SectionTitre(this.texte);

  final String texte;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
    child: Text(texte, style: Theme.of(context).textTheme.titleSmall),
  );
}
