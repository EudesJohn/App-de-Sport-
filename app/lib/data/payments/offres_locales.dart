/// Copie locale des offres, utilisée quand le serveur n'est pas joignable.
///
/// Les prix de vérité vivent dans la table `plans` ; ce fichier n'est qu'un
/// cache de secours pour que l'écran des offres s'affiche hors ligne. Il est
/// aligné sur la migration `20261114000002_abonnements.sql`.
library;

import '../../domain/payments/abonnement.dart';

const List<Offre> offresParDefaut = [
  Offre(
    id: 'gratuit',
    nom: 'Gratuit',
    description: '3 scans photo par jour, 10 recettes au total',
    prixFcfa: 0,
    dureeJours: 0,
    type: TypeOffre.abonnement,
  ),
  Offre(
    id: 'premium_mensuel',
    nom: 'Premium',
    description: '15 scans/jour, toutes les recettes, liste de courses',
    prixFcfa: 1000,
    dureeJours: 30,
    type: TypeOffre.abonnement,
  ),
  Offre(
    id: 'premium_annuel',
    nom: 'Premium annuel',
    description: 'Premium pendant 12 mois',
    prixFcfa: 8000,
    dureeJours: 365,
    type: TypeOffre.abonnement,
  ),
  Offre(
    id: 'premium_plus_mensuel',
    nom: 'Premium Plus',
    description: 'Scans illimités, 20 recettes IA/jour, 4 profils famille',
    prixFcfa: 2000,
    dureeJours: 30,
    type: TypeOffre.abonnement,
  ),
  Offre(
    id: 'premium_plus_annuel',
    nom: 'Premium Plus annuel',
    description: 'Premium Plus pendant 12 mois',
    prixFcfa: 16000,
    dureeJours: 365,
    type: TypeOffre.abonnement,
  ),
  Offre(
    id: 'pass_semaine',
    nom: 'Pass semaine',
    description: 'Premium pendant 7 jours',
    prixFcfa: 300,
    dureeJours: 7,
    type: TypeOffre.pass,
  ),
  Offre(
    id: 'pack_scans_50',
    nom: 'Pack de 50 scans',
    description: '50 analyses photo, sans limite de durée',
    prixFcfa: 250,
    dureeJours: 0,
    type: TypeOffre.packScans,
    creditsScans: 50,
  ),
];

/// Moyens de paiement proposés.
///
/// Celtiis Cash n'est **pas** proposé par GeniusPay au Bénin (documentation du
/// 14/11/2026) : l'option est affichée désactivée plutôt que de laisser
/// l'utilisateur échouer sur un paiement impossible.
enum MoyenPaiementUi { mtn, moov, celtiis, carte }

extension MoyenPaiementUiLibelle on MoyenPaiementUi {
  String get libelle => switch (this) {
    MoyenPaiementUi.mtn => 'MTN Mobile Money',
    MoyenPaiementUi.moov => 'Moov Money',
    MoyenPaiementUi.celtiis => 'Celtiis Cash',
    MoyenPaiementUi.carte => 'Carte bancaire',
  };

  String get codeServeur => switch (this) {
    MoyenPaiementUi.mtn => 'mtn_momo',
    MoyenPaiementUi.moov => 'moov_money',
    MoyenPaiementUi.celtiis => 'celtiis',
    MoyenPaiementUi.carte => 'carte',
  };

  bool get disponible => this != MoyenPaiementUi.celtiis;
}
