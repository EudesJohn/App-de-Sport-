/**
 * Edge Function `analyze-meal`
 *
 * Reçoit une photo de repas (multipart, champ `photo`) et renvoie les aliments
 * et portions détectés. **Aucune calorie, aucun gramme** : la conversion en
 * kilocalories est faite sur le téléphone avec la base d'aliments embarquée,
 * qui connaît les plats béninois et leurs mesures usuelles.
 *
 * La clé Gemini ne quitte jamais ce serveur. L'application n'appelle que
 * Supabase, avec la clé publique anonyme.
 *
 * Quotas : un compte connecté consomme son droit `scan_photo` via
 * `consommer_droit()` ; un appareil sans compte est limité par IP
 * (`consommer_analyse_ip()`). Au-delà : HTTP 429.
 *
 * Configuration requise :
 *   supabase secrets set GEMINI_API_KEY=...
 */

import { clientService, CORS, env, json, utilisateurCourant } from '../_shared/supabase.ts';

const MODELE = 'gemini-3.6-flash';
const TAILLE_MAX_PHOTO = 6 * 1024 * 1024; // 6 Mo, l'app envoie déjà du JPEG réduit.
const DELAI_IA = 45_000;
const LIMITE_ANONYME = 3; // analyses par IP et par jour
const MAX_ALIMENTS = 12;

/** Unités comprises par `scan_mapper.dart` : toute autre valeur retombe sur 150 g. */
const UNITES = [
  'g', 'ml', 'cl', 'l', 'kg',
  'cuillere_soupe', 'cuillere_cafe', 'bol', 'louche', 'verre', 'tasse',
  'assiette', 'part', 'piece', 'pincee', 'sachet', 'tranche',
] as const;

const CONSIGNE = `Tu analyses la photo d'un repas, principalement en Afrique de l'Ouest (Bénin, Niger, Togo, Côte d'Ivoire).
Réponds en français, uniquement avec le JSON demandé.

Règles :
- Identifie le plat principal et, séparément, les accompagnements et les sauces.
- Utilise les noms locaux quand ils existent : atassi, igame, pâte rouge, gari, akassa, wagasi, tapioca, ablo, djenkoum, kuli-kuli, soja, aloko, klui-klui, yovo doko.
- Choisis une unité dans cette liste stricte : ${UNITES.join(', ')}.
- Privilégie toujours une portion parlante (louche, bol, assiette, cuillère à soupe, part, morceau, tranche, verre, tasse, sachet). N'utilise 'g', 'kg', 'ml' ou 'l' que si aucune portion usuelle ne convient (par exemple une bouteille).
- Les quantités sont des nombres d'unités usuelles (2 louches, 1 assiette, 3 tranches), jamais des grammes estimés au hasard.
- Marque "sauce": true pour une sauce, une huile, un condiment ajouté.
- Marque "optionnel": true pour une boisson ou un aliment facile à retirer.
- La confiance va de 0 à 1 et doit être honnête : 0.4 à 0.6 quand la photo est floue, sombre ou ambiguë.
- Ne donne JAMAIS de calories, de protéines ni de poids en grammes.
- Pose 0 à 2 questions courtes en français si une information change beaucoup le résultat (huile de palme ajoutée, quantité de viande, sucre dans la boisson).
- Si aucun aliment n'est visible, renvoie "plat": null et "items": [].`;

const SCHEMA = {
  type: 'object',
  properties: {
    plat: { type: 'string', nullable: true },
    confiance: { type: 'number' },
    items: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          nom: { type: 'string' },
          quantite: { type: 'number' },
          unite: { type: 'string' },
          confiance: { type: 'number' },
          sauce: { type: 'boolean' },
          optionnel: { type: 'boolean' },
        },
        required: ['nom', 'quantite', 'unite'],
      },
    },
    questions: { type: 'array', items: { type: 'string' } },
  },
  required: ['plat', 'confiance', 'items'],
};

