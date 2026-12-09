/// Tableau de bord du jour : objectif, repas, eau et marche.
///
/// La hiérarchie est simple : un grand chiffre (ce qu'il reste), deux actions
/// (scanner, ajouter), puis les repas. Aucun jargon, aucun poids d'aliment :
/// on parle en louches, bols et cuillères.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/journal/summary_builder.dart';
import '../../domain/models/journal.dart';
import '../../domain/nutrition/calorie_plan.dart';
import '../auth/auth_providers.dart';
import '../journal/ajout_repas_screen.dart';
import '../journal/bilan_hebdo_screen.dart';
import '../journal/journal_providers.dart';
import '../profil/profil_providers.dart';
import '../profil/profil_screen.dart';
import '../pantry/pantry_screen.dart';
import '../reglages/reglages_screen.dart';
import '../reminders/rappels_providers.dart';
import '../scan/scan_screen.dart';
import '../suivi/suivi_providers.dart';
import '../suivi/suivi_screen.dart';
import '../theme/app_theme.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key, this.maintenant});

  /// Horloge facultative pour les aperçus visuels reproductibles.
  final DateTime? maintenant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final profil = ref.watch(profilProvider);
    final plan = ref.watch(planProvider);
    final bilan = ref.watch(bilanDuJourProvider);
    final repas = ref.watch(repasDuJourProvider);
    final restriction = ref.watch(restrictionProvider);
    final groupees = groupByMealType(repas);
    final rappel = ref.watch(rappelDuMomentProvider);
    final verres = ref.watch(eauDuJourProvider);
    final objectifEau = ref.watch(objectifEauProvider);
    final utilisateur = ref.watch(sessionProvider);
    final suivi = ref.watch(suiviProvider);
    final instant = maintenant ?? DateTime.now();

    final avertissements = plan is CaloriePlanReady
        ? plan.warnings
        : const <String>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Aujourd\'hui'),
        actions: [
          IconButton(
            tooltip: 'Scanner mon assiette',
            icon: const Icon(Icons.photo_camera_outlined),
            onPressed: () => _ouvrir(context, const ScanScreen()),
          ),
          IconButton(
            tooltip: 'Réglages',
            icon: const Icon(Icons.tune),
            onPressed: () => _ouvrir(context, const ReglagesScreen()),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12, left: 4),
            child: GestureDetector(
              onTap: () => _ouvrirProfil(context),
              child: CircleAvatar(
                radius: 18,
                backgroundColor: theme.colorScheme.primaryContainer,
                child: Text(
                  (utilisateur?.prenom ?? 'N').characters.first.toUpperCase(),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: CouleursNutriSnap.vertSombre,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _ajouterRepas(context),
        icon: const Icon(Icons.add),
        label: const Text('Ajouter'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        children: [
          Text(
            _salutation(utilisateur?.prenom, heure: instant.hour),
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: 2),
          Text(_dateLongue(instant), style: theme.textTheme.bodySmall),
          const SizedBox(height: 16),
          _CarteObjectif(
            bilan: bilan,
            profilPresent: profil != null,
            onProfil: () => _ouvrirProfil(context),
          ),
          const SizedBox(height: 12),
          _CarteRythme(
            joursSuivis: _joursSuivis(ref.watch(journalProvider)),
            eauAtteinte: verres >= objectifEau,
            repasEnregistre: repas.isNotEmpty,
            onAction: () {
              if (repas.isEmpty) {
                _ajouterRepas(context);
              } else if (verres < objectifEau) {
                ref.read(suiviProvider.notifier).modifierEau(1);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Un verre de plus, c’est noté.'),
                  ),
                );
              } else {
                _ouvrir(context, const BilanHebdoScreen());
              }
            },
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _ActionRapide(
                  icone: Icons.photo_camera_outlined,
                  titre: 'Scanner',
                  sousTitre: 'Photo',
                  principal: true,
                  onTap: () => _ouvrir(context, const ScanScreen()),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ActionRapide(
                  icone: Icons.restaurant_menu,
                  titre: 'Ajouter',
                  sousTitre: 'Un plat',
                  onTap: () => _ajouterRepas(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _ActionRapide(
                  icone: Icons.menu_book_outlined,
                  titre: 'Recettes',
                  sousTitre: 'Idées',
                  onTap: () => _ouvrir(context, const PantryScreen()),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ActionRapide(
                  icone: Icons.insights_outlined,
                  titre: 'Ma semaine',
                  sousTitre: 'Bilan',
                  onTap: () => _ouvrir(context, const BilanHebdoScreen()),
                ),
              ),
            ],
          ),
          if (rappel != null) ...[
            const SizedBox(height: 14),
            _RappelDuMoment(
              titre: rappel.type.label,
              message: rappel.message,
              onNoter: () => _ajouterRepas(context),
            ),
          ],
          if (profil == null) ...[
            const SizedBox(height: 14),
            _CarteProfil(onCreer: () => _ouvrirProfil(context)),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _MiniSuivi(
                  icone: Icons.water_drop_outlined,
                  titre: 'Eau',
                  valeur: '$verres / $objectifEau verres',
                  progress: objectifEau <= 0 ? 0 : verres / objectifEau,
                  couleur: CouleursNutriSnap.vertLogo,
                  action: IconButton.filledTonal(
                    tooltip: 'Ajouter un verre',
                    icon: const Icon(Icons.add),
                    onPressed: () =>
                        ref.read(suiviProvider.notifier).modifierEau(1),
                  ),
                  onTap: () => _ouvrir(context, const SuiviScreen()),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniSuivi(
                  icone: Icons.directions_walk,
                  titre: 'Marche',
                  valeur: '${suivi.minutesDeMarche(DateTime.now())} min',
                  progress: suivi.minutesDeMarche(DateTime.now()) / 45,
                  couleur: CouleursNutriSnap.orangeSombre,
                  action: IconButton.filledTonal(
                    tooltip: 'Ajouter une marche',
                    icon: const Icon(Icons.add),
                    onPressed: () => _ouvrir(context, const SuiviScreen()),
                  ),
                  onTap: () => _ouvrir(context, const SuiviScreen()),
                ),
              ),
            ],
          ),
          for (final message in avertissements) ...[
            const SizedBox(height: 10),
            _CarteMessage(
              icone: Icons.health_and_safety_outlined,
              texte: message,
            ),
          ],
          if (restriction.isConcerning) ...[
            const SizedBox(height: 10),
            _CarteMessage(
              icone: Icons.favorite_border,
              texte: restriction.message,
              couleur: theme.colorScheme.errorContainer,
            ),
          ],
          if (bilan.walkGoalMinutes > 0) ...[
            const SizedBox(height: 10),
            _CarteMessage(
              icone: Icons.directions_walk,
              texte:
                  'Tu as dépassé ta limite de ${bilan.excessKcal.round()} kcal. '
                  'Une marche de ${bilan.walkGoalMinutes} minutes '
                  '(≈ ${bilan.walkGoalMinutes * 100} pas) compense une partie. '
                  'Ne saute pas de repas : reprends simplement demain.',
            ),
          ],
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Ce que tu as mangé',
                  style: theme.textTheme.titleLarge,
                ),
              ),
              Text(
                '${bilan.consumed.kcal.round()} kcal',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: CouleursNutriSnap.vertSombre,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _Macros(bilan: bilan),
          const SizedBox(height: 10),
          if (repas.isEmpty)
            _Vide(
              texte:
                  'Rien de noté aujourd\'hui. Un seul plat suffit pour commencer : '
                  'pas besoin d\'être parfait, juste régulier.',
              onAjouter: () => _ajouterRepas(context),
            )
          else
            for (final type in MealType.values)
              if (groupees[type]!.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
                  child: Row(
                    children: [
                      Icon(_iconeRepas(type), size: 18),
                      const SizedBox(width: 8),
                      Text(type.label, style: theme.textTheme.titleSmall),
                    ],
                  ),
                ),
                for (final unRepas in groupees[type]!)
                  _CarteRepas(repas: unRepas),
              ],
        ],
      ),
    );
  }

  void _ouvrirProfil(BuildContext context) =>
      _ouvrir(context, const ProfilScreen());

  void _ajouterRepas(BuildContext context) =>
      _ouvrir(context, const AjoutRepasScreen());

  void _ouvrir(BuildContext context, Widget ecran) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ecran));
  }
}

