/// Réglages : rappels, analyses photo, synchronisation et données locales.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/remote/sync_service.dart';
import '../../domain/reminders/rappels.dart';
import '../auth/auth_providers.dart';
import '../journal/journal_providers.dart';
import '../reminders/rappels_providers.dart';
import '../scan/scan_providers.dart';
import '../suivi/suivi_providers.dart';
import '../sync/sync_providers.dart';

class ReglagesScreen extends ConsumerStatefulWidget {
  const ReglagesScreen({super.key});

  @override
  ConsumerState<ReglagesScreen> createState() => _ReglagesScreenState();
}

class _ReglagesScreenState extends ConsumerState<ReglagesScreen> {
  bool _synchronisation = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final prefs = ref.watch(rappelsProvider);
    final outbox = ref.watch(outboxProvider);
    final quota = ref.watch(quotaProvider);
    final prochain = ref.watch(prochainRappelProvider);
    final simule = ref.watch(serviceSynchroProvider).estSimule;
    final utilisateur = ref.watch(sessionProvider);
    final modeReel = ref.watch(modeReelProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Réglages')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          _Section(titre: 'Mon compte'),
          ListTile(
            leading: CircleAvatar(
              backgroundColor: theme.colorScheme.primaryContainer,
              child: Text(
                (utilisateur?.prenom ?? 'N').characters.first.toUpperCase(),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
            ),
            title: Text(utilisateur?.prenom ?? 'Invité'),
            subtitle: Text(
              modeReel
                  ? (utilisateur?.email ?? '')
                  : 'Mode découverte — données sur cet appareil seulement',
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.logout),
              label: const Text('Se déconnecter'),
              onPressed: _deconnexion,
            ),
          ),
          const Divider(),
          _Section(titre: 'Rappels dans l\'application'),
          SwitchListTile(
            title: const Text('Rappels activés'),
            subtitle: const Text(
              'Les rappels s\'affichent sur l\'écran d\'accueil, sans notification système.',
            ),
            value: prefs.actifs,
            onChanged: (valeur) =>
                ref.read(rappelsProvider.notifier).basculerTous(valeur),
          ),
          for (final type in RappelType.values)
            _LigneRappel(
              rappel: prefs.pour(type) ?? Rappel.parDefaut(type, actif: false),
              desactive: !prefs.actifs,
              onActif: (actif) =>
                  ref.read(rappelsProvider.notifier).basculer(type, actif),
              onHeure: () => _choisirHeure(type, prefs.pour(type)),
            ),
          if (prochain != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                'Prochain rappel : ${prochain.rappel.libelle} '
                '(${prochain.quand.day}/${prochain.quand.month}).',
                style: theme.textTheme.bodySmall,
              ),
            ),
          const Divider(),
          _Section(titre: 'Analyses photo'),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: Text(
              quota.epuise
                  ? 'Quota du jour atteint'
                  : '${quota.restantes} analyse${quota.restantes > 1 ? 's' : ''} restante${quota.restantes > 1 ? 's' : ''}',
            ),
            subtitle: Text(
              '${quota.analyses} / ${quota.limite} utilisée${quota.analyses > 1 ? 's' : ''} aujourd\'hui. '
              'Le mode liste reste gratuit et illimité.',
            ),
          ),
          const Divider(),
          _Section(titre: 'Synchronisation'),
          ListTile(
            leading: const Icon(Icons.cloud_outlined),
            title: Text(
              outbox.estVideEnAttente
                  ? 'Tout est synchronisé'
                  : '${outbox.tailleEnAttente} élément${outbox.tailleEnAttente > 1 ? 's' : ''} en attente',
            ),
            subtitle: Text(
              simule
                  ? 'Mode démonstration : la synchronisation est simulée sur cet appareil.'
                  : 'Les données repartiront automatiquement au prochain envoi.',
            ),
          ),
          if (outbox.bloquees.isNotEmpty)
            ListTile(
              leading: Icon(
                Icons.error_outline,
                color: theme.colorScheme.error,
              ),
              title: Text(
                '${outbox.bloquees.length} élément${outbox.bloquees.length > 1 ? 's' : ''} bloqué${outbox.bloquees.length > 1 ? 's' : ''}',
              ),
              subtitle: const Text(
                'Ces écritures ont échoué plusieurs fois. Elles restent sur '
                'l\'appareil, rien n\'est perdu.',
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                FilledButton.icon(
                  onPressed: _synchronisation ? null : _synchroniser,
                  icon: _synchronisation
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync),
                  label: const Text('Synchroniser'),
                ),
                const SizedBox(width: 12),
                TextButton(
                  onPressed: outbox.entries.isEmpty
                      ? null
                      : () => ref.read(outboxProvider.notifier).vider(),
                  child: const Text('Vider la file'),
                ),
              ],
            ),
          ),
          const Divider(),
          _Section(titre: 'Données locales'),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('Effacer le journal'),
            subtitle: const Text(
              'Les repas notés sur cet appareil seront supprimés.',
            ),
            onTap: () => _confirmer(
              titre: 'Effacer le journal ?',
              message:
                  'Tous les repas enregistrés seront supprimés de cet appareil.',
              action: () => ref.read(journalProvider.notifier).vider(),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.restart_alt),
            title: const Text('Effacer le suivi (poids, eau, marche)'),
            onTap: () => _confirmer(
              titre: 'Effacer le suivi ?',
              message:
                  'Les pesées, verres d\'eau et marches de cet appareil '
                  'seront supprimés. Le journal et le profil sont conservés.',
              action: _viderSuivi,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _deconnexion() async {
    final confirme = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Se déconnecter ?'),
        content: const Text(
          'Ton journal et ton suivi restent sur cet appareil. Tu pourras te '
          'reconnecter à tout moment.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Se déconnecter'),
          ),
        ],
      ),
    );
    if (confirme != true || !mounted) return;
    await ref.read(sessionProvider.notifier).deconnexion();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _choisirHeure(RappelType type, Rappel? actuel) async {
    final base = actuel ?? Rappel.parDefaut(type);
    final choisie = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: base.heure, minute: base.minute),
    );
    if (choisie == null || !mounted) return;
    ref
        .read(rappelsProvider.notifier)
        .changerHeure(type, choisie.hour, choisie.minute);
  }

  Future<void> _synchroniser() async {
    setState(() => _synchronisation = true);
    final resultat = await ref.read(outboxProvider.notifier).synchroniser();
    if (!mounted) return;
    setState(() => _synchronisation = false);
    _afficher(resultat);
  }

  void _afficher(ResultatSynchro resultat) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(resultat.message)));
  }

  void _viderSuivi() => ref.read(suiviProvider.notifier).viderTout();

  Future<void> _confirmer({
    required String titre,
    required String message,
    required VoidCallback action,
  }) async {
    final confirme = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(titre),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Effacer'),
          ),
        ],
      ),
    );
    if (confirme != true || !mounted) return;
    action();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Données effacées.')));
  }
}

class _LigneRappel extends StatelessWidget {
  const _LigneRappel({
    required this.rappel,
    required this.desactive,
    required this.onActif,
    required this.onHeure,
  });

  final Rappel rappel;
  final bool desactive;
  final ValueChanged<bool> onActif;
  final VoidCallback onHeure;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      title: Text(rappel.type.label),
      subtitle: Text(
        rappel.actif ? 'Chaque jour à ${rappel.heureText}' : 'Désactivé',
      ),
      value: rappel.actif,
      onChanged: desactive ? null : onActif,
      secondary: IconButton(
        tooltip: 'Changer l\'heure',
        icon: const Icon(Icons.schedule),
        onPressed: desactive || !rappel.actif ? null : onHeure,
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.titre});

  final String titre;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        titre.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.primary,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}
