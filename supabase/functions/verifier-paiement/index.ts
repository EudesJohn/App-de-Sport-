/**
 * Edge Function `verifier-paiement`
 *
 * L'application appelle cette fonction après être revenue du paiement, et
 * périodiquement tant que le statut est « en attente » (aucune confiance dans
 * le retour d'URL : seul le serveur interroge GeniusPay).
 *
 * Elle ne fait pas confiance au téléphone : la vérification sert à afficher
 * un état, mais seul le webhook signé est autorisé à activer l'abonnement.
 */

import { GeniusPayProvider } from '../_shared/geniuspay.ts';
import { ErreurPaiement } from '../_shared/types.ts';
import {
  CORS,
  clientService,
  env,
  journaliser,
  json,
  utilisateurCourant,
} from '../_shared/supabase.ts';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  if (req.method !== 'POST') return json({ erreur: 'Méthode non autorisée' }, 405);

  const utilisateur = await utilisateurCourant(req);
  if (!utilisateur) return json({ erreur: 'Authentification requise' }, 401);

  let corps: { referenceInterne?: string };
  try {
    const lu = await req.json();
    if (!lu || typeof lu !== 'object' || Array.isArray(lu)) {
      return json({ erreur: 'Objet JSON attendu' }, 400);
    }
    corps = lu;
  } catch {
    return json({ erreur: 'Corps JSON invalide' }, 400);
  }
  const reference = typeof corps.referenceInterne === 'string'
    ? corps.referenceInterne.trim() : '';
  if (!reference) return json({ erreur: 'referenceInterne manquante' }, 400);

  const admin = clientService();

  const { data: paiement, error } = await admin
    .from('paiements')
    .select(
      'id, utilisateur_id, plan_ou_pack, montant, devise, statut, reference_geniuspay, expire_le, active_le',
    )
    .eq('reference_interne', reference)
    .eq('utilisateur_id', utilisateur.id)
    .maybeSingle();

  if (error || !paiement) return json({ erreur: 'Paiement introuvable' }, 404);

  // Seul le webhook écrit l'état « reussi » et déclenche l'octroi des droits.
  // L'application ne reçoit jamais une confirmation avant cette étape.
  if (paiement.statut === 'reussi' && paiement.active_le) {
    return json(await etatFinal(admin, paiement, 'reussi'));
  }

  const expire = paiement.expire_le ? new Date(paiement.expire_le).getTime() : 0;
  if (paiement.statut === 'en_attente' && expire && expire < Date.now()) {
    await admin
      .from('paiements')
      .update({ statut: 'expire' })
      .eq('id', paiement.id)
      .eq('statut', 'en_attente');
    await journaliser(admin, {
      paiementId: paiement.id,
      utilisateurId: utilisateur.id,
      evenement: 'paiement_expire',
      source: 'edge_function',
      detail: { reference_interne: reference },
    });
    return json({ statut: 'expire', message: 'Le délai de paiement est dépassé.' });
  }

  // Création qui n'a jamais abouti chez le prestataire.
  if (!paiement.reference_geniuspay) {
    return json({
      statut: paiement.statut,
      message: 'Le paiement n\'a pas été initié. Réessaie.',
    });
  }

  const fournisseur = new GeniusPayProvider({
    baseUrl: Deno.env.get('GENIUSPAY_BASE_URL') ?? undefined,
    apiKey: env('GENIUSPAY_API_KEY'),
    apiSecret: env('GENIUSPAY_API_SECRET'),
    webhookSecret: Deno.env.get('GENIUSPAY_WEBHOOK_SECRET') ?? 'non-utilise-ici',
  });

  let etat;
  try {
    etat = await fournisseur.verifierStatut(paiement.reference_geniuspay);
  } catch (erreur) {
    const message = erreur instanceof ErreurPaiement
      ? erreur.message
      : 'Vérification impossible pour le moment.';
    return json({ statut: 'en_attente', message, reessayer: true }, 503);
  }

  // Le montant payé doit correspondre exactement à l'offre commandée.
  if (etat.statut === 'reussi' && (!Number.isSafeInteger(etat.montant) ||
      etat.montant !== paiement.montant || etat.devise !== paiement.devise ||
      etat.referenceFournisseur !== paiement.reference_geniuspay)) {
    await journaliser(admin, {
      paiementId: paiement.id,
      utilisateurId: utilisateur.id,
      evenement: 'montant_incorrect',
      source: 'edge_function',
      detail: { attendu: paiement.montant, recu: etat.montant },
    });
    return json(
      {
        statut: 'en_attente',
        erreur: 'MONTANT_INCORRECT',
        message: 'Le montant reçu ne correspond pas à l\'offre. Contacte le support.',
      },
      409,
    );
  }

  if (etat.statut === 'reussi') {
    await journaliser(admin, {
      paiementId: paiement.id,
      utilisateurId: utilisateur.id,
      evenement: 'paiement_reussi_en_attente_webhook',
      source: 'edge_function',
      detail: { plan: paiement.plan_ou_pack },
    });

    return json({
      statut: 'en_attente',
      message: 'Paiement reçu. L’offre sera activée après confirmation sécurisée du serveur.',
      reessayer: true,
    });
  }

  if (etat.statut === 'echoue' || etat.statut === 'expire') {
    await admin
      .from('paiements')
      .update({ statut: etat.statut, verifie_le: new Date().toISOString() })
      .eq('id', paiement.id)
      .neq('statut', 'reussi');
    await journaliser(admin, {
      paiementId: paiement.id,
      utilisateurId: utilisateur.id,
      evenement: `paiement_${etat.statut}`,
      source: 'edge_function',
      detail: { statut: etat.statut },
    });
    return json({
      statut: etat.statut,
      message: etat.statut === 'expire'
        ? 'Le paiement a expiré. Tu peux réessayer.'
        : 'Le paiement n\'a pas abouti. Tu peux réessayer.',
    });
  }

  return json({
    statut: 'en_attente',
    message: 'En attente de confirmation de l\'opérateur.',
    reessayer: true,
  });
});

async function etatFinal(
  admin: ReturnType<typeof clientService>,
  paiement: { utilisateur_id: string; plan_ou_pack: string; id: string },
  statut: string,
) {
  const { data: abonnement } = await admin
    .from('abonnements')
    .select('plan, statut, fin')
    .eq('utilisateur_id', paiement.utilisateur_id)
    .in('statut', ['essai', 'actif'])
    .maybeSingle();

  return {
    statut,
    plan: abonnement?.plan ?? paiement.plan_ou_pack,
    fin: abonnement?.fin ?? null,
  };
}
