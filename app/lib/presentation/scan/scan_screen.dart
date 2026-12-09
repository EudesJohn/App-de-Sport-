/// Scan photo d'une assiette (étape 5) : l'IA ne donne que les aliments et les
/// portions, les calories sont calculées avec la base locale.
///
/// L'écran propose toujours une porte de sortie : choisir le plat dans la liste
/// locale quand l'analyse est indisponible ou le quota atteint.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../domain/models/food.dart';
import '../../domain/models/journal.dart';
import '../../domain/nutrition/nutrition_totals.dart';
import '../../domain/nutrition/portions_africaines.dart';
import '../../domain/scan/scan_mapper.dart';
import '../pantry/pantry_providers.dart';
import 'scan_providers.dart';

class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key});

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen> {
  MealType _type = _repasCourant();
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final etat = ref.watch(scanProvider);
    final quota = ref.watch(quotaProvider);
    final reel = ref.watch(scanReelProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Scanner mon assiette')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          if (!reel) ...[
            _Message(
              icone: Icons.science_outlined,
              texte:
                  'Mode démonstration : l\'analyse est simulée sur ce téléphone. '
                  'Avec le serveur configuré, la photo part vers l\'IA et les '
                  'calories restent calculées ici.',
              couleur: theme.colorScheme.tertiaryContainer,
            ),
            const SizedBox(height: 12),
          ],
          Card(
            color: theme.colorScheme.surfaceContainerHigh,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Prends ton assiette en photo',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'L\'IA repère les aliments et les portions. Les calories sont '
                    'ensuite calculées avec la base locale, jamais par l\'IA.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _busy || etat.enCours
                            ? null
                            : () => _prendrePhoto(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const Text('Photographier'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy || etat.enCours
                            ? null
                            : () => _prendrePhoto(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Choisir une image'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    quota.epuise
                        ? 'Analyses photo du jour épuisées.'
                        : '${quota.restantes} analyse${quota.restantes > 1 ? 's' : ''} '
                              'photo restante${quota.restantes > 1 ? 's' : ''} aujourd\'hui.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          if (etat.enCours) ...[
            const SizedBox(height: 24),
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 8),
            Center(
              child: Text(
                'Analyse de l\'assiette…',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
          if (etat.erreur != null) ...[
            const SizedBox(height: 12),
            _Message(
              icone: Icons.cloud_off,
              texte: etat.erreur!,
              couleur: theme.colorScheme.errorContainer,
            ),
          ],
          if (etat.quotaMessage != null) ...[
            const SizedBox(height: 12),
            _Message(icone: Icons.hourglass_bottom, texte: etat.quotaMessage!),
          ],
          if (etat.aResultat) ...[
            const SizedBox(height: 16),
            _Resultat(
              resultat: etat.resultat!,
              type: _type,
              onType: (type) => setState(() => _type = type),
              onGrammes: (index, grammes) => ref
                  .read(scanProvider.notifier)
                  .corrigerGrammes(index, grammes),
              onRetirer: (index) =>
                  ref.read(scanProvider.notifier).retirerLigne(index),
              onChoisirAliment: _choisirAliment,
              onAjouter: _ajouterAuJournal,
            ),
          ],
          const SizedBox(height: 24),
          TextButton.icon(
            onPressed: _choisirPlatDansListe,
            icon: const Icon(Icons.list_alt),
            label: const Text('Choisir mon plat dans la liste locale'),
          ),
        ],
      ),
    );
  }

  Future<void> _prendrePhoto(ImageSource source) async {
    setState(() => _busy = true);
    try {
      final fichier = await ImagePicker().pickImage(
        source: source,
        imageQuality: 70,
        maxWidth: 1200,
      );
      if (fichier == null) return;
      final octets = await fichier.readAsBytes();
      await ref.read(scanProvider.notifier).analyser(octets);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Impossible de lire cette image. Réessaie ou choisis un plat dans la liste.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _choisirAliment(int index) async {
    final aliment = await showModalBottomSheet<Food>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _RechercheAliment(),
    );
    if (aliment == null || !mounted) return;
    ref.read(scanProvider.notifier).definirAliment(index, aliment);
  }

  void _ajouterAuJournal() {
    final resultat = ref.read(scanProvider).resultat;
    if (resultat == null) return;
    final lignes = [
      for (final ligne in resultat.lignes)
        if (ligne.reconnue) ligne.toJournalLine(),
    ];
    if (lignes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Aucun aliment reconnu : choisis un plat dans la liste.',
          ),
        ),
      );
      return;
    }
    ref
        .read(journalProvider.notifier)
        .ajouterRepas(type: _type, lignes: lignes, source: MealSource.photo);
    final total = resultat.totals.kcal.round();
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Repas ajouté ($total kcal, fourchette ${resultat.fourchetteText}).',
        ),
      ),
    );
  }

  Future<void> _choisirPlatDansListe() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const _PlatsLocauxScreen()));
  }
}

