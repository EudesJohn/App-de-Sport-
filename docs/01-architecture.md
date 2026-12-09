# NutriSnap — Étape 1 : architecture et modèle de données

Version 0.1 · Novembre 2026 · Auteur : Eudes Johnson DJOGO

Ce document couvre le livrable 1 : **plan d'architecture** et **schéma SQL complet**
(SQLite local hors ligne + Supabase cloud). Il ne contient pas encore de code
d'écran : il fixe les décisions techniques que les étapes 2 à 7 vont appliquer.

---

## 1. Contraintes qui pilotent l'architecture

| Contrainte | Décision structurante |
|---|---|
| Coût zéro au départ | Supabase free tier + Gemini free tier + ML Kit sur l'appareil ; aucun service payant |
| Téléphones d'entrée de gamme, 2 Go de RAM, Android 8+ | Flutter + SQLite, pas de moteur 3D, images compressées, aucune image lourde embarquée |
| App < 60 Mo | ML Kit *image labeling* (modèle téléchargé à la demande, pas dans l'APK), pas de modèle TFLite embarqué en v1 |
| Fonctionne hors ligne | SQLite = source de vérité locale ; toutes les calories calculées localement |
| Connexion 3G instable | Photos compressées (≤ 1024 px, JPEG 70), cache de résultats, file d'attente de synchronisation |
| **Les calories ne viennent jamais de l'IA** | L'IA ne renvoie que des aliments + portions en mesures usuelles ; le calcul `kcal_100g × grammes / 100` est fait par la couche `domain` de l'app |
| Aucune clé API dans l'app | Appel à une Supabase Edge Function authentifiée (`verify_jwt`), la clé Gemini vit dans les secrets Supabase |

---

## 2. Découpage en couches

```
présentation  ──▶  domain  ──▶  data
(écrans, Riverpod)  (règles   (SQLite/Drift, Supabase,
                     pures)    ML Kit, caméra, capteurs)
```

Règle : `domain` ne dépend d'aucun paquet Flutter ni d'aucun I/O. Il est testable
en pur Dart (`dart test`), ce qui permet de vérifier les calculs de calories, le
seuil de sécurité et la compensation par la marche sans lancer l'app.

### Arborescence cible

```
app/
├── lib/
│   ├── main.dart
│   ├── app.dart                      # MaterialApp, thème, routeur
│   ├── core/
│   │   ├── theme.dart                # thème sobre, gros boutons, fort contraste
│   │   ├── formatting.dart           # nombres/kg/dates en français
│   │   ├── l10n/                     # ARB : fr (défaut), structure prête pour en/fon
│   │   └── errors.dart               # AppFailure (réseau, quota, image illisible…)
│   ├── domain/                       # PUR DART — déjà amorcé
│   │   ├── models/                   # food, profile, recipe, journal, body_tracking
│   │   ├── nutrition/                # nutrition_totals, calorie_plan, walking
│   │   ├── catalog/                  # food_catalog (+ recherche floue)
│   │   └── journal/                  # summary_builder (jour / semaine)
│   ├── data/
│   │   ├── local/
│   │   │   ├── database.dart         # AppDatabase (Drift)
│   │   │   ├── tables.dart           # définitions Drift = schema.sqlite.sql
│   │   │   ├── daos/                 # aliment_dao, journal_dao, suivi_dao…
│   │   │   └── seed_loader.dart      # charge assets/db/aliments.json au 1er lancement
│   │   ├── remote/
│   │   │   ├── supabase_client.dart  # URL + clé publishable uniquement
│   │   │   ├── auth_repository.dart
│   │   │   ├── sync_service.dart     # outbox → cloud, pull delta catalogue
│   │   │   └── ai_service.dart       # appel Edge Function analyze-meal
│   │   ├── vision/
│   │   │   ├── local_labeler.dart    # ML Kit image labeling → plats probables
│   │   │   ├── photo_compressor.dart # flutter_image_compress
│   │   │   └── analysis_cache.dart   # hash photo/plat → résultat réutilisable
│   │   ├── sensors/                  # pedometer
│   │   ├── notifications/            # rappels repas + eau
│   │   └── repositories/             # implémentations des interfaces du domain
│   └── presentation/
│       ├── providers/                # Riverpod (auth, profil, plan, journal, scan…)
│       ├── screens/
│       │   ├── onboarding/           # accueil, âge, profil, objectif, avertissement
│       │   ├── dashboard/            # tableau de bord du jour
│       │   ├── journal/              # repas du jour, ajout, correction
│       │   ├── recipes/              # recherche, fiche, liste de courses
│       │   ├── scan/                 # caméra, résultat, correction, sauce
│       │   ├── tracking/             # poids (fl_chart), eau, marche
│       │   ├── weekly/               # bilan hebdomadaire
│       │   └── settings/             # rappels, profil, suppression du compte
│       └── widgets/                  # composants réutilisables
├── assets/
│   ├── db/aliments.json              # base locale versionnée (étape 2)
│   ├── db/recettes.json
│   └── data/schema.sqlite.sql        # référence du schéma local
└── test/                             # tests unitaires domain + data
supabase/
├── migrations/                       # schéma Postgres (ce livrable)
└── functions/analyze-meal/           # Edge Function Gemini (étape 4)
tools/
└── import/                           # script d'import FAO/USDA/Open Food Facts (étape 2)
```

---

## 3. Stack et justification

| Élément | Choix | Pourquoi |
|---|---|---|
| UI | Flutter 3.x, Material 3 | un seul code Android/iOS, cible Android 8 / iOS 14 |
| État | Riverpod (`flutter_riverpod`) | gestion explicite des dépendances asynchrones, testable, pas de `BuildContext` |
| Base locale | **Drift** (SQLite) | requêtes typées, migrations versionnées, aucun aller-retour réseau |
| Auth / cloud | Supabase (`supabase_flutter`) | auth e-mail/téléphone, Postgres + RLS, storage, Edge Functions : tout dans l'offre gratuite |
| IA vision | Gemini **Flash** via Edge Function | palier gratuit, latence faible, sortie JSON |
| Reconnaissance locale | `google_mlkit_image_labeling` | gratuit, hors ligne, labels EN traduits vers le catalogue local ; modèle téléchargé à la demande (taille APK maîtrisée) |
| Compression | `flutter_image_compress` | ≤ 1024 px / qualité 70 → ~150–250 Ko par photo |
| Graphiques | `fl_chart` | courbe de poids légère |
| Capteurs | `pedometer` | pas quotidiens (F6.3) |
| Notifications | `flutter_local_notifications` (+ FCM plus tard) | rappels hors ligne, sans serveur |
| Capteur photo | `camera` + `image_picker` | prise de vue et galerie |

> **Point à valider** : `google_mlkit_image_labeling` n'est pas disponible sur le
> web et alourdit l'APK d'environ 3–4 Mo (modèle téléchargé séparément). C'est
> compatible avec la limite de 60 Mo, mais si vous préférez zéro dépendance ML
> en v1, l'étape 5 peut se limiter à : cache → Gemini → mode manuel.

---

## 4. Chaîne de décision d'une photo (cœur du produit)

```mermaid
flowchart TD
    A[Photo prise / galerie] --> B[Compression ≤1024 px JPEG 70]
    B --> C{Hash photo connu<br/>dans le cache local ?}
    C -- Oui --> R[Résultat réutilisé<br/>0 appel réseau, 0 quota]
    C -- Non --> D[ML Kit : labels + plats probables<br/>hors ligne, gratuit]
    D --> E{Internet<br/>+ quota restant ?}
    E -- Non --> F[Liste de plats locaux à choisir<br/>mode manuel / mode léger]
    E -- Oui --> G[Upload photo → Edge Function<br/>JWT utilisateur vérifié]
    G --> H{Quota jour OK ?<br/>3 analyses/jour}
    H -- Non --> I[429 quota_atteint → mode manuel<br/>message clair]
    H -- Oui --> J[Gemini Flash + prompt strict JSON]
    J -- 429 / 5xx --> K[Backoff 1s · 2s · 4s + jitter<br/>puis bascule mode manuel]
    J -- 200 --> L[JSON validé : plat, confiance,<br/>ingrédients + unités, sauce, questions]
    L --> M[Mapping nom IA → aliment local<br/>recherche floue + synonymes]
    M --> N[CALCUL LOCAL des calories<br/>Σ kcal_100g × grammes / 100]
    N --> O[Fourchette ±20 % affichée<br/>+ correction utilisateur]
    O --> P[Repas ajouté au journal]
    F --> P
    K --> F
    I --> F
```

Points importants :

1. **L'IA ne produit jamais de calories.** Elle produit `{nom, quantité, unité}`.
   La conversion unité → grammes utilise la table `mesures` (ex. `cuillère_soupe`
   d'huile = 13 g), puis `kcal_100g` de la table `aliments`. Si un aliment n'est
   pas trouvé, l'utilisateur choisit dans une liste : jamais de valeur inventée.
2. **Fourchette** : la photo affiche `min = 0,8 × estimé`, `max = 1,2 × estimé`
   (élargie à `0,7/1,3` si `confiance < 0,6`), conformément au §5 du cahier des
   charges.
3. **Cache** à deux niveaux : clé = SHA-256 de la photo compressée (rejeu exact)
   **et** clé `plat + sauce + portions` (même assiette photographiée deux fois).
   Le cache est local d'abord, puis partagé côté serveur par utilisateur.
4. **Quota** appliqué côté serveur (source de vérité, table `quotas_ia`) et
   compté localement pour prévenir avant l'appel. Limite configurable sans
   redéploiement (table `parametres_app`).

---

## 5. Coûts : ce qui reste gratuit

| Service | Offre gratuite utilisée | Garde-fou dans l'app |
|---|---|---|
| Supabase | Postgres 500 Mo, Storage 1 Go, 50 000 MAU, Edge Functions incluses | catalogue d'aliments public mis en cache local : le cloud ne sert qu'à l'auth, la synchro et l'IA |
| Gemini API | palier gratuit du modèle Flash (quotas par minute/jour) | 3 analyses/jour/utilisateur, cache, compression, prompt court |
| ML Kit | gratuit, sur l'appareil | limite les appels serveur aux cas ambigus |
| Hébergement APK | Google Play 25 $ (hors budget zéro → APK direct au départ) | étape 7 |

Ordre de grandeur : à 1 000 utilisateurs actifs faisant 3 analyses/jour, le blocage
n'est pas le coût (0 €) mais le **quota journalier Gemini** ; la limite de 3/jour et
le cache local sont donc dimensionnés pour tenir dans le palier gratuit. Si le
palier gratuit de Gemini est atteint, la fonction renvoie `503 quota_fournisseur`
et l'app bascule en mode manuel : aucune erreur bloquante, aucun coût.

---

## 6. Hors ligne et synchronisation

- **Local d'abord.** Toute écriture (repas, poids, eau, marche, aliment
  personnalisé) va dans SQLite puis dans une table `outbox`.
- **Ids générés côté client** (UUID v4) : pas de conflit à la synchronisation,
  pas de « trou » d'identifiant.
- **Sync montante** : l'`outbox` est vidée quand le réseau revient
  (`connectivity_plus` + tentative au démarrage et au retour au premier plan).
  Upsert par `id`, idempotent, avec `updated_at` du client.
- **Sync descendante** : `profiles` + catalogue. Le catalogue est téléchargé par
  **paquets versionnés** (`catalogue_versions` → `/rest/v1/aliments?version=gt.X`
  avec `Range`), pas en bloc, pour économiser les données (F2.5). Les aliments
  locaux de l'utilisateur (`est_personnalise = 1`) ne sont jamais écrasés.
- **Suppressions** : `supprimer_le` (soft delete) côté serveur, pour propager une
  suppression sur un second téléphone.
- **Conflit** : last-write-wins sur `updated_at` (suffisant pour ce domaine ; les
  repas ne sont modifiés que par leur propriétaire).

---

## 7. Sécurité et santé

- L'app ne contient que l'URL Supabase et la **clé publishable** (`sb_publishable_…`),
  qui n'ouvre que ce que les policies RLS autorisent.
- La clé **service_role** et la clé Gemini restent dans les secrets Supabase
  (jamais dans le dépôt, jamais dans l'app).
- RLS activée sur toutes les tables personnelles : `auth.uid() = utilisateur_id`.
  Les tables de catalogue sont en lecture pour `authenticated`, écriture réservée
  au service_role.
- Storage : bucket privé `photos-repas`, chemin `{user_id}/{hash}.jpg`, policy
  « owner only » ; purge automatique après 30 jours (la photo n'est pas nécessaire
  au journal).
- Suppression de compte : Edge Function `delete-account` (service_role) qui purge
  Storage, tables personnelles et `auth.users`.
- Santé : règles déjà codées dans `domain/nutrition/calorie_plan.dart` (18 ans,
  IMC cible ≥ 18,5, plafond 1 kg/semaine, plancher 1 200/1 500 kcal, refus des
  régimes dangereux, avertissements grossesse/maladie).

---

## 8. Modèle de données

```mermaid
erDiagram
    AUTH_USERS ||--|| PROFILES : "1-1"
    PROFILES ||--o{ REPAS : possede
    REPAS ||--|{ REPAS_LIGNES : contient
    ALIMENTS ||--o{ MESURES : "a des"
    ALIMENTS ||--o{ REPAS_LIGNES : reference
    ALIMENTS ||--o{ RECETTE_INGREDIENTS : "entre dans"
    RECETTES ||--|{ RECETTE_INGREDIENTS : contient
    PROFILES ||--o{ SUIVI_POIDS : suit
    PROFILES ||--o{ SUIVI_EAU : boit
    PROFILES ||--o{ ACTIVITE_MARCHE : marche
    PROFILES ||--o{ ANALYSES_PHOTO : "scanne"
    PROFILES ||--o{ QUOTAS_IA : consomme
```

### 8.1 SQLite (local, Drift)

Fichier de référence : `app/assets/db/schema.sqlite.sql`.

| Table | Rôle |
|---|---|
| `profils` | profil unique de l'appareil + objectif calorique calculé |
| `aliments` | catalogue local (≥150 aliments + 50 plats) + aliments personnalisés |
| `mesures` | équivalences unité → grammes par aliment |
| `recettes`, `recette_ingredients` | 30+ recettes béninoises, ingrédients en mesures usuelles |
| `repas`, `repas_lignes` | journal ; les valeurs nutritionnelles sont **figées** dans la ligne (l'historique ne bouge pas si le catalogue est mis à jour) |
| `suivi_poids`, `suivi_eau`, `activite_marche` | suivi |
| `analyses_cache` | hash photo/plat → résultat IA (aucun appel réseau en double) |
| `quotas_locaux` | compteur local d'analyses du jour (prévention) |
| `outbox` | écritures en attente de synchronisation |
| `meta` | version du catalogue, dernier sync, préférences de rappel |

### 8.2 Supabase (Postgres)

Fichier : `supabase/migrations/20261114000000_init.sql`.

| Table | Rôle |
|---|---|
| `profiles` | profil synchronisé, lié à `auth.users` (suppression en cascade) |
| `aliments`, `mesures` | catalogue public versionné (mise à jour par paquets) |
| `recettes`, `recette_ingredients` | recettes publiées |
| `repas`, `repas_lignes` | journal synchronisé |
| `suivi_poids`, `suivi_eau`, `activite_marche` | suivi synchronisé |
| `analyses_photo` | cache serveur + trace de l'analyse (jamais de calories IA) |
| `quotas_ia` | compteur **atomique** par utilisateur et par jour (source de vérité du 3/jour) |
| `parametres_app` | limites configurables (3 analyses, plafond marche 45 min…) |
| `catalogue_versions` | version courante du catalogue pour la synchro par paquets |

---

## 9. Décisions à valider avant l'étape 2

1. **ML Kit** : on garde la reconnaissance locale (APK +3–4 Mo, modèle téléchargé
   à la demande) ou on saute directement au mode manuel quand il n'y a pas
   d'internet ? *Recommandation : garder ML Kit, c'est gratuit et cela sert aussi
   à préremplir le mode manuel.*
2. **Auth** : e-mail + mot de passe seulement en v1 (le téléphone par SMS coûte de
   l'argent chez Supabase au-delà du palier gratuit) ? *Recommandation : e-mail
   d'abord ; le numéro de téléphone reste un champ du profil, pas un moyen de
   connexion.*
3. **Suppression du compte** : Edge Function immédiate (recommandé) plutôt que
   « e-mail au support ».
4. **Application du schéma** : je peux le poser sur votre projet Supabase
   `bhpnfbqctvwdctkuikbr` dès votre validation. Il me faudra soit le mot de passe
   de la base pour `psql`, soit vous collez le fichier dans le SQL Editor du
   dashboard. ⚠️ La clé `service_role` a été partagée en clair dans la
   conversation : **régénérez-la** dans Project Settings → API après la mise en
   place.

---

## 10. Découpage (rappel) et critères de sortie

| Étape | Sortie vérifiable |
|---|---|
| 1. Architecture + SQL | ce document + 2 fichiers SQL validés syntaxiquement |
| 2. Import + données | script d'import (FAO/USDA/OFF) + 150 aliments + 30 recettes + tests de cohérence |
| 3. Profil → journal | app qui calcule l'objectif, cherche un aliment, ajoute un repas, tableau de bord |
| 4. Edge Function Gemini | quota atomique, cache, JSON strict, erreurs 429 gérées |
| 5. Scan complet | chaîne cache → ML Kit → Gemini → manuel, correction, sauce |
| 6. Marche, rappels, bilan, sync | compensation plafonnée, rappels locaux, bilan hebdo, outbox vidée |
| 7. Build | instructions APK signé + TestFlight/iOS |
