/**
 * Tests de l'implémentation GeniusPay (aucun réseau : `fetch` est simulé).
 *
 *   deno test supabase/functions/_shared/geniuspay_test.ts
 */

import {
  assertEquals,
  assertRejects,
  assertStrictEquals,
} from 'jsr:@std/assert@1';
import { GeniusPayProvider, normaliserStatut } from './geniuspay.ts';
import { ErreurPaiement } from './types.ts';

const SECRET_WEBHOOK = 'whsec_test_123';

interface AppelCapture {
  url: string;
  method: string;
  headers: Record<string, string>;
  body: Record<string, unknown> | null;
}

function fournisseur(options: {
  reponse?: unknown;
  statutHttp?: number;
  appels?: AppelCapture[];
  maintenant?: () => number;
}) {
  const fetchSimule = (async (url: string | URL | Request, init?: RequestInit) => {
    options.appels?.push({
      url: String(url),
      method: init?.method ?? 'GET',
      headers: (init?.headers ?? {}) as Record<string, string>,
      body: init?.body ? JSON.parse(String(init.body)) : null,
    });
    return new Response(JSON.stringify(options.reponse ?? {}), {
      status: options.statutHttp ?? 200,
      headers: { 'Content-Type': 'application/json' },
    });
  }) as typeof fetch;

  return new GeniusPayProvider({
    apiKey: 'pk_sandbox_test',
    apiSecret: 'sk_sandbox_test',
    webhookSecret: SECRET_WEBHOOK,
    fetchImpl: fetchSimule,
    maintenant: options.maintenant,
  });
}

Deno.test('crée un paiement MTN MoMo avec le bon code opérateur', async () => {
  const appels: AppelCapture[] = [];
  const gp = fournisseur({
    appels,
    reponse: {
      success: true,
      data: {
        reference: 'MTX-ABC123',
        payment_url: 'https://geniuspay.ci/pay/MTX-ABC123',
        expires_at: '2026-11-14T23:00:00Z',
      },
    },
  });

  const resultat = await gp.creerPaiement({
    montantFcfa: 1000,
    referenceInterne: 'NUTRI-TEST1',
    description: 'NutriSnap — Premium mensuel',
    moyen: 'mtn_momo',
    client: { telephone: '+22997123456', pays: 'BJ' },
    metadonnees: { user_id: 'u1' },
  });

  assertEquals(resultat.referenceFournisseur, 'MTX-ABC123');
  assertEquals(resultat.urlPaiement, 'https://geniuspay.ci/pay/MTX-ABC123');
  assertEquals(appels.length, 1);
  assertEquals(appels[0].method, 'POST');
  assertEquals(appels[0].url, 'https://geniuspay.ci/api/v1/merchant/payments');
  assertEquals(appels[0].headers['X-API-Key'], 'pk_sandbox_test');
  assertEquals(appels[0].headers['X-API-Secret'], 'sk_sandbox_test');
  assertEquals(appels[0].body?.amount, 1000);
  assertEquals(appels[0].body?.payment_method, 'pawapay');
  assertEquals(appels[0].body?.mmo_provider, 'MTN_MOMO_BEN');
  assertEquals((appels[0].body?.metadata as Record<string, unknown>).reference_interne, 'NUTRI-TEST1');
});

Deno.test('crée un paiement Moov Money', async () => {
  const appels: AppelCapture[] = [];
  const gp = fournisseur({
    appels,
    reponse: { data: { reference: 'MTX-MOOV', payment_url: 'https://x' } },
  });
  await gp.creerPaiement({
    montantFcfa: 300,
    referenceInterne: 'NUTRI-MOOV',
    description: 'Pass semaine',
    moyen: 'moov_money',
  });
  assertEquals(appels[0].body?.mmo_provider, 'MOOV_BEN');
  assertEquals(appels[0].body?.currency, 'XOF');
});

Deno.test('refuse Celtiis, non supporté au Bénin par GeniusPay', async () => {
  const appels: AppelCapture[] = [];
  const gp = fournisseur({ appels });
  const erreur = await assertRejects(
    () =>
      gp.creerPaiement({
        montantFcfa: 1000,
        referenceInterne: 'NUTRI-CELTIIS',
        description: 'Premium',
        moyen: 'celtiis',
      }),
    ErreurPaiement,
  );
  assertEquals((erreur as ErreurPaiement).code, 'MOYEN_NON_SUPPORTE');
  assertEquals(appels.length, 0, 'aucun appel réseau ne doit partir');
});

