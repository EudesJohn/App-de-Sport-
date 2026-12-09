/// Liste de courses alimentée par les ingrédients manquants des recettes.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/food.dart';
import '../pantry/pantry_providers.dart';

class ShoppingListScreen extends ConsumerWidget {
  const ShoppingListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lignes = ref.watch(listeCoursesProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Liste de courses'),
        actions: [
          if (lignes.isNotEmpty)
            IconButton(
              tooltip: 'Vider',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () => ref.read(listeCoursesProvider.notifier).vider(),
            ),
        ],
      ),
      body: lignes.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Ta liste est vide.\nOuvre une recette et ajoute les '
                  'ingrédients qui te manquent.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    '${lignes.where((l) => !l.coche).length} à acheter '
                    'sur ${lignes.length}',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                for (var i = 0; i < lignes.length; i++)
                  CheckboxListTile(
                    value: lignes[i].coche,
                    onChanged: (_) =>
                        ref.read(listeCoursesProvider.notifier).basculer(i),
                    title: Text(
                      lignes[i].nom,
                      style: lignes[i].coche
                          ? TextStyle(
                              decoration: TextDecoration.lineThrough,
                              color: theme.colorScheme.outline,
                            )
                          : null,
                    ),
                    subtitle: Text(
                      '${formatQuantity(lignes[i].quantite)} ${lignes[i].unite}',
                    ),
                  ),
              ],
            ),
    );
  }
}
