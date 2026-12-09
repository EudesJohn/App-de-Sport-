/// Saisie du profil et calcul de l'objectif calorique (F1.2 → F1.7, §5).
///
/// L'objectif n'est jamais saisi librement : il est calculé par
/// [CaloriePlanCalculator] à partir du profil, puis expliqué. Un objectif
/// dangereux (mineur, IMC cible trop bas, perte trop rapide) est refusé avec
/// une explication et une alternative.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/profile.dart';
import '../../domain/nutrition/calorie_plan.dart';
import 'profil_providers.dart';

class ProfilScreen extends ConsumerStatefulWidget {
  const ProfilScreen({super.key});

  @override
  ConsumerState<ProfilScreen> createState() => _ProfilScreenState();
}

class _ProfilScreenState extends ConsumerState<ProfilScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nom = TextEditingController();
  final _age = TextEditingController(text: '30');
  final _taille = TextEditingController(text: '170');
  final _poids = TextEditingController(text: '75');
  final _poidsCible = TextEditingController(text: '68');

  Sex _sexe = Sex.female;
  ActivityLevel _activite = ActivityLevel.light;
  double _rythme = 0.5;
  bool _enceinte = false;
  bool _maladieChronique = false;

  @override
  void initState() {
    super.initState();
    final profil = ref.read(profilProvider);
    if (profil == null) return;
    _nom.text = profil.displayName;
    _age.text = '${profil.ageYears}';
    _taille.text = _nombre(profil.heightCm);
    _poids.text = _nombre(profil.weightKg);
    _poidsCible.text = _nombre(profil.targetWeightKg);
    _sexe = profil.sex;
    _activite = profil.activity;
    _rythme = profil.desiredRateKgPerWeek;
    _enceinte = profil.pregnantOrBreastfeeding;
    _maladieChronique = profil.hasChronicCondition;
  }

  @override
  void dispose() {
    _nom.dispose();
    _age.dispose();
    _taille.dispose();
    _poids.dispose();
    _poidsCible.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Mon profil')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Ces informations servent uniquement à calculer ton besoin '
              'd\'énergie. Elles restent sur ton téléphone.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nom,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Prénom (facultatif)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<Sex>(
              initialValue: _sexe,
              decoration: const InputDecoration(
                labelText: 'Sexe biologique',
                helperText: 'Utilisé seulement pour la formule de calcul',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final sexe in Sex.values)
                  DropdownMenuItem(value: sexe, child: Text(sexe.label)),
              ],
              onChanged: (valeur) => setState(() => _sexe = valeur ?? _sexe),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _ChampNombre(
                    controller: _age,
                    label: 'Âge',
                    suffixe: 'ans',
                    decimales: false,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ChampNombre(
                    controller: _taille,
                    label: 'Taille',
                    suffixe: 'cm',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _ChampNombre(
                    controller: _poids,
                    label: 'Poids actuel',
                    suffixe: 'kg',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _ChampNombre(
                    controller: _poidsCible,
                    label: 'Poids visé',
                    suffixe: 'kg',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<ActivityLevel>(
              initialValue: _activite,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Activité quotidienne',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final niveau in ActivityLevel.values)
                  DropdownMenuItem(
                    value: niveau,
                    child: Text('${niveau.label} — ${niveau.description}'),
                  ),
              ],
              onChanged: (valeur) =>
                  setState(() => _activite = valeur ?? _activite),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<double>(
              initialValue: _rythme,
              decoration: const InputDecoration(
                labelText: 'Rythme de perte souhaité',
                helperText: 'Jamais plus de 1 kg par semaine',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: 0.25,
                  child: Text('0,25 kg par semaine (doux)'),
                ),
                DropdownMenuItem(
                  value: 0.5,
                  child: Text('0,5 kg par semaine (conseillé)'),
                ),
                DropdownMenuItem(
                  value: 0.75,
                  child: Text('0,75 kg par semaine'),
                ),
                DropdownMenuItem(
                  value: 1.0,
                  child: Text('1 kg par semaine (maximum)'),
                ),
              ],
              onChanged: (valeur) =>
                  setState(() => _rythme = valeur ?? _rythme),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Grossesse ou allaitement'),
              subtitle: const Text('Un avertissement médical sera affiché'),
              value: _enceinte,
              onChanged: (valeur) => setState(() => _enceinte = valeur),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Maladie chronique'),
              subtitle: const Text('Diabète, maladie rénale, hypertension…'),
              value: _maladieChronique,
              onChanged: (valeur) => setState(() => _maladieChronique = valeur),
            ),
            const SizedBox(height: 8),
            Card(
              color: theme.colorScheme.surfaceContainerHighest,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'NutriSnap ne remplace pas un médecin. Si tu es enceinte, '
                  'allaitante, mineure ou atteinte d\'une maladie chronique, '
                  'parle de ton objectif à un professionnel de santé avant de '
                  'commencer.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.calculate),
              label: const Text('Calculer mon objectif'),
              onPressed: _enregistrer,
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  void _enregistrer() {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final profil = UserProfile(
      id: ref.read(profilProvider)?.id ?? 'profil_local',
      displayName: _nom.text.trim(),
      sex: _sexe,
      ageYears: int.parse(_age.text.trim()),
      heightCm: double.parse(_normaliser(_taille.text)),
      weightKg: double.parse(_normaliser(_poids.text)),
      targetWeightKg: double.parse(_normaliser(_poidsCible.text)),
      activity: _activite,
      desiredRateKgPerWeek: _rythme,
      pregnantOrBreastfeeding: _enceinte,
      hasChronicCondition: _maladieChronique,
    );

    final resultat = const CaloriePlanCalculator().compute(profil);
    if (resultat is CaloriePlanRefused) {
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(resultat.title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(resultat.explanation),
              if (resultat.suggestion != null) ...[
                const SizedBox(height: 12),
                Text(
                  resultat.suggestion!,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Corriger'),
            ),
          ],
        ),
      );
      return;
    }

    ref.read(profilProvider.notifier).definir(profil);
    final plan = (resultat as CaloriePlanReady).plan;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Objectif enregistré : ${plan.targetKcal.round()} kcal par jour.',
        ),
      ),
    );
    Navigator.of(context).pop();
  }
}

/// Champ numérique acceptant la virgule décimale.
class _ChampNombre extends StatelessWidget {
  const _ChampNombre({
    required this.controller,
    required this.label,
    required this.suffixe,
    this.decimales = true,
  });

  final TextEditingController controller;
  final String label;
  final String suffixe;
  final bool decimales;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.numberWithOptions(decimal: decimales),
      inputFormatters: [
        FilteringTextInputFormatter.allow(
          decimales ? RegExp(r'[0-9,.]') : RegExp(r'[0-9]'),
        ),
      ],
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffixe,
        border: const OutlineInputBorder(),
      ),
      validator: (valeur) {
        final nombre = double.tryParse(_normaliser(valeur ?? ''));
        if (nombre == null || nombre <= 0) return 'Nombre attendu';
        return null;
      },
    );
  }
}

String _normaliser(String texte) => texte.trim().replaceAll(',', '.');

String _nombre(double valeur) {
  final texte = valeur.toStringAsFixed(1);
  return texte.endsWith('.0') ? texte.substring(0, texte.length - 2) : texte;
}
