/**
 * Couche d'abstraction de paiement.
 *
 * Tout le reste du projet (fonctions `creer-paiement`, `verifier-paiement`,
 * webhook, écrans Flutter) ne connaît que ces types. Changer de prestataire
 * (KKiaPay, FedaPay, CinetPay) revient à écrire une nouvelle implémentation de
 * `PaymentProvider` et à changer une variable d'environnement.
 */

export type MoyenPaiement = 'mtn_momo' | 'moov_money' | 'celtiis' | 'carte';

/** Statut normalisé, indépendant du vocabulaire du prestataire. */
export type StatutNormalise =
  | 'en_attente'
  | 'reussi'
  | 'echoue'
  | 'expire'
  | 'rembourse'
  | 'inconnu';

export interface ClientPaiement {
  nom?: string;
  email?: string;
  /** Format international (+229…). */
  telephone?: string;
  /** ISO2 : BJ, CI, SN… */
  pays?: string;
}

export interface CreerPaiementInput {
  /** Montant en FCFA (entier). */
  montantFcfa: number;
  devise?: 'XOF' | 'EUR' | 'USD';
  /** Notre référence, unique, transmise au prestataire. */
  referenceInterne: string;
  description: string;
  moyen: MoyenPaiement;
  client?: ClientPaiement;
  urlSucces?: string;
  urlEchec?: string;
  metadonnees?: Record<string, string | number>;
}

export interface PaiementCree {
  referenceFournisseur: string;
  urlPaiement: string;
  /** Date d'expiration annoncée par le prestataire (ISO 8601). */
  expireLe?: string;
  /** Réponse brute, conservée pour le support (jamais affichée telle quelle). */
  brut: unknown;
}

export interface StatutPaiement {
  referenceFournisseur: string;
  statut: StatutNormalise;
  montant: number;
  devise: string;
  moyen?: string;
  brut: unknown;
}

export interface EvenementWebhook {
  /** Identifiant de livraison, clé d'idempotence. */
  idLivraison: string;
  evenement: string;
  referenceFournisseur: string | null;
  statut: StatutNormalise;
  montant?: number;
  environnement: 'sandbox' | 'live' | 'inconnu';
  brut: unknown;
}

export interface PaymentProvider {
  readonly nom: string;

  /** Crée un paiement chez le prestataire et renvoie le lien à ouvrir. */
  creerPaiement(input: CreerPaiementInput): Promise<PaiementCree>;

  /** Relit l'état réel d'un paiement chez le prestataire (source de vérité). */
  verifierStatut(referenceFournisseur: string): Promise<StatutPaiement>;

  /** Vérifie la signature d'un webhook (HMAC + anti-rejeu). */
  verifierSignature(headers: Headers, corpsBrut: string): Promise<boolean>;

  /** Extrait un événement normalisé du webhook (après vérification). */
  lireEvenement(headers: Headers, corpsBrut: string): EvenementWebhook;
}

/** Erreur métier renvoyée telle quelle à l'application. */
export class ErreurPaiement extends Error {
  constructor(
    readonly code:
      | 'MOYEN_NON_SUPPORTE'
      | 'MONTANT_INVALIDE'
      | 'PRESTATAIRE_INDISPONIBLE'
      | 'REPONSE_INVALIDE'
      | 'SIGNATURE_INVALIDE'
      | 'HORODATAGE_INVALIDE',
    message: string,
    readonly detail?: unknown,
  ) {
    super(message);
    this.name = 'ErreurPaiement';
  }
}
