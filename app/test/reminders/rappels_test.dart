/// Rappels in-app : heure suivante, ordre, sérialisation (étape 6).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:nutrisnap/domain/reminders/rappels.dart';

void main() {
  group('Rappel', () {
    test('tombe aujourd\'hui si l\'heure n\'est pas passée', () {
      final rappel = Rappel.parDefaut(RappelType.dejeuner); // 12:30
      final quand = rappel.prochaineOccurrence(DateTime(2026, 11, 15, 9));

      expect(quand, DateTime(2026, 11, 15, 12, 30));
    });

    test('tombe demain si l\'heure est passée', () {
      final rappel = Rappel.parDefaut(RappelType.petitDejeuner); // 7:30
      final quand = rappel.prochaineOccurrence(DateTime(2026, 11, 15, 9));

      expect(quand, DateTime(2026, 11, 16, 7, 30));
    });

    test('l\'heure s\'affiche sur deux chiffres', () {
      const rappel = Rappel(type: RappelType.eau, heure: 7, minute: 5);

      expect(rappel.heureText, '07:05');
      expect(rappel.libelle, 'De l\'eau · 07:05');
    });
  });

  group('PreferencesRappels', () {
    test('les trois repas sont actifs par défaut, l\'eau est proposée', () {
      final prefs = PreferencesRappels.parDefaut;

      expect(prefs.rappelsActifs, hasLength(3));
      expect(prefs.pour(RappelType.eau)?.actif, isFalse);
      expect(prefs.aDesRappelsActifs, isTrue);
    });

    test('les prochains rappels sont triés et couvrent deux jours', () {
      final prefs = PreferencesRappels.parDefaut;
      final prochaines = prefs.prochaines(depuis: DateTime(2026, 11, 15, 13));

      expect(prochaines, hasLength(6));
      for (var i = 1; i < prochaines.length; i++) {
        expect(prochaines[i].quand.isBefore(prochaines[i - 1].quand), isFalse);
      }
      expect(prochaines.first.rappel.type, RappelType.diner);
    });

    test('l\'interrupteur général coupe sans oublier les rappels', () {
      final coupees = PreferencesRappels.parDefaut.avecActifs(false);

      expect(coupees.rappelsActifs, isEmpty);
      expect(coupees.aDesRappelsActifs, isFalse);
      expect(coupees.prochaines(depuis: DateTime(2026, 11, 15)), isEmpty);
      expect(coupees.pour(RappelType.dejeuner)?.actif, isTrue);
    });

    test('modifier un rappel remplace le même type', () {
      final prefs = PreferencesRappels.parDefaut.avec(
        Rappel.parDefaut(RappelType.dejeuner).copyWith(heure: 13, minute: 15),
      );

      expect(prefs.pour(RappelType.dejeuner)?.heureText, '13:15');
      expect(prefs.rappels, hasLength(4));
    });

    test('sérialisation aller-retour', () {
      final prefs = PreferencesRappels.parDefaut.avecActifs(false);
      final relues = PreferencesRappels.fromJson(prefs.toJson());

      expect(relues.actifs, isFalse);
      expect(relues.rappels, hasLength(4));
      expect(relues.pour(RappelType.diner)?.heureText, '19:30');
    });

    test('des préférences vides reviennent aux valeurs par défaut', () {
      final relues = PreferencesRappels.fromJson({
        'rappels': [],
        'actifs': true,
      });

      expect(relues.rappels, hasLength(4));
    });
  });
}