/// Feuille « mode léger » : les plats composés de la base, sans photo.
class _PlatsLocauxScreen extends ConsumerWidget {
  const _PlatsLocauxScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalogue = ref.watch(catalogueProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Choisir un plat')),
      body: catalogue.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (erreur, _) =>
            Center(child: Text('Base locale indisponible : $erreur')),
        data: (local) {
          final plats = platsProbables(local.catalog, limit: 60);
          return ListView.separated(
            itemCount: plats.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final plat = plats[index];
              return ListTile(
                title: Text(plat.name),
                subtitle: Text(
                  '≈ ${plat.kcalFor(portionCourante(plat).grams).round()} kcal '
                  'par ${portionCourante(plat).label.toLowerCase()}',
                ),
                trailing: const Icon(Icons.add),
                onTap: () async {
                  final grammes = plat.measures.isEmpty
                      ? 250.0
                      : plat.measures.first.grams;
                  ref
                      .read(journalProvider.notifier)
                      .ajouterLigne(
                        type: _repasCourant(),
                        source: MealSource.lightMode,
                        ligne: JournalLine(
                          foodId: plat.id,
                          foodName: plat.name,
                          grams: grammes,
                          totals: PortionCalculator.totalsForGrams(
                            plat,
                            grammes,
                          ),
                          portionLabel:
                              '1 ${portionCourante(plat).label.toLowerCase()}',
                        ),
                      );
                  Navigator.of(context).pop();
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _Resultat extends StatelessWidget {
  const _Resultat({
    required this.resultat,
    required this.type,
    required this.onType,
    required this.onGrammes,
    required this.onRetirer,
    required this.onChoisirAliment,
    required this.onAjouter,
  });

  final ScanResultat resultat;
  final MealType type;
  final ValueChanged<MealType> onType;
  final void Function(int index, double grammes) onGrammes;
  final ValueChanged<int> onRetirer;
  final ValueChanged<int> onChoisirAliment;
  final VoidCallback onAjouter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final faible = resultat.confiance < 0.6;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          resultat.analyse.plat ?? 'Assiette détectée',
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        Text(
          '${resultat.totals.kcal.round()} kcal · fourchette ${resultat.fourchetteText}',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          resultat.analyse.depuisCache
              ? 'Résultat déjà connu : aucune analyse consommée.'
              : 'Analyse consommée. Vérifie les portions avant d\'ajouter.',
          style: theme.textTheme.bodySmall,
        ),
        if (faible) ...[
          const SizedBox(height: 8),
          _Message(
            icone: Icons.help_outline,
            texte:
                'Confiance faible : la fourchette est élargie. Corrige les '
                'portions ou retire ce qui n\'est pas dans l\'assiette.',
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final unType in MealType.values)
              ChoiceChip(
                label: Text(unType.label),
                selected: type == unType,
                onSelected: (_) => onType(unType),
              ),
          ],
        ),
        const SizedBox(height: 8),
        for (var index = 0; index < resultat.lignes.length; index++)
          _LigneDetecteeCard(
            ligne: resultat.lignes[index],
            onGrammes: (grammes) => onGrammes(index, grammes),
            onRetirer: () => onRetirer(index),
            onChoisir: () => onChoisirAliment(index),
          ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: resultat.hasLignes ? onAjouter : null,
          icon: const Icon(Icons.check),
          label: Text('Ajouter au ${type.label.toLowerCase()}'),
        ),
      ],
    );
  }
}

class _LigneDetecteeCard extends StatelessWidget {
  const _LigneDetecteeCard({
    required this.ligne,
    required this.onGrammes,
    required this.onRetirer,
    required this.onChoisir,
  });

  final LigneDetectee ligne;
  final ValueChanged<double> onGrammes;
  final VoidCallback onRetirer;
  final VoidCallback onChoisir;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!ligne.reconnue) {
      return Card(
        margin: const EdgeInsets.only(top: 8),
        color: theme.colorScheme.errorContainer,
        child: ListTile(
          title: Text(ligne.item.nom),
          subtitle: const Text('Aliment absent de la base locale'),
          trailing: TextButton(
            onPressed: onChoisir,
            child: const Text('Choisir'),
          ),
        ),
      );
    }

    // Une portion = une unité (louche, bol, morceau…) : le curseur compte des
    // portions, jamais des grammes.
    final parUnite = portionEnGrammes(
      aliment: ligne.aliment,
      quantite: 1,
      unite: ligne.item.unite,
    );
    final portions = parUnite <= 0
        ? 1.0
        : (ligne.grams / parUnite).clamp(0.5, 8.0).toDouble();
    final nomUnite = (ligne.mesureLabel ?? ligne.item.unite).toLowerCase();

    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ligne.aliment!.name,
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        '${textePortion(portions, nomUnite)} · '
                        '${ligne.totals.kcal.round()} kcal',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Retirer',
                  icon: const Icon(Icons.close),
                  onPressed: onRetirer,
                ),
              ],
            ),
            Slider(
              value: portions,
              min: 0.5,
              max: 8,
              divisions: 15,
              label: textePortion(portions, nomUnite),
              onChanged: (valeur) => onGrammes(parUnite * valeur),
            ),
          ],
        ),
      ),
    );
  }
}

