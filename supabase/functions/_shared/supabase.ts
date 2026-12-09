/**
 * Utilitaires communs aux Edge Functions : clients Supabase, CORS, réponses,
 * masquage des numéros et références internes.
 */

import { createClient, SupabaseClient } from 'jsr:@supabase/supabase-js@2';

export const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

export function json(corps: unknown, statut = 200): Response {
  return new Response(JSON.stringify(corps), {
    status: statut,
    headers: { ...CORS, 'Content-Type': 'application/json' },
  });
}

export function env(nom: string): string {
  const valeur = Deno.env.get(nom);
  if (!valeur) throw new Error(`Variable d'environnement manquante : ${nom}`);
  return valeur;
}

/** Client « service_role » : seul autorisé à écrire les tables sensibles. */
export function clientService(): SupabaseClient {
  return createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), {
    auth: { persistSession: false, autoRefreshToken: false },
  });
}

/**
 * Identifie l'appelant à partir de son JWT Supabase.
 * Ne jamais faire confiance à un `user_id` envoyé dans le corps de la requête.
 */
export async function utilisateurCourant(
  req: Request,
): Promise<{ id: string; email?: string } | null> {
  const entete = req.headers.get('Authorization') ?? '';
  const token = entete.replace(/^Bearer\s+/i, '').trim();
  if (!token) return null;

  const client = createClient(
    env('SUPABASE_URL'),
    env('SUPABASE_ANON_KEY'),
    {
      global: { headers: { Authorization: `Bearer ${token}` } },
      auth: { persistSession: false, autoRefreshToken: false },
    },
  );
  const { data, error } = await client.auth.getUser(token);
  if (error || !data.user) return null;
  return { id: data.user.id, email: data.user.email ?? undefined };
}

/** Référence lisible par le support : NUTRI-7F3K9Q. */
export function referenceInterne(): string {
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  const octets = crypto.getRandomValues(new Uint8Array(6));
  const corps = Array.from(octets)
    .map((octet) => alphabet[octet % alphabet.length])
    .join('');
  return `NUTRI-${corps}`;
}

/**
 * Numéro Mobile Money masqué : on ne conserve jamais le numéro complet.
 * +229 97 12 34 56 → +229****3456
 */
export function masquerNumero(numero?: string | null): string | null {
  if (!numero) return null;
  const chiffres = numero.replace(/[^\d+]/g, '');
  if (chiffres.length <= 4) return '****';
  const indicatif = chiffres.startsWith('+')
    ? chiffres.slice(0, chiffres.length - 8 > 0 ? 4 : 0)
    : '';
  return `${indicatif}****${chiffres.slice(-4)}`;
}

/** Journalise un événement de paiement pour le support (jamais de secret). */
export async function journaliser(
  client: SupabaseClient,
  evenement: {
    paiementId?: string | null;
    utilisateurId?: string | null;
    evenement: string;
    source: 'app' | 'edge_function' | 'geniuspay' | 'admin';
    detail?: Record<string, unknown>;
  },
): Promise<void> {
  await client.from('paiements_evenements').insert({
    paiement_id: evenement.paiementId ?? null,
    utilisateur_id: evenement.utilisateurId ?? null,
    evenement: evenement.evenement,
    source: evenement.source,
    detail: evenement.detail ?? {},
  });
}
