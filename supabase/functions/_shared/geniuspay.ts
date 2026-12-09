/**
 * Implémentation GeniusPay de `PaymentProvider` (prestataire n°1).
 *
 * Documentation utilisée : https://geniuspay.ci/doc (API Marchand).
 *   POST /api/v1/merchant/payments          → création
 *   GET  /api/v1/merchant/payments/{ref}    → vérification
 *   Webhook : HMAC-SHA256 de `${timestamp}.${corps}`, secret `whsec_…`,
 *   en-têtes X-Webhook-Signature / X-Webhook-Timestamp / X-Webhook-Delivery.
 *
 * Aucune clé n'est jamais exposée au client : ce module ne tourne que dans les
 * Edge Functions.
 */

import {
  CreerPaiementInput,
  ErreurPaiement,
  EvenementWebhook,
  MoyenPaiement,
  PaiementCree,
  PaymentProvider,
  StatutNormalise,
  StatutPaiement,
} from './types.ts';

export interface GeniusPayOptions {
  baseUrl?: string;
  apiKey: string;
  apiSecret: string;
  webhookSecret: string;
  /** Injection de `fetch` pour les tests. */
  fetchImpl?: typeof fetch;
  /** Horloge injectable (anti-rejeu). */
  maintenant?: () => number;
}

/**
 * Codes opérateurs PawaPay documentés pour le Bénin.
 * Celtiis Cash n'y figure pas : l'opérateur est refusé explicitement plutôt que
 * d'envoyer un paiement qui échouera côté prestataire.
 */
export const CODES_OPERATEURS: Record<MoyenPaiement, string | null> = {
  mtn_momo: 'MTN_MOMO_BEN',
  moov_money: 'MOOV_BEN',
  celtiis: null,
  carte: null,
};

const TYPES_PAIEMENT: Record<MoyenPaiement, string> = {
  mtn_momo: 'pawapay',
  moov_money: 'pawapay',
  celtiis: 'pawapay',
  carte: 'card',
};

export class GeniusPayProvider implements PaymentProvider {
  readonly nom = 'geniuspay';

  private readonly baseUrl: string;
  private readonly fetchImpl: typeof fetch;
  private readonly horloge: () => number;

  constructor(private readonly options: GeniusPayOptions) {
    this.baseUrl = (options.baseUrl ?? 'https://geniuspay.ci/api/v1/merchant').replace(/\/$/, '');
    this.fetchImpl = options.fetchImpl ?? fetch;
    this.horloge = options.maintenant ?? (() => Date.now());
  }

  async creerPaiement(input: CreerPaiementInput): Promise<PaiementCree> {
    const code = CODES_OPERATEURS[input.moyen];
    if (input.moyen !== 'carte' && !code) {
      throw new ErreurPaiement(
        'MOYEN_NON_SUPPORTE',
        'Cet opérateur n\'est pas encore disponible chez GeniusPay au Bénin.',
      );
    }
    if (!Number.isFinite(input.montantFcfa) || input.montantFcfa < 200) {
      throw new ErreurPaiement(
        'MONTANT_INVALIDE',
        'Le montant minimum accepté par GeniusPay est de 200 FCFA.',
      );
    }

    const corps: Record<string, unknown> = {
      amount: Math.round(input.montantFcfa),
      currency: input.devise ?? 'XOF',
      description: input.description.slice(0, 500),
      payment_method: TYPES_PAIEMENT[input.moyen],
      metadata: {
        reference_interne: input.referenceInterne,
        ...(input.metadonnees ?? {}),
      },
    };
    if (code) corps.mmo_provider = code;
    if (input.client) {
      corps.customer = {
        ...(input.client.nom ? { name: input.client.nom } : {}),
        ...(input.client.email ? { email: input.client.email } : {}),
        ...(input.client.telephone ? { phone: input.client.telephone } : {}),
        ...(input.client.pays ? { country: input.client.pays } : {}),
      };
    }
    if (input.urlSucces) corps.success_url = input.urlSucces;
    if (input.urlEchec) corps.error_url = input.urlEchec;

    const reponse = await this.appel('POST', '/payments', corps);
    const data = (reponse as { data?: Record<string, unknown> }).data;
    if (!data || typeof data.reference !== 'string') {
      throw new ErreurPaiement(
        'REPONSE_INVALIDE',
        'Réponse de création de paiement illisible.',
        reponse,
      );
    }

    const url = (data.payment_url ?? data.checkout_url) as string | undefined;
    if (!url) {
      throw new ErreurPaiement(
        'REPONSE_INVALIDE',
        'GeniusPay n\'a pas renvoyé de lien de paiement.',
        reponse,
      );
    }

    return {
      referenceFournisseur: data.reference,
      urlPaiement: url,
      expireLe: typeof data.expires_at === 'string' ? data.expires_at : undefined,
      brut: reponse,
    };
  }