class _RechercheAliment extends ConsumerStatefulWidget {
  const _RechercheAliment();

  @override
  ConsumerState<_RechercheAliment> createState() => _RechercheAlimentState();
}

class _RechercheAlimentState extends ConsumerState<_RechercheAliment> {
  final _champ = TextEditingController();
  String _requete = '';

  @override
  void dispose() {
    _champ.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final catalogue = ref.watch(catalogueProvider).valueOrNull;
    final resultats = _requete.isEmpty || catalogue == null
        ? const <Food>[]
        : catalogue.catalog.search(_requete, limit: 20);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: _champ,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Chercher un aliment local',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                ),
                onChanged: (valeur) => setState(() => _requete = valeur.trim()),
              ),
            ),
            Expanded(
              child: resultats.isEmpty
                  ? Center(
                      child: Text(
                        _requete.isEmpty
                            ? 'Tape le nom de l\'aliment.'
                            : 'Aucun aliment trouvé.',
                      ),
                    )
                  : ListView.builder(
                      itemCount: resultats.length,
                      itemBuilder: (context, index) {
                        final aliment = resultats[index];
                        return ListTile(
                          title: Text(aliment.name),
                          subtitle: Text(
                            '≈ ${aliment.kcalFor(portionCourante(aliment).grams).round()} '
                            'kcal par ${portionCourante(aliment).label.toLowerCase()}',
                          ),
                          onTap: () => Navigator.of(context).pop(aliment),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icone, required this.texte, this.couleur});

  final IconData icone;
  final String texte;
  final Color? couleur;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: couleur ?? theme.colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icone, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(texte, style: theme.textTheme.bodySmall)),
          ],
        ),
      ),
    );
  }
}

MealType _repasCourant() {
  final heure = DateTime.now().hour;
  if (heure < 11) return MealType.breakfast;
  if (heure < 15) return MealType.lunch;
  if (heure < 21) return MealType.dinner;
  return MealType.snack;
}