interface ItemBrut {
  nom?: unknown;
  quantite?: unknown;
  unite?: unknown;
  confiance?: unknown;
  sauce?: unknown;
  optionnel?: unknown;
}

interface ReponseBrute {
  plat?: unknown;
  confiance?: unknown;
  items?: unknown;
  questions?: unknown;
}

function texte(valeur: unknown, max: number): string {
  return typeof valeur === 'string' ? valeur.trim().slice(0, max) : '';
}

function nombre(valeur: unknown, defaut: number, min: number, max: number): number {
  const n = typeof valeur === 'number' ? valeur : Number.parseFloat(String(valeur ?? ''));
  if (!Number.isFinite(n)) return defaut;
  return Math.min(max, Math.max(min, n));
}

/** Nettoie la réponse de l'IA : rien d'inattendu ne remonte au téléphone. */
function normaliser(reponse: ReponseBrute): Record<string, unknown> {
  const bruts = Array.isArray(reponse.items) ? (reponse.items as ItemBrut[]) : [];
  const items = bruts
    .slice(0, MAX_ALIMENTS)
    .map((item) => {
      const nom = texte(item.nom, 80);
      if (!nom) return null;
      const unite = texte(item.unite, 30).toLowerCase().replaceAll(' ', '_');
      return {
        nom,
        quantite: Math.round(nombre(item.quantite, 1, 0.25, 20) * 4) / 4,
        unite: (UNITES as readonly string[]).includes(unite) ? unite : 'portion',
        confiance: Math.round(nombre(item.confiance, 0.6, 0, 1) * 100) / 100,
        sauce: item.sauce === true,
        optionnel: item.optionnel === true,
      };
    })
    .filter((item): item is NonNullable<typeof item> => item !== null);

  const questions = Array.isArray(reponse.questions)
    ? (reponse.questions as unknown[])
        .map((q) => texte(q, 120))
        .filter((q) => q.length > 0)
        .slice(0, 2)
    : [];

  return {
    plat: texte(reponse.plat, 80) || null,
    confiance:
      Math.round(
        nombre(reponse.confiance, items.length > 0 ? 0.6 : 0.3, 0, 1) * 100,
      ) / 100,
    items,
    questions,
  };
}

function cleAnonymeValide(req: Request): boolean {
  const attendue = Deno.env.get('SUPABASE_ANON_KEY') ?? '';
  if (!attendue) return false;
  const fournie = req.headers.get('apikey') ?? req.headers.get('Authorization') ?? '';
  const nette = fournie.replace(/^Bearer\s+/i, '').trim();
  // Comparaison à longueur constante : pas de fuite par le temps de réponse.
  if (nette.length !== attendue.length) return false;
  let difference = 0;
  for (let i = 0; i < attendue.length; i++) {
    difference |= nette.charCodeAt(i) ^ attendue.charCodeAt(i);
  }
  return difference === 0;
}

function adresseAppelante(req: Request): string {
  const entete = req.headers.get('x-forwarded-for') ?? '';
  return entete.split(',')[0]?.trim() || 'inconnue';
}

