/// File d'attente de synchronisation hors ligne (étape 6).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrisnap/domain/sync/outbox.dart';

EntreeOutbox _entree(String id, EntiteSync entite, DateTime creeLe) =>
    EntreeOutbox(
      id: id,
      entite: entite,
      entiteId: id,
      payload: const {'v': 1},
      creeLe: creeLe,
    );

void main() {
  final base = DateTime(2026, 11, 15, 8);

  test('une écriture en attente est enregistrée une seule fois', () {
    final outbox = Outbox.vide.enregistrer(
      entite: EntiteSync.repas,
      entiteId: 'repas_1',
      payload: const {'kcal': 540},
      creeLe: base,
    );

    expect(outbox.tailleEnAttente, 1);
    expect(outbox.enAttente.first.payload['kcal'], 540);
  });

  test(
    'la même entité hors ligne ne part qu\'une fois, avec la dernière valeur',
    () {
      final outbox = Outbox.vide
          .enregistrer(
            entite: EntiteSync.profil,
            entiteId: 'profil_local',
            payload: const {'poids': 74.0},
            creeLe: base,
          )
          .enregistrer(
            entite: EntiteSync.profil,
            entiteId: 'profil_local',
            payload: const {'poids': 73.5},
            creeLe: base.add(const Duration(minutes: 5)),
          );

      expect(outbox.tailleEnAttente, 1);
      expect(outbox.entries.single.payload['poids'], 73.5);
      expect(outbox.entries.single.creeLe, base);
    },
  );

  test('le lot part dans l\'ordre chronologique, plafonné', () {
    final outbox = Outbox(
      entries: [
        _entree('c', EntiteSync.eau, base.add(const Duration(hours: 2))),
        _entree('a', EntiteSync.repas, base),
        _entree('b', EntiteSync.marche, base.add(const Duration(hours: 1))),
      ],
    );

    expect(outbox.prochainLot(taille: 2).map((e) => e.id), ['a', 'b']);
  });

  test(
    'après cinq échecs une entrée est bloquée et sort des prochains lots',
    () {
      var outbox = Outbox.vide.enregistrer(
        entite: EntiteSync.repas,
        entiteId: 'repas_1',
        payload: const {},
        creeLe: base,
      );
      final id = outbox.entries.single.id;

      for (var i = 0; i < Outbox.tentativesMax; i++) {
        outbox = outbox.marquerEchec([id], 'Réseau indisponible');
      }

      expect(outbox.enAttente, isEmpty);
      expect(outbox.bloquees, hasLength(1));
      expect(outbox.bloquees.single.derniereErreur, 'Réseau indisponible');
      expect(outbox.prochainLot(), isEmpty);
      // Elle reste comptée tant qu'elle n'est pas envoyée : rien n'est perdu.
      expect(outbox.tailleEnAttente, 1);
    },
  );

  test('un envoi réussi sort de la file d\'attente', () {
    final outbox = Outbox.vide
        .enregistrer(
          entite: EntiteSync.marche,
          entiteId: 'marche_1',
          payload: const {},
          creeLe: base,
        )
        .marquerEnvoye(['marche_1:${base.microsecondsSinceEpoch}'], base);

    expect(outbox.tailleEnAttente, 0);
    expect(outbox.envoyees, hasLength(1));
    expect(outbox.prochainLot(), isEmpty);
  });

  test('les entrées envoyées sont purgées après sept jours', () {
    final entree = _entree(
      'repas_1',
      EntiteSync.repas,
      base,
    ).copyWith(envoyeLe: base);
    final outbox = Outbox(entries: [entree]);

    expect(
      outbox.purger(maintenant: base.add(const Duration(days: 6))).entries,
      hasLength(1),
    );
    expect(
      outbox.purger(maintenant: base.add(const Duration(days: 8))).entries,
      isEmpty,
    );
  });

  test('une entrée corrompue est ignorée à la relecture', () {
    final outbox = Outbox.fromJson([
      {'entiere': 'inconnue'},
      _entree('repas_1', EntiteSync.repas, base).toJson(),
    ]);

    expect(outbox.entries, hasLength(1));
    expect(outbox.entries.single.entite, EntiteSync.repas);
  });
}
