/// Écran « Offres » : comparaison des plans, prix en FCFA, bascule mensuel/annuel.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/payments/paiement_api.dart';
import '../../domain/payments/abonnement.dart';
import 'abonnement_providers.dart';
import 'moyen_paiement_screen.dart';

class OffresScreen extends ConsumerStatefulWidget {
  const OffresScreen({super.key});

  @override
  ConsumerState<OffresScreen> createState() => _OffresScreenState();
}

class _OffresScreenState extends ConsumerState<OffresScreen> {
  bool _annuel = false;
  bool _essaiEnCours = false;

  @override
  Widget build(BuildContext context) {
    final offres = ref.watch(offresProvider);
    final essaiUtilise = ref.watch(essaiUtiliseProvider);
    final planCourant = ref.watch(planCourantProvider);
    final theme = Theme.of(context);
    final limites = ref.watch(limitesPlansProvider).valueOrNull ?? const {};

    final etat = ref.watch(catalogueOffresProvider);
    final ids = offres.map((offre) => offre.id).toSet();
    if (!ids.containsAll({
      'gratuit',
      'premium_mensuel',
      'premium_annuel',
      'premium_plus_mensuel',
      'premium_plus_annuel',
    })) {
      return Scaffold(
        appBar: AppBar(title: const Text('Offres')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.workspace_premium_outlined, size: 54),
                const SizedBox(height: 16),
                Text(
                  etat.isLoading
                      ? 'Chargement des offres…'
                      : 'Les offres arrivent bientôt',
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Les prix et les achats sont disponibles uniquement avec une connexion au catalogue sécurisé NutriSnap.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: () => ref.invalidate(catalogueOffresProvider),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Actualiser'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final parId = {for (final offre in offres) offre.id: offre};
    final premium = _annuel
        ? parId['premium_annuel'] ?? parId['premium_mensuel']!
        : parId['premium_mensuel']!;
    final premiumPlus = _annuel
        ? parId['premium_plus_annuel'] ?? parId['premium_plus_mensuel']!
        : parId['premium_plus_mensuel']!;
    final mensuelPremium = parId['premium_mensuel']!;
    final annuelPremium = parId['premium_annuel']!;
    final economie = EconomieAnnuelle(
      mensuel: mensuelPremium,
      annuel: annuelPremium,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Offres')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: theme.colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(26),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.spa_outlined,
                  color: theme.colorScheme.onSecondaryContainer,
                  size: 30,
                ),
                const SizedBox(height: 14),
                Text(
                  'Bien manger.\nPlus simplement.',
                  style: theme.textTheme.headlineMedium,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Choisis le soutien qui te ressemble. Retrouve tes plats locaux, tes idées repas et tes repères au même endroit.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          // Bascule mensuel / annuel
          Center(
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Mensuel')),
                ButtonSegment(value: true, label: Text('Annuel')),
              ],
              selected: {_annuel},
              onSelectionChanged: (valeur) =>
                  setState(() => _annuel = valeur.first),
            ),
          ),
          if (_annuel)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Center(
                child: Chip(
                  avatar: const Icon(Icons.savings_outlined, size: 18),
                  label: Text(economie.libelle),
                ),
              ),
            ),
          const SizedBox(height: 16),

          _CarteOffre(
            titre: parId['gratuit']!.nom,
            prix: '${parId['gratuit']!.prixFcfa} FCFA',
            details: _droitsAffiches(limites['gratuit']),
            actuel: planCourant == 'gratuit',
            onChoisir: null,
          ),
          const SizedBox(height: 12),
          _CarteOffre(
            titre: premium.nom,
            prix: _prix(premium, annuel: _annuel),
            details: _droitsAffiches(limites[premium.id]),
            actuel: planCourant == premium.id,
            misEnAvant: true,
            onChoisir: () => _ouvrirPaiement(premium),
          ),
          const SizedBox(height: 12),
          _CarteOffre(
            titre: premiumPlus.nom,
            prix: _prix(premiumPlus, annuel: _annuel),
            details: _droitsAffiches(limites[premiumPlus.id]),
            actuel: planCourant == premiumPlus.id,
            onChoisir: () => _ouvrirPaiement(premiumPlus),
          ),

          const SizedBox(height: 20),
          if (!essaiUtilise)
            OutlinedButton.icon(
              icon: const Icon(Icons.card_giftcard),
              label: Text(
                _essaiEnCours
                    ? 'Activation…'
                    : 'Essayer Premium 7 jours gratuitement',
              ),
              onPressed: _essaiEnCours ? null : _demarrerEssai,
            ),
          if (essaiUtilise)
            Text(
              'Tu as déjà utilisé ton essai gratuit.',
              style: theme.textTheme.bodySmall,
            ),

          const SizedBox(height: 8),
          if (parId['pack_scans_50'] != null)
            TextButton(
              onPressed: () => _ouvrirPaiement(parId['pack_scans_50']!),
              child: Text(
                'Acheter un pack de ${parId['pack_scans_50']!.creditsScans} scans (${parId['pack_scans_50']!.prixFcfa} FCFA)',
              ),
            ),
          if (parId['pass_semaine'] != null)
            TextButton(
              onPressed: () => _ouvrirPaiement(parId['pass_semaine']!),
              child: Text(
                'Pass semaine : Premium ${parId['pass_semaine']!.dureeJours} jours (${parId['pass_semaine']!.prixFcfa} FCFA)',
              ),
            ),

          const SizedBox(height: 16),
          Text(
            'Paiement par Mobile Money (MTN, Moov) ou carte bancaire, via GeniusPay. '
            'Les prix sont en FCFA, sans frais cachés.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            children: [
              TextButton(
                onPressed: () => _conditions(context),
                child: const Text('Conditions d\'utilisation'),
              ),
              TextButton(
                onPressed: () => _conditions(context),
                child: const Text('Remboursement et confidentialité'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _prix(Offre offre, {required bool annuel}) {
    if (offre.prixFcfa == 0) return '0 FCFA';
    return annuel && offre.dureeJours > 31
        ? '${offre.prixFcfa} FCFA/an\n≈ ${(offre.prixFcfa / 12).round()} FCFA/mois'
        : '${offre.prixFcfa} FCFA/mois';
  }

  List<String> _droitsAffiches(Map<String, num?>? droits) {
    if (droits == null || droits.isEmpty) return const [];
    const labels = <String, String>{
      'scan_photo': 'scans photo',
      'recette_consultee': 'recettes',
      'recherche_vivres': 'recherches « mes vivres »',
      'recette_ia': 'recettes IA',
      'liste_courses': 'Liste de courses',
      'version_allegee': 'Versions allégées',
      'bilan_hebdo': 'Bilan hebdomadaire',
      'suivi_nutriments': 'Suivi des nutriments',
      'plan_repas_7j': 'Plans de repas sur 7 jours',
      'profil_famille': 'profils famille',
    };
    final result = <String>[];
    for (final entry in droits.entries) {
      final valeur = entry.value;
      if (valeur == null &&
          (entry.key == 'recette_consultee' ||
              entry.key == 'scan_photo' ||
              entry.key == 'recherche_vivres')) {
        result.add(switch (entry.key) {
          'recette_consultee' => 'Toutes les recettes',
          'scan_photo' => 'Scans photo illimités (usage raisonnable)',
          _ => '« Mes vivres » illimité',
        });
        continue;
      }
      if (valeur == null || valeur <= 0) continue;
      final libelle = labels[entry.key];
      if (libelle == null) continue;
      if (entry.key == 'profil_famille' && valeur > 1) {
        result.add('${valeur.toInt()} profils famille');
      } else {
        final periode =
            entry.key == 'recette_consultee' || entry.key == 'profil_famille'
            ? ''
            : entry.key == 'liste_courses' ||
                  entry.key == 'version_allegee' ||
                  entry.key == 'bilan_hebdo' ||
                  entry.key == 'suivi_nutriments' ||
                  entry.key == 'plan_repas_7j'
            ? ''
            : '/jour';
        final quantite =
            entry.key == 'liste_courses' ||
                entry.key == 'version_allegee' ||
                entry.key == 'bilan_hebdo' ||
                entry.key == 'suivi_nutriments' ||
                entry.key == 'plan_repas_7j'
            ? ''
            : '${valeur.toInt()} ';
        result.add('$quantite$libelle$periode');
      }
    }
    return result;
  }

  void _ouvrirPaiement(Offre offre) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => MoyenPaiementScreen(offre: offre)),
    );
  }

  Future<void> _demarrerEssai() async {
    setState(() => _essaiEnCours = true);
    try {
      final fin = await ref.read(paiementApiProvider).demarrerEssai();
      if (!mounted) return;
      ref.read(essaiUtiliseProvider.notifier).marquerUtilise();
      ref
          .read(abonnementProvider.notifier)
          .activer(plan: 'essai_premium', fin: fin);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Essai Premium activé pendant 7 jours. Bon appétit !'),
        ),
      );
    } on PaiementException catch (erreur) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(erreur.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Essai indisponible pour le moment. Réessaie.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _essaiEnCours = false);
    }
  }

  void _conditions(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Conditions et remboursement'),
        content: const SingleChildScrollView(
          child: Text(
            'NutriSnap donne des repères nutritionnels et ne remplace pas un '
            'avis médical. Les prix sont affichés en FCFA avant tout paiement.\n\n'
            'Remboursement : un paiement abouti mais non activé est remboursé '
            'sur demande au support, sous 7 jours ouvrés.\n\n'
            'Confidentialité : seuls l\'identifiant de paiement, le montant et '
            'un numéro Mobile Money masqué sont conservés. Aucune donnée '
            'bancaire ne passe par NutriSnap.\n\n'
            'Abonnement : sans reconduction automatique avec Mobile Money. Il '
            'faut renouveler avant la date de fin ; 2 jours de tolérance '
            's\'appliquent ensuite.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }
}

class _CarteOffre extends StatelessWidget {
  const _CarteOffre({
    required this.titre,
    required this.prix,
    required this.details,
    this.actuel = false,
    this.misEnAvant = false,
    this.onChoisir,
  });

  final String titre;
  final String prix;
  final List<String> details;
  final bool actuel;
  final bool misEnAvant;
  final VoidCallback? onChoisir;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: misEnAvant ? 2 : 0,
      color: misEnAvant ? theme.colorScheme.primaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(titre, style: theme.textTheme.titleMedium),
                ),
                if (actuel)
                  Chip(
                    label: Text('Ton offre', style: theme.textTheme.labelSmall),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(prix, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            for (final detail in details)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.check, size: 16),
                    const SizedBox(width: 8),
                    Expanded(child: Text(detail)),
                  ],
                ),
              ),
            if (onChoisir != null) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: onChoisir,
                  child: Text('Choisir $titre'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