async function analyserAvecGemini(photo: Uint8Array): Promise<ReponseBrute> {
  // `btoa` ne prend que des chaînes : on encode par blocs pour éviter de
  // dépasser la taille d'appel avec les photos volumineuses.
  let binaire = '';
  const bloc = 0x8000;
  for (let i = 0; i < photo.length; i += bloc) {
    binaire += String.fromCharCode(...photo.subarray(i, i + bloc));
  }

  const reponse = await fetch(
    `https://generativelanguage.googleapis.com/v1beta/models/${MODELE}:generateContent`,
    {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'x-goog-api-key': env('GEMINI_API_KEY'),
      },
      signal: AbortSignal.timeout(DELAI_IA),
      body: JSON.stringify({
        systemInstruction: { parts: [{ text: CONSIGNE }] },
        contents: [
          {
            role: 'user',
            parts: [
              { text: 'Analyse cette photo de repas.' },
              { inline_data: { mime_type: 'image/jpeg', data: btoa(binaire) } },
            ],
          },
        ],
        generationConfig: {
          temperature: 0.2,
          responseMimeType: 'application/json',
          responseSchema: SCHEMA,
        },
      }),
    },
  );

  if (!reponse.ok) {
    const detail = await reponse.text();
    throw new Error(`Gemini ${reponse.status}: ${detail.slice(0, 300)}`);
  }

  const data = await reponse.json();
  const texteSortie: unknown =
    data?.candidates?.[0]?.content?.parts?.find((p: { text?: string }) => p.text)?.text;
  if (typeof texteSortie !== 'string' || texteSortie.trim() === '') {
    throw new Error('Réponse Gemini vide');
  }

  try {
    return JSON.parse(texteSortie) as ReponseBrute;
  } catch {
    throw new Error('Réponse Gemini illisible');
  }
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  if (req.method !== 'POST') return json({ erreur: 'Méthode non autorisée' }, 405);

  // 1. Qui appelle ? Un compte (JWT) ou l'application avec sa clé publique.
  const utilisateur = await utilisateurCourant(req);
  if (!utilisateur && !cleAnonymeValide(req)) {
    return json({ erreur: 'Authentification requise' }, 401);
  }

  // 2. La photo.
  let forme: FormData;
  try {
    forme = await req.formData();
  } catch {
    return json({ erreur: 'Envoi multipart attendu' }, 400);
  }

  const fichier = forme.get('photo');
  if (!(fichier instanceof File) || fichier.size === 0) {
    return json({ erreur: 'Photo manquante' }, 400);
  }
  if (fichier.size > TAILLE_MAX_PHOTO) {
    return json({ erreur: 'Photo trop lourde (6 Mo maximum)' }, 413);
  }
  if (fichier.type && !fichier.type.startsWith('image/')) {
    return json({ erreur: 'Format d\'image non reconnu' }, 415);
  }

  // 3. Quota. Toujours décidé par le serveur.
  const admin = clientService();
  let autorise = false;
  let message: string | null = null;

  if (utilisateur) {
    const { data, error } = await admin.rpc('consommer_droit', {
      p_utilisateur: utilisateur.id,
      p_fonctionnalite: 'scan_photo',
      p_quantite: 1,
    });
    if (error) {
      return json({ erreur: 'Vérification du quota impossible' }, 500);
    }
    const ligne = Array.isArray(data) ? data[0] : data;
    autorise = Boolean(ligne?.autorise);
    message = ligne?.message ?? null;
  } else {
    const { data, error } = await admin.rpc('consommer_analyse_ip', {
      p_ip: adresseAppelante(req),
      p_limite: LIMITE_ANONYME,
    });
    if (error) {
      return json({ erreur: 'Vérification du quota impossible' }, 500);
    }
    const ligne = Array.isArray(data) ? data[0] : data;
    autorise = Boolean(ligne?.autorise);
    if (!autorise) {
      message =
        'Tu as utilisé tes analyses photo du jour. Choisis ton plat dans la liste locale, sans limite.';
    }
  }

  if (!autorise) {
    return json({ erreur: message ?? 'Quota atteint' }, 429);
  }

  // 4. Analyse.
  const photo = new Uint8Array(await fichier.arrayBuffer());
  try {
    const brut = await analyserAvecGemini(photo);
    const analyse = normaliser(brut);
    if ((analyse.items as unknown[]).length === 0) {
      return json(
        {
          erreur:
            'Aucun aliment reconnu sur cette photo. Choisis ton plat dans la liste locale.',
        },
        422,
      );
    }
    return json({
      analyse,
      empreinte: texte(forme.get('empreinte'), 120) || null,
    });
  } catch (erreur) {
    const detail = erreur instanceof Error ? erreur.message : String(erreur);
    console.error('analyze-meal', detail);
    return json(
      {
        erreur:
          'L\'analyseur est momentanément indisponible. Tu peux choisir ton plat dans la liste locale.',
      },
      503,
    );
  }
});
