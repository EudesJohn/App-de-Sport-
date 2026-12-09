/// Suivi du poids, de l'eau et de la marche (étape 6), persisté sur l'appareil.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/stockage_local.dart';
import '../../domain/journal/summary_builder.dart';
import '../../domain/models/body_tracking.dart';
import '../../domain/nutrition/hydration.dart';
import '../../domain/nutrition/walking.dart';
import '../profil/profil_providers.dart';
import '../stockage/stockage_providers.dart';

/// État complet du suivi : pesées, verres d'eau, marches.
class SuiviState {
  const SuiviState({
    this.pesees = const [],
    this.eaux = const [],
    this.marches = const [],
  });

  final List<WeightEntry> pesees;
  final List<WaterEntry> eaux;
  final List<WalkEntry> marches;

  /// Dernière pesée connue (la plus récente, pas forcément aujourd'hui).
  double? get dernierPoids {
    if (pesees.isEmpty) return null;
    final triees = [...pesees]..sort((a, b) => a.date.compareTo(b.date));
    return triees.last.weightKg;
  }

  double? poidsDuJour(DateTime date) {
    for (final pesee in pesees) {
      if (isSameDay(pesee.date, date)) return pesee.weightKg;
    }
    return null;
  }

  int eauDuJour(DateTime date) {
    for (final eau in eaux) {
      if (isSameDay(eau.date, date)) return eau.glasses;
    }
    return 0;
  }

  int minutesDeMarche(DateTime date) => marches
      .where((marche) => isSameDay(marche.date, date))
      .fold(0, (sum, marche) => sum + marche.minutes);

  double kcalDeMarche(DateTime date) => marches
      .where((marche) => isSameDay(marche.date, date))
      .fold(0.0, (sum, marche) => sum + marche.kcalBurned);

  List<WeightEntry> get historique =>
      ([...pesees]..sort((a, b) => a.date.compareTo(b.date)));

  Map<String, dynamic> toJson() => {
    'pesees': pesees.map((e) => e.toJson()).toList(),
    'eaux': eaux.map((e) => e.toJson()).toList(),
    'marches': marches.map((e) => e.toJson()).toList(),
  };

  static SuiviState fromJson(Map<String, dynamic> json) {
    List<T> lire<T>(String cle, T Function(Map<String, dynamic>) parse) => [
      for (final brut in (json[cle] as List<dynamic>? ?? const []))
        if (brut is Map) parse(Map<String, dynamic>.from(brut)),
    ];
    return SuiviState(
      pesees: lire('pesees', WeightEntry.fromJson),
      eaux: lire('eaux', WaterEntry.fromJson),
      marches: lire('marches', WalkEntry.fromJson),
    );
  }
}

class SuiviController extends Notifier<SuiviState> {
  @override
  SuiviState build() {
    final json = ref.watch(stockageProvider).lireObjet(ClesStockage.suivi);
    // Les trois listes sont stockées ensemble pour rester cohérentes.
    if (json == null) return const SuiviState();
    return SuiviState.fromJson(json);
  }

  void _sauver() {
    ref.read(stockageProvider).ecrireJson(ClesStockage.suivi, state.toJson());
  }

  /// Enregistre la pesée du jour (une seule par jour, remplacée si besoin).
  void enregistrerPoids(double poidsKg, {DateTime? date}) {
    if (poidsKg <= 0) return;
    final jour = dayOnly(date ?? DateTime.now());
    final autres = state.pesees.where((p) => !isSameDay(p.date, jour));
    state = SuiviState(
      pesees: [
        ...autres,
        WeightEntry(date: jour, weightKg: poidsKg),
      ],
      eaux: state.eaux,
      marches: state.marches,
    );
    _sauver();
  }

  /// Ajoute (ou retire, avec [delta] négatif) des verres d'eau aujourd'hui.
  void modifierEau(int delta, {DateTime? date}) {
    final jour = dayOnly(date ?? DateTime.now());
    final actuel = state.eauDuJour(jour);
    final nouveau = (actuel + delta).clamp(0, 30);
    if (nouveau == actuel) return;
    final autres = state.eaux.where((e) => !isSameDay(e.date, jour));
    state = SuiviState(
      pesees: state.pesees,
      eaux: [
        ...autres,
        WaterEntry(date: jour, glasses: nouveau),
      ],
      marches: state.marches,
    );
    _sauver();
  }

  /// Efface pesées, eaux et marches (réglages).
  void viderTout() {
    state = const SuiviState();
    _sauver();
  }

  /// Enregistre une marche de [minutes] minutes, plafonnée à 45 minutes par
  /// jour comme la suggestion de compensation.
  WalkEntry? enregistrerMarche({
    required int minutes,
    bool compensation = false,
    double? poidsKg,
    DateTime? date,
  }) {
    if (minutes <= 0) return null;
    final jour = dayOnly(date ?? DateTime.now());
    final dejaFaites = state.minutesDeMarche(jour);
    final restantes = WalkCompensationCalculator.maxMinutesPerDay - dejaFaites;
    if (restantes <= 0) return null;
    final retenues = minutes > restantes ? restantes : minutes;
    final double poids =
        poidsKg ?? state.dernierPoids ?? ref.read(poidsReferenceProvider);
    final marche = WalkEntry(
      date: jour,
      steps: retenues * WalkCompensationCalculator.stepsPerMinute,
      minutes: retenues,
      kcalBurned: WalkCompensationCalculator.kcalBurned(
        weightKg: poids,
        minutes: retenues,
      ),
      isCompensation: compensation,
    );
    state = SuiviState(
      pesees: state.pesees,
      eaux: state.eaux,
      marches: [...state.marches, marche],
    );
    _sauver();
    return marche;
  }
}

final suiviProvider = NotifierProvider<SuiviController, SuiviState>(
  SuiviController.new,
);

/// Poids utilisé pour les calculs de marche : pesée la plus récente, sinon
/// poids du profil, sinon 70 kg.
final poidsReferenceProvider = Provider<double>((ref) {
  final suivi = ref.watch(suiviProvider);
  return suivi.dernierPoids ?? ref.watch(profilProvider)?.weightKg ?? 70;
});

/// Verres d'eau bus aujourd'hui.
final eauDuJourProvider = Provider<int>(
  (ref) => ref.watch(suiviProvider).eauDuJour(DateTime.now()),
);

/// Objectif d'eau du jour, en verres.
final objectifEauProvider = Provider<int>(
  (ref) => HydrationPlan.verresParJour(ref.watch(poidsReferenceProvider)),
);

/// Pesée du jour, `null` si elle n'a pas encore été faite.
final peseeDuJourProvider = Provider<double?>(
  (ref) => ref.watch(suiviProvider).poidsDuJour(DateTime.now()),
);