/// Encourage la régularité sans compter les calories comme une note.
class _CarteRythme extends StatelessWidget {
  const _CarteRythme({
    required this.joursSuivis,
    required this.eauAtteinte,
    required this.repasEnregistre,
    required this.onAction,
  });

  final int joursSuivis;
  final bool eauAtteinte;
  final bool repasEnregistre;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titre = !repasEnregistre
        ? 'Commence par un repas'
        : !eauAtteinte
        ? 'Une pause pour boire ?'
        : 'Ton petit bilan de la semaine';
    final action = !repasEnregistre
        ? 'Noter un repas'
        : !eauAtteinte
        ? 'Ajouter un verre'
        : 'Voir mon bilan';
    final detail = joursSuivis == 0
        ? 'Un premier repas noté suffit pour commencer.'
        : joursSuivis == 1
        ? 'Tu as pris le temps de noter tes repas aujourd’hui.'
        : 'Tu as gardé ton rythme $joursSuivis jours de suite. Continue à ton rythme.';

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 15, 10, 15),
      decoration: BoxDecoration(
        color: CouleursNutriSnap.vertPale,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: CouleursNutriSnap.bordure),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Icon(
              Icons.spa_outlined,
              color: CouleursNutriSnap.vertLogo,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titre, style: theme.textTheme.titleSmall),
                const SizedBox(height: 3),
                Text(detail, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 6),
          IconButton.filledTonal(
            tooltip: action,
            onPressed: onAction,
            icon: const Icon(Icons.arrow_forward_rounded),
          ),
        ],
      ),
    );
  }
}

