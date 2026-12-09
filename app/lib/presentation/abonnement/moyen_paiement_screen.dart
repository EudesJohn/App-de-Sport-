/// Choix du moyen de paiement et saisie du numéro Mobile Money.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/payments/offres_locales.dart';
import '../../data/payments/paiement_api.dart';
import '../../domain/payments/abonnement.dart';
import 'abonnement_providers.dart';
import 'attente_paiement_screen.dart';

class MoyenPaiementScreen extends ConsumerStatefulWidget {
  const MoyenPaiementScreen({super.key, required this.offre});

  final Offre offre;

  @override
  ConsumerState<MoyenPaiementScreen> createState() =>
      _MoyenPaiementScreenState();
}

class _MoyenPaiementScreenState extends ConsumerState<MoyenPaiementScreen> {
  MoyenPaiementUi _moyen = MoyenPaiementUi.mtn;
  final _telephone = TextEditingController();
  bool _enCours = false;

  @override
  void dispose() {
    _telephone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final besoinNumero =
        _moyen == MoyenPaiementUi.mtn || _moyen == MoyenPaiementUi.moov;

    return Scaffold(
      appBar: AppBar(title: const Text('Paiement')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.offre.nom,
                          style: theme.textTheme.titleMedium,
                        ),
                        Text(widget.offre.description),
                      ],
                    ),
                  ),
                  Text(
                    '${widget.offre.prixFcfa} FCFA',
                    style: theme.textTheme.titleLarge,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('Moyen de paiement', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),

          RadioGroup<MoyenPaiementUi>(
            groupValue: _moyen,
            onChanged: (valeur) {
              if (valeur != null && valeur.disponible) {
                setState(() => _moyen = valeur);
              }
            },
            child: Column(
              children: [
                for (final moyen in MoyenPaiementUi.values)
                  RadioListTile<MoyenPaiementUi>(
                    value: moyen,
                    enabled: moyen.disponible,
                    title: Text(moyen.libelle),
                    subtitle: moyen.disponible
                        ? null
                        : const Text('Indisponible actuellement'),
                    secondary: Icon(
                      _icone(moyen),
                      color: moyen.disponible ? null : theme.disabledColor,
                    ),
                  ),
              ],
            ),
          ),

          if (besoinNumero) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _telephone,
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')),
              ],
              decoration: const InputDecoration(
                labelText: 'Numéro Mobile Money',
                hintText: '+229 97 12 34 56',
                prefixIcon: Icon(Icons.phone_android),
                border: OutlineInputBorder(),
                helperText:
                    'Tu recevras une demande de confirmation sur ce numéro.',
              ),
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Tu seras redirigé vers la page de paiement sécurisée pour saisir '
                'tes informations de carte. NutriSnap ne conserve aucun numéro '
                'de carte.',
                style: theme.textTheme.bodySmall,
              ),
            ),

          const SizedBox(height: 16),
          Text(
            'En continuant, tu acceptes les conditions d\'utilisation et la '
            'politique de remboursement, accessibles depuis l\'écran des offres. '
            'Aucun prélèvement automatique avec Mobile Money.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _enCours ? null : _payer,
            child: _enCours
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text('Payer ${widget.offre.prixFcfa} FCFA'),
          ),
        ],
      ),
    );
  }

  IconData _icone(MoyenPaiementUi moyen) => switch (moyen) {
    MoyenPaiementUi.mtn => Icons.phone_android,
    MoyenPaiementUi.moov => Icons.phone_iphone,
    MoyenPaiementUi.celtiis => Icons.sim_card_outlined,
    MoyenPaiementUi.carte => Icons.credit_card,
  };

  Future<void> _payer() async {
    final besoinNumero =
        _moyen == MoyenPaiementUi.mtn || _moyen == MoyenPaiementUi.moov;
    final numero = _telephone.text.trim();
    if (besoinNumero && numero.replaceAll(RegExp(r'\D'), '').length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Entre un numéro valide pour continuer.')),
      );
      return;
    }

    setState(() => _enCours = true);
    try {
      final paiement = await ref
          .read(paiementApiProvider)
          .creerPaiement(
            planId: widget.offre.id,
            moyen: _moyen,
            telephone: besoinNumero ? numero : null,
          );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) =>
              AttentePaiementScreen(paiement: paiement, offre: widget.offre),
        ),
      );
    } on PaiementException catch (erreur) {
      if (!mounted) return;
      setState(() => _enCours = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(erreur.message)));
    } catch (_) {
      if (!mounted) return;
      setState(() => _enCours = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Paiement impossible pour le moment. Vérifie ta connexion.',
          ),
        ),
      );
    }
  }
}
