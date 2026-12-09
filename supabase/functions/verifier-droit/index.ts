/**
 * Edge Function `verifier-droit`
 *
 * Point d'entrée unique pour toute fonctionnalité limitée : scan photo,
 * recette IA, recherche « mes vivres », consultation de recette.
 * Elle consomme le droit et renvoie `autorise` + un message clair.
 *
 * L'identifiant vient du JWT vérifié, jamais du corps de la requête : un client
 * ne peut pas consommer le quota d'un autre.
 */

import { clientService, CORS, json, utilisateurCourant } from '../_shared/supabase.ts';

const FONCTIONNALITES = [
  'scan_photo',
  'recette_ia',
  'recherche_vivres',
  'recette_consultee',
  'liste_courses',
  'version_allegee',
  'bilan_hebdo',
  'suivi_nutriments',
  'plan_repas_7j',
  'profil_famille',
] as const;

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  if (req.method !== 'POST') return json({ erreur: 'Méthode non autorisée' }, 405);

  const utilisateur = await utilisateurCourant(req);
  if (!utilisateur) return json({ erreur: 'Authentification requise' }, 401);

  let corps: { fonctionnalite?: string; quantite?: number };
  try {
    const lu = await req.json();
    if (!lu || typeof lu !== 'object' || Array.isArray(lu)) {
      return json({ erreur: 'Objet JSON attendu' }, 400);
    }
    corps = lu;
  } catch {
    return json({ erreur: 'Corps JSON invalide' }, 400);
  }

  const fonctionnalite = corps.fonctionnalite;
  if (!fonctionnalite || !FONCTIONNALITES.includes(fonctionnalite as typeof FONCTIONNALITES[number])) {
    return json({ erreur: 'Fonctionnalité inconnue' }, 400);
  }

  if (corps.quantite !== undefined && (typeof corps.quantite !== 'number' ||
      !Number.isSafeInteger(corps.quantite) || corps.quantite < 1 || corps.quantite > 10)) {
    return json({ erreur: 'Quantité invalide' }, 400);
  }
  const quantite = corps.quantite ?? 1;
  const admin = clientService();

  const { data, error } = await admin.rpc('consommer_droit', {
    p_utilisateur: utilisateur.id,
    p_fonctionnalite: fonctionnalite,
    p_quantite: quantite,
  });

  if (error) {
    return json({ erreur: 'Vérification impossible' }, 500);
  }

  // `consommer_droit` renvoie une table : une seule ligne.
  const ligne = Array.isArray(data) ? data[0] : data;
  if (!ligne) return json({ erreur: 'Réponse vide' }, 500);

  return json({
    autorise: ligne.autorise,
    plan: ligne.plan,
    fonctionnalite,
    utiliseJour: Number(ligne.utilise_jour ?? 0),
    limiteJour: ligne.limite_jour === null ? null : Number(ligne.limite_jour),
    source: ligne.source,
    scansRestants: Number(ligne.scans_restants ?? 0),
    message: ligne.message,
  });
});