int _joursSuivis(List<JournalMeal> repas) {
  final joursActifs = repas
      .map(
        (repas) => DateTime(repas.date.year, repas.date.month, repas.date.day),
      )
      .toSet();
  final aujourdHui = DateTime.now();
  var jour = DateTime(aujourdHui.year, aujourdHui.month, aujourdHui.day);
  if (!joursActifs.contains(jour)) {
    jour = jour.subtract(const Duration(days: 1));
  }
  var jours = 0;
  while (joursActifs.contains(jour)) {
    jours++;
    jour = jour.subtract(const Duration(days: 1));
  }
  return jours;
}

class _CarteObjectif extends StatelessWidget {
  const _CarteObjectif({
    required this.bilan,
    required this.profilPresent,
    required this.onProfil,
  });

  final DailySummary bilan;
  final bool profilPresent;
  final VoidCallback onProfil;

  @override
  Widget build(BuildContext context) {
    final depasse = bilan.isOverLimit;
    final restant = bilan.remainingKcal;
    final progress = bilan.progress.clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: depasse
              ? const [Color(0xFF9B2C1B), Color(0xFFCB5A33)]
              : const [
                  CouleursNutriSnap.vertSombre,
                  CouleursNutriSnap.vertLogo,
                ],
        ),
        boxShadow: [
          BoxShadow(
            color:
                (depasse ? const Color(0xFF9B2C1B) : CouleursNutriSnap.vertLogo)
                    .withValues(alpha: 0.28),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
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
                      depasse ? 'Tu as dépassé' : 'Il te reste',
                      style: const TextStyle(
                        color: Color(0xFFEDF5F1),
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${(depasse ? bilan.excessKcal : restant).round()}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 46,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -2,
                      ),
                    ),
                    const Text(
                      'kcal aujourd\'hui',
                      style: TextStyle(color: Color(0xFFEDF5F1), fontSize: 14),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 92,
                height: 92,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 92,
                      height: 92,
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 9,
                        backgroundColor: Colors.white24,
                        valueColor: const AlwaysStoppedAnimation(Colors.white),
                        strokeCap: StrokeCap.round,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: FittedBox(
                        child: Text(
                          '${(progress * 100).round()} %',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
            ),
            child: Row(
              children: [
                _Statistique(
                  label: 'Objectif',
                  valeur: '${bilan.targetKcal.round()}',
                ),
                _Separateur(),
                _Statistique(
                  label: 'Mangé',
                  valeur: '${bilan.consumed.kcal.round()}',
                ),
                _Separateur(),
                _Statistique(
                  label: 'Eau',
                  valeur: '${bilan.waterGlasses} verres',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  profilPresent
                      ? 'Objectif calculé pour toi, jamais saisi à la main.'
                      : 'Objectif provisoire : crée ton profil pour le personnaliser.',
                  style: const TextStyle(
                    color: Color(0xFFEDF5F1),
                    fontSize: 12,
                  ),
                ),
              ),
              TextButton(
                onPressed: onProfil,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: Colors.white.withValues(alpha: 0.18),
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                child: Text(profilPresent ? 'Modifier' : 'Mon objectif'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Separateur extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 30,
      margin: const EdgeInsets.symmetric(horizontal: 12),
      color: Colors.white24,
    );
  }
}

class _Statistique extends StatelessWidget {
  const _Statistique({required this.label, required this.valeur});

  final String label;
  final String valeur;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            valeur,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 16,
            ),
          ),
          Text(
            label,
            style: const TextStyle(color: Color(0xFFEDF5F1), fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _ActionRapide extends StatelessWidget {
  const _ActionRapide({
    required this.icone,
    required this.titre,
    required this.sousTitre,
    required this.onTap,
    this.principal = false,
  });

  final IconData icone;
  final String titre;
  final String sousTitre;
  final VoidCallback onTap;
  final bool principal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: principal ? CouleursNutriSnap.vertPale : Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: principal
                      ? CouleursNutriSnap.vertLogo
                      : CouleursNutriSnap.orangePale,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icone,
                  size: 21,
                  color: principal ? Colors.white : CouleursNutriSnap.texte,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(fontSize: 13),
                    ),
                    Text(
                      sousTitre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RappelDuMoment extends StatelessWidget {
  const _RappelDuMoment({
    required this.titre,
    required this.message,
    required this.onNoter,
  });

  final String titre;
  final String message;
  final VoidCallback onNoter;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: CouleursNutriSnap.orangePale,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.notifications_active_outlined,
            color: CouleursNutriSnap.vertSombre,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titre,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(message, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          TextButton(onPressed: onNoter, child: const Text('Noter')),
        ],
      ),
    );
  }
}

class _CarteProfil extends StatelessWidget {
  const _CarteProfil({required this.onCreer});

  final VoidCallback onCreer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: CouleursNutriSnap.bordure),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.person_add_alt,
                color: CouleursNutriSnap.vertLogo,
              ),
              const SizedBox(width: 8),
              Text('Configure ton profil', style: theme.textTheme.titleMedium),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Âge, taille, poids et activité : ton objectif est calculé pour toi, '
            'sans jamais descendre sous le seuil de sécurité.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            icon: const Icon(Icons.arrow_forward),
            label: const Text('Créer mon profil'),
            onPressed: onCreer,
          ),
        ],
      ),
    );
  }
}

