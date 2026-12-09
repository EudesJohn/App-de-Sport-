/// Écran d'attente : instructions, compte à rebours, vérification régulière.
///
/// L'application ne décide jamais qu'un paiement est réussi : elle interroge
/// la fonction serveur, qui vérifie elle-même chez GeniusPay.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/payments/paiement_api.dart';
import '../../domain/payments/abonnement.dart';
import 'abonnement_providers.dart';
import 'resultat_paiement_screen.dart';

class AttentePaiementScreen extends ConsumerStatefulWidget {
  const AttentePaiementScreen({
    super.key,
    required this.paiement,
    required this.offre,
    this.intervalleVerification = const Duration(seconds: 4),
  });

  final PaiementCree paiement;
  final Offre offre;
  final Duration intervalleVerification;

  @override
  ConsumerState<AttentePaiementScreen> createState() =>
      _AttentePaiementScreenState();
}

class _AttentePaiementScreenState extends ConsumerState<AttentePaiementScreen> {
  Timer? _compteARebours;
  Timer? _verification;
  Duration _restant = Duration.zero;
  bool _verificationEnCours = false;
  bool _termine = false;

  @override
  void initState() {
    super.initState();
    _restant = widget.paiement.expireLe.difference(DateTime.now());
    if (_restant.isNegative) _restant = Duration.zero;

    _compteARebours = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final restant = widget.paiement.expireLe.difference(DateTime.now());
      setState(() => _restant = restant.isNegative ? Duration.zero : restant);
      if (restant.isNegative) {
        _terminer(
          StatutPaiement.expire,
          'Le délai de paiement est dépassé. Tu peux réessayer.',
        );
      }
    });

    _verification = Timer.periodic(
      widget.intervalleVerification,
      (_) => _verifier(),
    );
    _verifier();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(paiementApiProvider) is PaiementApiEdge) {
        _ouvrirCheckout();
      }
    });
  }

  @override
  void dispose() {
    _compteARebours?.cancel();
    _verification?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final minutes = _restant.inMinutes.toString().padLeft(2, '0');
    final secondes = (_restant.inSeconds % 60).toString().padLeft(2, '0');

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (_, __) => _annuler(),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Paiement en cours'),
          automaticallyImplyLeading: false,
        ),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              const Center(
                child: SizedBox(
                  height: 64,
                  width: 64,
                  child: CircularProgressIndicator(strokeWidth: 4),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Confirme le paiement sur ton téléphone',
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'Ouvre la page sécurisée pour régler ${widget.offre.prixFcfa} FCFA. '
                'Confirme uniquement dans la page du prestataire ou sur ton téléphone. '
                'Ton code Mobile Money ne doit jamais être saisi dans NutriSnap.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              Center(
                child: Chip(
                  avatar: const Icon(Icons.timer_outlined, size: 18),
                  label: Text('Temps restant : $minutes:$secondes'),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: Text(
                  'Référence : ${widget.paiement.referenceInterne}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              const Spacer(),
              FilledButton.icon(
                icon: const Icon(Icons.open_in_new),
                label: const Text('Ouvrir la page de paiement'),
                onPressed: _ouvrirCheckout,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.refresh),
                label: const Text('J\'ai payé, vérifier maintenant'),
                onPressed: _verificationEnCours ? null : _verifier,
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _annuler,
                child: const Text('Annuler le paiement'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _verifier() async {
    if (_verificationEnCours || _termine || !mounted) return;
    _verificationEnCours = true;
    try {
      final resultat = await ref
          .read(paiementApiProvider)
          .verifierPaiement(widget.paiement.referenceInterne);
      if (!mounted) return;

      switch (resultat.statut) {
        case StatutPaiement.reussi:
          // Cet état n'est renvoyé que lorsque le webhook a déjà marqué le
          // paiement comme réussi et activé l'abonnement côté serveur.
          if (widget.offre.estAbonnement) {
            ref
                .read(abonnementProvider.notifier)
                .activer(
                  plan: resultat.plan ?? widget.offre.id,
                  fin: resultat.fin,
                );
          }
          ref.invalidate(historiquePaiementsProvider);
          _terminer(StatutPaiement.reussi, 'Paiement réussi. Merci !');
        case StatutPaiement.echoue:
          _terminer(
            StatutPaiement.echoue,
            resultat.message ?? 'Le paiement n\'a pas abouti.',
          );
        case StatutPaiement.expire:
          _terminer(
            StatutPaiement.expire,
            'Le délai de paiement est dépassé. Tu peux réessayer.',
          );
        case StatutPaiement.enAttente:
          break;
      }
    } catch (_) {
      // Réseau coupé : on réessaie au prochain tick sans alarmer l'utilisateur.
    } finally {
      _verificationEnCours = false;
    }
  }

  void _terminer(StatutPaiement statut, String message) {
    if (!mounted || _termine) return;
    _termine = true;
    _compteARebours?.cancel();
    _verification?.cancel();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ResultatPaiementScreen(
          succes: statut == StatutPaiement.reussi,
          message: message,
          offre: widget.offre,
        ),
      ),
    );
  }

  void _annuler() {
    if (_termine) return;
    _termine = true;
    _compteARebours?.cancel();
    _verification?.cancel();
    Navigator.of(context).popUntil((route) => route.isFirst);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Tu as quitté le paiement. Une opération déjà confirmée chez l’opérateur peut encore aboutir ; consulte ton historique.',
        ),
      ),
    );
  }

  Future<void> _ouvrirCheckout() async {
    final uri = Uri.tryParse(widget.paiement.urlPaiement);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return;
    try {
      final ouvert = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ouvert && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Impossible d’ouvrir le navigateur. Réessaie.'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Impossible d’ouvrir la page de paiement.'),
          ),
        );
      }
    }
  }
}