  async verifierStatut(referenceFournisseur: string): Promise<StatutPaiement> {
    if (!referenceFournisseur) {
      throw new ErreurPaiement('REPONSE_INVALIDE', 'Référence GeniusPay manquante.');
    }
    const reponse = await this.appel(
      'GET',
      `/payments/${encodeURIComponent(referenceFournisseur)}`,
    );
    const data = (reponse as { data?: Record<string, unknown> }).data;
    if (!data) {
      throw new ErreurPaiement('REPONSE_INVALIDE', 'Paiement introuvable.', reponse);
    }

    return {
      referenceFournisseur: String(data.reference ?? referenceFournisseur),
      statut: normaliserStatut(String(data.status ?? '')),
      montant: Number(data.amount ?? 0),
      devise: String(data.currency ?? 'XOF'),
      moyen: typeof data.payment_method === 'string' ? data.payment_method : undefined,
      brut: reponse,
    };
  }

  async verifierSignature(headers: Headers, corpsBrut: string): Promise<boolean> {
    const signature = headers.get('x-webhook-signature') ?? '';
    const horodatage = headers.get('x-webhook-timestamp') ?? '';
    if (!signature || !horodatage) return false;

    // Anti-rejeu : 5 minutes, comme documenté.
    const envoi = Number.parseInt(horodatage, 10);
    if (!Number.isFinite(envoi)) return false;
    const ecartSecondes = Math.abs(Math.floor(this.horloge() / 1000) - envoi);
    if (ecartSecondes > 300) return false;

    const attendu = await hmacSha256Hex(
      this.options.webhookSecret,
      `${horodatage}.${corpsBrut}`,
    );
    return egalConstant(attendu, signature.toLowerCase());
  }

  lireEvenement(headers: Headers, corpsBrut: string): EvenementWebhook {
    let payload: Record<string, unknown>;
    try {
      payload = JSON.parse(corpsBrut) as Record<string, unknown>;
    } catch {
      throw new ErreurPaiement('REPONSE_INVALIDE', 'Webhook illisible (JSON invalide).');
    }

    const data = (payload.data ?? {}) as Record<string, unknown>;
    const evenement =
      (payload.event as string) ?? headers.get('x-webhook-event') ?? 'inconnu';
    const idLivraison =
      headers.get('x-webhook-delivery') ??
      (payload.id as string) ??
      `${evenement}:${String(data.reference ?? '')}:${String(payload.timestamp ?? '')}`;

    return {
      idLivraison,
      evenement,
      referenceFournisseur:
        typeof data.reference === 'string' ? data.reference : null,
      statut: statutDepuisEvenement(evenement, String(data.status ?? '')),
      montant: data.amount === undefined ? undefined : Number(data.amount),
      environnement: payload.environment === 'sandbox'
        ? 'sandbox'
        : payload.environment === 'live'
        ? 'live'
        : 'inconnu',
      brut: payload,
    };
  }

  private async appel(
    methode: 'GET' | 'POST',
    chemin: string,
    corps?: unknown,
  ): Promise<unknown> {
    let reponse: Response;
    try {
      reponse = await this.fetchImpl(`${this.baseUrl}${chemin}`, {
        method: methode,
        headers: {
          'X-API-Key': this.options.apiKey,
          'X-API-Secret': this.options.apiSecret,
          'Content-Type': 'application/json',
        },
        body: corps === undefined ? undefined : JSON.stringify(corps),
      });
    } catch (erreur) {
      throw new ErreurPaiement(
        'PRESTATAIRE_INDISPONIBLE',
        'GeniusPay est injoignable pour le moment.',
        String(erreur),
      );
    }

    const texte = await reponse.text();
    let json: unknown = null;
    try {
      json = texte ? JSON.parse(texte) : null;
    } catch {
      json = { brut: texte };
    }

    if (!reponse.ok) {
      throw new ErreurPaiement(
        'PRESTATAIRE_INDISPONIBLE',
        `GeniusPay a refusé la requête (HTTP ${reponse.status}).`,
        json,
      );
    }
    return json;
  }
}

/** Traduction des statuts GeniusPay vers nos statuts internes. */
export function normaliserStatut(statut: string): StatutNormalise {
  switch (statut.toLowerCase()) {
    case 'completed':
    case 'success':
    case 'successful':
    case 'paid':
      return 'reussi';
    case 'pending':
    case 'processing':
    case 'initiated':
      return 'en_attente';
    case 'failed':
    case 'error':
    case 'cancelled':
    case 'canceled':
      return 'echoue';
    case 'expired':
      return 'expire';
    case 'refunded':
      return 'rembourse';
    default:
      return 'inconnu';
  }
}

export function statutDepuisEvenement(
  evenement: string,
  statutBrut = '',
): StatutNormalise {
  switch (evenement) {
    case 'payment.success':
      return 'reussi';
    case 'payment.failed':
      return 'echoue';
    case 'payment.cancelled':
      return 'echoue';
    case 'payment.expired':
      return 'expire';
    case 'payment.refunded':
      return 'rembourse';
    case 'payment.initiated':
      return 'en_attente';
    default:
      return normaliserStatut(statutBrut);
  }
}

async function hmacSha256Hex(secret: string, message: string): Promise<string> {
  const cle = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const signature = await crypto.subtle.sign(
    'HMAC',
    cle,
    new TextEncoder().encode(message),
  );
  return Array.from(new Uint8Array(signature))
    .map((octet) => octet.toString(16).padStart(2, '0'))
    .join('');
}

/** Comparaison à durée constante (évite de fuiter la signature octet par octet). */
function egalConstant(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let difference = 0;
  for (let i = 0; i < a.length; i++) {
    difference |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return difference === 0;
}