class _MiniSuivi extends StatelessWidget {
  const _MiniSuivi({
    required this.icone,
    required this.titre,
    required this.valeur,
    required this.progress,
    required this.couleur,
    required this.action,
    required this.onTap,
  });

  final IconData icone;
  final String titre;
  final String valeur;
  final double progress;
  final Color couleur;
  final Widget action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icone, size: 18, color: couleur),
                  const SizedBox(width: 6),
                  Text(titre, style: theme.textTheme.bodySmall),
                  const Spacer(),
                  action,
                ],
              ),
              const SizedBox(height: 6),
              Text(valeur, style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: progress.clamp(0, 1).toDouble(),
                  minHeight: 6,
                  color: couleur,
                  backgroundColor: couleur.withValues(alpha: 0.14),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Macros extends StatelessWidget {
  const _Macros({required this.bilan});

  final DailySummary bilan;

  @override
  Widget build(BuildContext context) {
    final shares = bilan.consumed.energyShares;
    final theme = Theme.of(context);
    if (bilan.consumed.kcal <= 0) {
      return Text(
        'Les répartitions s\'afficheront après ton premier repas.',
        style: theme.textTheme.bodySmall,
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        _Puce(
          label: 'Protéines',
          valeur: '${(shares.protein * 100).round()} %',
        ),
        _Puce(label: 'Glucides', valeur: '${(shares.carbs * 100).round()} %'),
        _Puce(label: 'Lipides', valeur: '${(shares.fat * 100).round()} %'),
      ],
    );
  }
}

class _Puce extends StatelessWidget {
  const _Puce({required this.label, required this.valeur});

  final String label;
  final String valeur;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: CouleursNutriSnap.bordure),
      ),
      child: Text(
        '$label $valeur',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}

