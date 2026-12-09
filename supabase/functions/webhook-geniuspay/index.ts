/**
 * Edge Function `webhook-geniuspay`
 *
 * Seul chemin par lequel un abonnement peut être activé sans que l'appelant
 * soit l'utilisateur. Défenses, dans l'ordre :
 *
 *   1. signature HMAC-SHA256 vérifiée sur le CORPS BRUT (jamais le JSON
 *      reformaté) + anti-rejeu de 5 minutes ;
 *   2. idempotence par `X-Webhook-Delivery` : un doublon est reconnu et ignoré
 *      (clé primaire de `webhooks_recus`) ;
 *   3. re-vérification du statut réel auprès de GeniusPay (le webhook n'est
 *      qu'une notification, pas une preuve) ;
 *   4. contrôle du montant et de la référence avant activation ;
 *   5. `activer_abonnement()` qui refuse de traiter deux fois le même paiement.
 *
 * Réponses : 200 dès que l'événement est traité ou inutile (évite les renvois
 * en boucle), 401 si la signature est invalide, 500 seulement si on veut un
 * nouvel essai.
 */

import { GeniusPayProvider } from '../_shared/geniuspay.ts';
import { clientService, env, journaliser, json } from '../_shared/supabase.ts';

Deno.serve(async (req) => {
  if (req.method !== 'POST') return json({ erreur: 'Méthode non autorisée' }, 405);

  // Rejeter immédiatement les requêtes non signées, même si le marchand n'a
  // pas encore configuré ses secrets GeniusPay.
  if (!req.headers.get('x-webhook-signature') ||
      !req.headers.get('x-webhook-timestamp')) {
    return json({ erreur: 'Signature requise' }, 401);
  }
  if (!Deno.env.get('GENIUSPAY_WEBHOOK_SECRET') ||
      !Deno.env.get('GENIUSPAY_API_KEY') || !Deno.env.get('GENIUSPAY_API_SECRET')) {
    return json({ erreur: 'Paiements non configurés' }, 503);
  }

  // 1. Corps brut indispensable pour la signature.
  const corpsBrut = await req.text();
  if (!corpsBrut) return json({ erreur: 'Corps vide' }, 400);

  const fournisseur = new GeniusPayProvider({
    baseUrl: Deno.env.get('GENIUSPAY_BASE_URL') ?? undefined,
    apiKey: env('GENIUSPAY_API_KEY'),
    apiSecret: env('GENIUSPAY_API_SECRET'),
    webhookSecret: env('GENIUSPAY_WEBHOOK_SECRET'),
  });

  const signatureValide = await fournisseur.verifierSignature(req.headers, corpsBrut);
  if (!signatureValide) {
    // Ne pas écrire les requêtes non authentifiées : un tiers ne peut pas
    // remplir le journal ni réserver l'identifiant d'une livraison légitime.
    return json({ erreur: 'Signature invalide' }, 401);
  }

  let evenement;
  try {
    evenement = fournisseur.lireEvenement(req.headers, corpsBrut);
  } catch {
    return json({ erreur: 'Webhook invalide' }, 400);
  }
  const environnement = Deno.env.get('GENIUSPAY_ENVIRONMENT') ?? 'sandbox';
  if (evenement.environnement !== environnement) {
    return json({ erreur: 'Environnement de paiement incorrect' }, 401);
  }
  const admin = clientService();

  // Bail atomique : un seul worker peut traiter une livraison à la fois.
  // Une livraison non finalisée est récupérable après expiration du bail.
  const { data: reclame, error: erreurReclamation } = await admin.rpc(
    'reclamer_webhook',
    {
      p_delivery_id: evenement.idLivraison,
      p_evenement: evenement.evenement,
      p_reference: evenement.referenceFournisseur,
    },
  );
  if (erreurReclamation) return json({ erreur: 'reclamation_impossible' }, 500);
  if (!reclame) {
    const { data: livraison, error } = await admin.from('webhooks_recus')
      .select('traite').eq('delivery_id', evenement.idLivraison).maybeSingle();
    // Ne pas acquitter un worker encore en cours : si celui-ci échoue, le
    // prestataire doit continuer ses tentatives et ne pas perdre l'événement.
    if (!error && livraison?.traite) return json({ statut: 'deja_traite' }, 200);
    return json({ statut: 'traitement_en_cours', reessayer: true }, 503);
  }

  try {
    // Événements sans effet sur l'abonnement : on acquitte proprement.
    if (!evenement.referenceFournisseur) {
      await marquerTraite(admin, evenement.idLivraison);
      return json({ statut: 'ignore' }, 200);
    }

    const { data: paiement } = await admin
      .from('paiements')
      .select('id, utilisateur_id, plan_ou_pack, montant, devise, statut, reference_geniuspay')
      .eq('reference_geniuspay', evenement.referenceFournisseur)
      .maybeSingle();

    if (!paiement) {
      await marquerEchec(admin, evenement.idLivraison, 'paiement_inconnu');
      return json({ statut: 'paiement_inconnu' }, 500);
    }

    await admin
      .from('paiements')
      .update({ webhook_recu_le: new Date().toISOString() })
      .eq('id', paiement.id);

    // 3. On ne croit pas le webhook : on redemande l'état réel.
    const etat = await fournisseur.verifierStatut(evenement.referenceFournisseur);

    if (etat.statut === 'reussi') {
      // 4. Le montant doit correspondre à l'offre commandée.
      if (!Number.isSafeInteger(etat.montant) || etat.montant !== paiement.montant ||
          etat.devise !== paiement.devise ||
          etat.referenceFournisseur !== paiement.reference_geniuspay ||
          paiement.statut === 'rembourse') {
        await journaliser(admin, {
          paiementId: paiement.id,
          utilisateurId: paiement.utilisateur_id,
          evenement: 'webhook_montant_incorrect',
          source: 'geniuspay',
          detail: { attendu: paiement.montant, recu: etat.montant },
        });
        await marquerTraite(admin, evenement.idLivraison, 'montant_incorrect');
        return json({ statut: 'montant_incorrect' }, 200);
      }

      await admin
        .from('paiements')
        .update({ statut: 'reussi', verifie_le: new Date().toISOString() })
        .eq('id', paiement.id)
        .neq('statut', 'reussi')
        .neq('statut', 'rembourse');

      // 5. Activation idempotente (le paiement ne peut pas être appliqué deux fois).
      const { error: erreurActivation } = await admin.rpc('activer_abonnement', {
        p_paiement_id: paiement.id,
      });

      if (erreurActivation) {
        await marquerEchec(admin, evenement.idLivraison, 'activation_echouee');
        await journaliser(admin, {
          paiementId: paiement.id,
          utilisateurId: paiement.utilisateur_id,
          evenement: 'webhook_activation_echouee',
          source: 'geniuspay',
          detail: { message: erreurActivation.message },
        });
        // 500 : GeniusPay réessaiera, et l'activation est rejouable sans risque.
        return json({ erreur: 'activation_echouee' }, 500);
      }

      await journaliser(admin, {
        paiementId: paiement.id,
        utilisateurId: paiement.utilisateur_id,
        evenement: 'webhook_activation',
        source: 'geniuspay',
        detail: { plan: paiement.plan_ou_pack, evenement: evenement.evenement },
      });
      await marquerTraite(admin, evenement.idLivraison);
      return json({ statut: 'active' }, 200);
    }

    if (etat.statut === 'echoue' || etat.statut === 'expire') {
      await admin
        .from('paiements')
        .update({ statut: etat.statut, verifie_le: new Date().toISOString() })
        .eq('id', paiement.id)
        .in('statut', ['en_attente']);
      await journaliser(admin, {
        paiementId: paiement.id,
        utilisateurId: paiement.utilisateur_id,
        evenement: `webhook_${etat.statut}`,
        source: 'geniuspay',
      });
      await marquerTraite(admin, evenement.idLivraison);
      return json({ statut: etat.statut }, 200);
    }

    await marquerTraite(admin, evenement.idLivraison, 'en_attente');
    return json({ statut: 'en_attente' }, 200);
  } catch (erreur) {
    await marquerEchec(
      admin,
      evenement.idLivraison,
      erreur instanceof Error ? erreur.message : 'erreur_inconnue',
    );
    // 500 : on préfère un nouvel envoi à un événement perdu.
    return json({ erreur: 'traitement_impossible' }, 500);
  }
});

async function marquerTraite(
  admin: ReturnType<typeof clientService>,
  deliveryId: string,
  erreur?: string,
): Promise<void> {
  const { error } = await admin.rpc('finaliser_webhook', {
    p_delivery_id: deliveryId,
    p_erreur: erreur ?? null,
  });
  if (error) throw new Error('WEBHOOK_FINALISATION_ECHOUEE');
}

async function marquerEchec(
  admin: ReturnType<typeof clientService>,
  deliveryId: string,
  erreur: string,
): Promise<void> {
  const { error } = await admin.rpc('finaliser_webhook', {
    p_delivery_id: deliveryId,
    p_erreur: erreur.slice(0, 500),
  });
  if (error) throw new Error('WEBHOOK_LIBERATION_ECHOUEE');
}