Deno.test('refuse un montant inférieur au minimum de 200 FCFA', async () => {
  const gp = fournisseur({});
  const erreur = await assertRejects(
    () =>
      gp.creerPaiement({
        montantFcfa: 150,
        referenceInterne: 'NUTRI-PETIT',
        description: 'Produit trop petit',
        moyen: 'mtn_momo',
      }),
    ErreurPaiement,
  );
  assertEquals((erreur as ErreurPaiement).code, 'MONTANT_INVALIDE');
});

Deno.test('lit le statut réel d\'un paiement', async () => {
  const appels: AppelCapture[] = [];
  const gp = fournisseur({
    appels,
    reponse: {
      data: { reference: 'MTX-ABC123', status: 'completed', amount: 1000, currency: 'XOF' },
    },
  });

  const etat = await gp.verifierStatut('MTX-ABC123');
  assertEquals(etat.statut, 'reussi');
  assertEquals(etat.montant, 1000);
  assertEquals(appels[0].method, 'GET');
  assertEquals(appels[0].url, 'https://geniuspay.ci/api/v1/merchant/payments/MTX-ABC123');
});

Deno.test('traduit les statuts du prestataire', () => {
  assertEquals(normaliserStatut('completed'), 'reussi');
  assertEquals(normaliserStatut('PENDING'), 'en_attente');
  assertEquals(normaliserStatut('failed'), 'echoue');
  assertEquals(normaliserStatut('expired'), 'expire');
  assertEquals(normaliserStatut('refunded'), 'rembourse');
  assertEquals(normaliserStatut('autre-chose'), 'inconnu');
});

Deno.test('signature webhook : valide, altérée, expirée', async () => {
  const maintenant = 1_700_000_000_000; // fixe
  const horodatage = String(Math.floor(maintenant / 1000));
  const corps = JSON.stringify({
    event: 'payment.success',
    data: { reference: 'MTX-ABC123', amount: 1000, status: 'completed' },
    environment: 'sandbox',
  });

  const signature = await hmac(SECRET_WEBHOOK, `${horodatage}.${corps}`);
  const entetes = new Headers({
    'x-webhook-signature': signature,
    'x-webhook-timestamp': horodatage,
    'x-webhook-delivery': 'delivery-1',
  });

  const gp = fournisseur({ maintenant: () => maintenant });
  assertStrictEquals(await gp.verifierSignature(entetes, corps), true);

  // Signature altérée
  const fausses = new Headers({
    'x-webhook-signature': signature.replace(/.$/, '0'),
    'x-webhook-timestamp': horodatage,
  });
  assertStrictEquals(await gp.verifierSignature(fausses, corps), false);

  // Corps modifié
  assertStrictEquals(
    await gp.verifierSignature(entetes, corps.replace('1000', '10000')),
    false,
  );

  // Horodatage trop ancien (> 300 s) → rejet anti-rejeu
  const vieux = new Headers({
    'x-webhook-signature': signature,
    'x-webhook-timestamp': String(Number(horodatage) - 400),
  });
  assertStrictEquals(await gp.verifierSignature(vieux, corps), false);

  // En-têtes absents
  assertStrictEquals(await gp.verifierSignature(new Headers(), corps), false);
});

Deno.test('lit un événement webhook normalisé', () => {
  const gp = fournisseur({});
  const corps = JSON.stringify({
    id: 'evt-1',
    event: 'payment.success',
    timestamp: 1735587600,
    data: { reference: 'MTX-ABC123', amount: 1000, status: 'completed' },
    environment: 'sandbox',
  });
  const entetes = new Headers({ 'x-webhook-delivery': 'delivery-42' });

  const evenement = gp.lireEvenement(entetes, corps);
  assertEquals(evenement.idLivraison, 'delivery-42');
  assertEquals(evenement.evenement, 'payment.success');
  assertEquals(evenement.statut, 'reussi');
  assertEquals(evenement.referenceFournisseur, 'MTX-ABC123');
  assertEquals(evenement.montant, 1000);
  assertEquals(evenement.environnement, 'sandbox');
});

async function hmac(secret: string, message: string): Promise<string> {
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
    .map((o) => o.toString(16).padStart(2, '0'))
    .join('');
}
