/**
 * Active une seule fois l'essai Premium, lié au compte authentifié.
 * Aucun client ne peut choisir l'utilisateur, le plan ou la durée.
 */
import { CORS, clientService, json, utilisateurCourant } from '../_shared/supabase.ts';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  if (req.method !== 'POST') return json({ erreur: 'Méthode non autorisée' }, 405);

  const utilisateur = await utilisateurCourant(req);
  if (!utilisateur) return json({ erreur: 'Authentification requise' }, 401);

  const admin = clientService();
  const { data, error } = await admin.rpc('demarrer_essai', {
    p_utilisateur: utilisateur.id,
  });
  if (error) {
    const dejaUtilise = error.message.includes('ESSAI_DEJA_UTILISE');
    return json(
      { erreur: dejaUtilise ? 'Tu as déjà utilisé ton essai gratuit.' : 'Essai indisponible.' },
      dejaUtilise ? 409 : 500,
    );
  }
  if (!data) return json({ erreur: 'Essai indisponible.' }, 500);

  const abonnement = Array.isArray(data) ? data[0] : data;
  return json({ fin: abonnement.fin, plan: abonnement.plan });
});