class _CarteRepas extends ConsumerWidget {
  const _CarteRepas({required this.repas});

  final JournalMeal repas;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final lignes = repas.lines;
    final titre = lignes.isEmpty
        ? 'Repas'
        : lignes.map((ligne) => ligne.foodName).join(' · ');
    final details = lignes.map((ligne) => ligne.quantityText).join(' · ');

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: CouleursNutriSnap.vertPale,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                _iconeRepas(repas.type),
                size: 21,
                color: CouleursNutriSnap.vertSombre,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(
                    details.isEmpty
                        ? repas.source.label
                        : '$details · ${repas.source.label}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${repas.totals.kcal.round()} kcal',
              style: theme.textTheme.titleSmall?.copyWith(
                color: CouleursNutriSnap.vertSombre,
              ),
            ),
            IconButton(
              tooltip: 'Supprimer ce repas',
              icon: const Icon(Icons.delete_outline, size: 20),
              onPressed: () =>
                  ref.read(journalProvider.notifier).supprimer(repas.id),
            ),
          ],
        ),
      ),
    );
  }
}

class _Vide extends StatelessWidget {
  const _Vide({required this.texte, required this.onAjouter});

  final String texte;
  final VoidCallback onAjouter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: CouleursNutriSnap.bordure),
      ),
      child: Column(
        children: [
          Icon(
            Icons.ramen_dining_outlined,
            size: 42,
            color: CouleursNutriSnap.orangeSombre,
          ),
          const SizedBox(height: 10),
          Text(
            texte,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Noter mon premier plat'),
            onPressed: onAjouter,
          ),
        ],
      ),
    );
  }
}

class _CarteMessage extends StatelessWidget {
  const _CarteMessage({required this.icone, required this.texte, this.couleur});

  final IconData icone;
  final String texte;
  final Color? couleur;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: couleur ?? CouleursNutriSnap.vertPale,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(texte, style: theme.textTheme.bodySmall)),
        ],
      ),
    );
  }
}

IconData _iconeRepas(MealType type) => switch (type) {
  MealType.breakfast => Icons.free_breakfast_outlined,
  MealType.lunch => Icons.lunch_dining,
  MealType.dinner => Icons.dinner_dining,
  MealType.snack => Icons.cookie_outlined,
};

String _salutation(String? prenom, {int? heure}) {
  heure ??= DateTime.now().hour;
  final moment = heure < 12
      ? 'Bonjour'
      : heure < 18
      ? 'Bon après-midi'
      : 'Bonsoir';
  return prenom == null || prenom.isEmpty ? moment : '$moment, $prenom';
}

String _dateLongue(DateTime date) {
  const jours = [
    'lundi',
    'mardi',
    'mercredi',
    'jeudi',
    'vendredi',
    'samedi',
    'dimanche',
  ];
  const mois = [
    'janvier',
    'février',
    'mars',
    'avril',
    'mai',
    'juin',
    'juillet',
    'août',
    'septembre',
    'octobre',
    'novembre',
    'décembre',
  ];
  return '${jours[date.weekday - 1]} ${date.day} ${mois[date.month - 1]}';
}
