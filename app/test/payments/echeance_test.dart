import 'package:flutter_test/flutter_test.dart';
import 'package:nutrisnap/domain/payments/abonnement.dart';

void main() {
  final aujourdHui = DateTime(2026, 11, 14);

  Abonnement abonnementDans(
    int jours, {
    StatutAbonnement statut = StatutAbonnement.actif,
  }) => Abonnement(
    plan: 'premium_mensuel',
    statut: statut,
    fin: aujourdHui.add(Duration(days: jours)),
  );

  group('échéance', () {
    test('sans abonnement : aucune échéance', () {
      final e = Echeance.evaluer(null, maintenant: aujourdHui);
      expect(e.situation, SituationEcheance.aucun);
      expect(e.afficherBandeau, isFalse);
    });

    test('à 10 jours : rien à signaler', () {
      final e = Echeance.evaluer(abonnementDans(10), maintenant: aujourdHui);
      expect(e.situation, SituationEcheance.loin);
      expect(e.afficherBandeau, isFalse);
    });

    test('à 3 jours : rappel et bandeau', () {
      final e = Echeance.evaluer(abonnementDans(3), maintenant: aujourdHui);
      expect(e.situation, SituationEcheance.proche);
      expect(e.rappelDuJour, isTrue);
      expect(e.afficherBandeau, isTrue);
      expect(e.message, contains('3 jours'));
      expect(e.proposerRenouvellement, isTrue);
    });

    test('à 1 jour : rappel imminent', () {
      final e = Echeance.evaluer(abonnementDans(1), maintenant: aujourdHui);
      expect(e.situation, SituationEcheance.imminent);
      expect(e.rappelDuJour, isTrue);
      expect(e.message, contains('demain'));
    });

    test('le jour même : « aujourd\'hui »', () {
      final e = Echeance.evaluer(abonnementDans(0), maintenant: aujourdHui);
      expect(e.situation, SituationEcheance.imminent);
      expect(e.message, contains('aujourd\'hui'));
    });

    test('période de grâce : accès conservé 2 jours', () {
      final deuxJoursApres = aujourdHui.add(const Duration(days: 2));
      final e = Echeance.evaluer(abonnementDans(0), maintenant: deuxJoursApres);
      expect(e.situation, SituationEcheance.grace);
      expect(e.afficherBandeau, isTrue);
      expect(e.message.toLowerCase(), contains('encore'));
      // Aucun reproche, aucune incitation à la privation.
      expect(e.message.toLowerCase(), isNot(contains('échec')));
    });

    test('après la grâce : retour au gratuit', () {
      final troisJoursApres = aujourdHui.add(const Duration(days: 3));
      final e = Echeance.evaluer(
        abonnementDans(0),
        maintenant: troisJoursApres,
      );
      expect(e.situation, SituationEcheance.expire);
      expect(e.afficherBandeau, isFalse);
    });
  });

  group('économie annuelle', () {
    final mensuel = const Offre(
      id: 'premium_mensuel',
      nom: 'Premium',
      description: '',
      prixFcfa: 1000,
      dureeJours: 30,
      type: TypeOffre.abonnement,
    );
    final annuel = const Offre(
      id: 'premium_annuel',
      nom: 'Premium annuel',
      description: '',
      prixFcfa: 8000,
      dureeJours: 365,
      type: TypeOffre.abonnement,
    );

    test('calcule l\'économie sur 12 mois', () {
      final eco = EconomieAnnuelle(mensuel: mensuel, annuel: annuel);
      expect(eco.economieFcfa, 4000);
      expect(eco.pourcentage, closeTo(33.33, 0.1));
      expect(eco.libelle, contains('4000'));
    });
  });

  group('offres', () {
    test('lit une offre du serveur', () {
      final offre = Offre.fromJson({
        'id': 'pack_scans_50',
        'nom': 'Pack de 50 scans',
        'prix_fcfa': 250,
        'duree_jours': 0,
        'type': 'pack_scans',
        'credits_scans': 50,
        'actif': true,
      });
      expect(offre.estPack, isTrue);
      expect(offre.creditsScans, 50);
      expect(offre.prixFcfa, 250);
    });
  });
}
