/**
 * Edge Function `creer-paiement`
 *
 * L'application envoie : { planId, moyen, telephone?, urlSucces?, urlEchec? }
 * Elle ne connaît ni le prix (lu en base), ni les clés GeniusPay.
 *
 * Réponse : { referenceInterne, urlPaiement, expireLe }
 *
 * Étapes :
 *   1. identifier l'utilisateur (JWT vérifié côté serveur) ;
 *   2. lire l'offre en base et refuser un montant sous le minimum ;
 *   3. écrire une ligne `paiements` en_attente AVANT l'appel (traçabilité) ;
 *   4. appeler GeniusPay via la couche `PaymentProvider` ;
 *   5. enregistrer la référence du prestataire et renvoyer le lien.
 */

import { GeniusPayProvider } from '../_shared/geniuspay.ts';
import { ErreurPaiement, MoyenPaiement } from '../_shared/types.ts';
import {
  CORS,
  clientService,
  env,
  journaliser,
  json,
  masquerNumero,
  referenceInterne,
  utilisateurCourant,
} from '../_shared/supabase.ts';

const MOYENS_VALIDES: MoyenPaiement[] = ['mtn_momo', 'moov_money', 'celtiis', 'carte'];
const MONTANT_MINIMUM = 200;

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  if (req.method !== 'POST') return json({ erreur: 'Méthode non autorisée' }, 405);

  const utilisateur = await utilisateurCourant(req);
  if (!utilisateur) return json({ erreur: 'Authentification requise' }, 401);

  // Un build connecté ne doit pas transformer une configuration incomplète
  // en fausse transaction, ni utiliser par défaut des clés de production.
  if (!Deno.env.get('GENIUSPAY_API_KEY') || !Deno.env.get('GENIUSPAY_API_SECRET') ||
      !Deno.env.get('GENIUSPAY_WEBHOOK_SECRET')) {
    return json({ erreur: 'Les paiements ne sont pas encore ouverts. Aucun paiement n’a été créé.' }, 503);
  }

  // Les abonnements NutriSnap sont des fonctionnalités numériques. Avant une
  // publication Google Play / App Store, vérifier les règles en vigueur, les
  // storefronts et les exceptions applicables. Un lien web externe n'est pas
  // autorisé universellement et ne remplace pas automatiquement leur billing.
  // Sources officielles (revues le 18/11/2026) :
  // https://support.google.com/googleplay/android-developer/answer/9858738
  // https://developer.apple.com/app-store/review/guidelines/#in-app-purchase

  let corps: { planId?: string; moyen?: MoyenPaiement; telephone?: string; urlSucces?: string; urlEchec?: string };
  try {
    const lu = await req.json();
    if (!lu || typeof lu !== 'object' || Array.isArray(lu)) {
      return json({ erreur: 'Objet JSON attendu' }, 400);
    }
    corps = lu;
  } catch {
    return json({ erreur: 'Corps JSON invalide' }, 400);
  }

  const planId = typeof corps.planId === 'string' ? corps.planId.trim() : '';
  const moyen = corps.moyen;
  if (!planId) return json({ erreur: 'planId manquant' }, 400);
  if (!moyen || !MOYENS_VALIDES.includes(moyen)) {
    return json({ erreur: 'Moyen de paiement inconnu' }, 400);
  }
  if (moyen === 'celtiis') return json({ erreur: 'Cet opérateur n’est pas disponible actuellement.' }, 409);
  if (moyen !== 'carte' && (typeof corps.telephone !== 'string' ||
      !/^\+[1-9][0-9]{7,14}$/.test(corps.telephone.replace(/\s/g, '')))) {
    return json({ erreur: 'Renseigne un numéro Mobile Money au format international.' }, 400);
  }

  const admin = clientService();

  const { data: plan, error: erreurPlan } = await admin
    .from('plans')
    .select('id, nom, prix_fcfa, type, duree_jours, actif')
    .eq('id', planId)
    .maybeSingle();

  if (erreurPlan || !plan) return json({ erreur: 'Offre introuvable' }, 404);
  if (!plan.actif) return json({ erreur: 'Cette offre n\'est plus disponible' }, 409);
  if (plan.type === 'essai') {
    return json({ erreur: 'L\'essai gratuit s\'active sans paiement' }, 409);
  }
  if (plan.prix_fcfa < MONTANT_MINIMUM) {
    return json(
      { erreur: 'Montant inférieur au minimum accepté par le prestataire (200 FCFA)' },
      409,
    );
  }

  const idPaiement = crypto.randomUUID();
  const reference = referenceInterne();

  // 3. Ligne en attente AVANT l'appel : si le prestataire répond puis que le
  //    réseau coupe, on garde une trace malgré tout.
  const { error: erreurInsertion } = await admin.from('paiements').insert({
    id: idPaiement,
    utilisateur_id: utilisateur.id,
    plan_ou_pack: plan.id,
    montant: plan.prix_fcfa,
    devise: 'XOF',
    statut: 'en_attente',
    reference_interne: reference,
    moyen_paiement: moyen,
    numero_masque: masquerNumero(corps.telephone),
  });

  if (erreurInsertion) {
    return json({ erreur: 'Impossible d\'enregistrer le paiement' }, 500);
  }

  const fournisseur = new GeniusPayProvider({
    baseUrl: Deno.env.get('GENIUSPAY_BASE_URL') ?? undefined,
    apiKey: env('GENIUSPAY_API_KEY'),
    apiSecret: env('GENIUSPAY_API_SECRET'),
    webhookSecret: Deno.env.get('GENIUSPAY_WEBHOOK_SECRET') ?? 'non-utilise-ici',
  });

  try {
    const paiement = await fournisseur.creerPaiement({
      montantFcfa: plan.prix_fcfa,
      referenceInterne: reference,
      description: `NutriSnap — ${plan.nom}`,
      moyen,
      client: {
        email: utilisateur.email,
        telephone: corps.telephone,
        pays: 'BJ',
      },
      urlSucces: corps.urlSucces,
      urlEchec: corps.urlEchec,
      metadonnees: {
        paiement_id: idPaiement,
        plan: plan.id,
        user_id: utilisateur.id,
      },
    });

    // La fenêtre locale de dix minutes ne prolonge jamais le délai opérateur.
    const echeanceLocale = Date.now() + 10 * 60 * 1000;
    const echeanceOperateur = paiement.expireLe ? Date.parse(paiement.expireLe) : NaN;
    const expireLe = new Date(Number.isFinite(echeanceOperateur)
      ? Math.min(echeanceLocale, echeanceOperateur)
      : echeanceLocale).toISOString();

    await admin
      .from('paiements')
      .update({
        reference_geniuspay: paiement.referenceFournisseur,
        instruction_paiement: {
          url: paiement.urlPaiement,
          expire_le: expireLe,
          moyen,
        },
        expire_le: expireLe,
      })
      .eq('id', idPaiement);

    await journaliser(admin, {
      paiementId: idPaiement,
      utilisateurId: utilisateur.id,
      evenement: 'paiement_cree',
      source: 'edge_function',
      detail: {
        plan: plan.id,
        moyen,
        reference_geniuspay: paiement.referenceFournisseur,
      },
    });

    return json({
      referenceInterne: reference,
      referenceFournisseur: paiement.referenceFournisseur,
      urlPaiement: paiement.urlPaiement,
      expireLe,
      montant: plan.prix_fcfa,
      plan: plan.id,
    }, 201);
  } catch (erreur) {
    const message = erreur instanceof ErreurPaiement
      ? erreur.message
      : 'Le prestataire de paiement est indisponible.';
    const code = erreur instanceof ErreurPaiement ? erreur.code : 'ERREUR_INCONNUE';

    await admin
      .from('paiements')
      .update({ statut: 'echoue' })
      .eq('id', idPaiement)
      .eq('statut', 'en_attente');

    await journaliser(admin, {
      paiementId: idPaiement,
      utilisateurId: utilisateur.id,
      evenement: 'creation_echouee',
      source: 'edge_function',
      detail: { code, message },
    });

    return json({ erreur: message, code, referenceInterne: reference }, 502);
  }
});
