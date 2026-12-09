# NutriSnap

> **Version 0.3.2 — APK de test construit.** Palette vert/blanc/orange prélevée
> sur le logo ; l'installation sur l'itel attend sa reconnexion USB/ADB.
> La liste des accès, démarches et travaux pré-production est dans
> [docs/preparation-production.md](docs/preparation-production.md). L'historique
> de la version installée est dans [docs/livraison-0.3.2.md](docs/livraison-0.3.2.md).
> Paiements réels non ouverts sans configuration GeniusPay sandbox et validation
> du webhook. Recompiler sous Windows : `tools/compiler-apk.ps1`.

Application mobile (Flutter) de contrôle des calories et de perte de poids,
pensée pour le Bénin et l'Afrique de l'Ouest : quantités en cuillères, bols et
louches, plats locaux, fonctionnement hors ligne.

> **Règle fondamentale** : les calories sont toujours calculées par la base
> d'aliments locale (`kcal_100g × grammes / 100`). L'IA photo ne fournit que des
> aliments et des portions ; elle ne produit jamais de chiffre de calories.

## État d'avancement

| Étape | Contenu | État |
|---|---|---|
| 1 | Architecture + schéma SQL (SQLite + Supabase) | ✅ livré, testé |
| 2 | Import FAO/USDA/Open Food Facts + 150 aliments + 30 recettes | ✅ livré, testé |
| 2b | « Mes vivres » : garde-manger, moteur de correspondance et écrans | ✅ livré, testé |
| 3 | Offres, droits serveur et intégration GeniusPay | 🟡 backend préparé ; sandbox et paiements réels à valider |
| 4 | Profil, calcul des calories, base locale, recettes, journal | ✅ livré, testé, persisté |
| 4b | Connexion / inscription Supabase + mode découverte | ✅ livré, testé |
| 5 | Fonction d'analyse photo Gemini, quotas et cache | 🟡 code présent ; clé et essais réels requis |
| 6 | Marche, rappels, bilan hebdo, synchronisation | 🟡 parcours local ; synchronisation cloud encore simulée |
| 7 | Compilation APK Android (`flutter build apk --release`) | ✅ scripté, voir plus bas |

## Arborescence

```
app/                     application Flutter
  assets/db/             schéma local de référence + données (étape 2)
  lib/domain/            règles métier pures (aucune dépendance Flutter)
docs/                    documentation (architecture, puis technique)
supabase/migrations/     schéma PostgreSQL du cloud
supabase/tests/          tests du schéma (PostgreSQL jetable)
tools/                   scripts d'import et de génération des données
```

## Catalogue de données

201 aliments de base, 61 plats béninois et 47 recettes (dont 5 versions
allégées) sont générés depuis `tools/seeds/` :

```bash
python3 tools/seeds/build_seed.py      # app/assets/db/*.json
python3 tools/seeds/build_seed_sql.py  # supabase/seed.sql
python3 tools/import/test_import.py    # chaîne d'import (fixtures hors ligne)
```

Voir `docs/import.md` pour ajouter des aliments FAO/INFOODS, USDA ou Open Food
Facts.

## Tests de la couche métier et de l'interface

```bash
cd app && dart test      # logique pure (rapide)
cd app && flutter test    # + widgets avec la base réelle
```

112 tests couvrent le garde-manger (« Que cuisiner avec ce que j'ai »), le
budget calorique du jour, le calcul de l'objectif et ses refus de sécurité, les
bilans du jour et de la semaine, le chargement des fichiers de données réels,
les échéances d'abonnement, la conversion d'une analyse photo en calories
locales, le quota et le cache d'assiette, les rappels, la file de
synchronisation hors ligne, et les parcours profil / journal / scan /
offres → paiement → confirmation.

## Abonnements et paiements

Plans : Gratuit, Premium (1 000 FCFA/mois, 8 000/an), Premium Plus
(2 000/mois, 16 000/an), pass semaine (300), pack 50 scans (250) et essai
Premium 7 jours offert une seule fois. Les prix vivent dans la table `plans`
côté serveur et dans `lib/data/payments/offres_locales.dart` pour l'affichage
hors ligne.

- `supabase/functions/creer-paiement` : crée le paiement GeniusPay (MTN ou Moov)
  et la ligne `paiements` avec une fenêtre de 10 minutes.
- `supabase/functions/verifier-paiement` : interrogé par l'app pendant l'attente.
- `supabase/functions/webhook-geniuspay` : seul point qui active un abonnement,
  après vérification de la signature HMAC et déduplication par `webhooks_recus`.
- `supabase/functions/verifier-droit` : limites appliquées côté serveur
  (`consommer_droit`), jamais dans l'app.

Sans `SUPABASE_URL`/`AUTH_TOKEN` définis à la compilation, l'app utilise
`PaiementApiSimule` : elle reste lançable et démontrable sans configuration.
Détails et points à confirmer : `docs/paiements-geniuspay.md`.

```bash
supabase/tests/run.sh                                   # schéma + abonnements + droits
cd supabase/functions && deno test _shared/geniuspay_test.ts
deno check creer-paiement/index.ts verifier-paiement/index.ts \
           webhook-geniuspay/index.ts verifier-droit/index.ts \
           analyze-meal/index.ts
```

## Compiler l'APK

Prérequis : Flutter, JDK 17+ et le SDK Android (plateforme 36, build-tools 36,
NDK 28).

```bash
cd app
flutter build apk --release
# → app/build/app/outputs/flutter-apk/app-release.apk
```

La connexion par e-mail peut utiliser Supabase quand l'URL et la clé publique
sont fournies. La synchronisation cloud reste simulée ; le scan photo nécessite
que la fonction serveur et la clé Gemini soient opérationnelles.

### Tout activer en une commande

1. Créer le projet sur [supabase.com](https://supabase.com/dashboard) et
   récupérer sa *Reference ID* (Settings → General), le mot de passe de la base
   (Settings → Database) et un jeton personnel
   (Account → Access Tokens).
2. Remplir `.env.local` à la racine : `SUPABASE_ACCESS_TOKEN`,
   `SUPABASE_PROJECT_REF`, `SUPABASE_DB_PASSWORD`, `GEMINI_API_KEY`, et si
   Google est voulu `GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET`.
3. Lancer :

```bash
bash tools/configurer-serveur.sh
```

Le script lie le projet, applique les migrations, enregistre la clé Gemini,
déploie les fonctions configurées et active Google si les identifiants sont
fournis. Pour afficher le bouton Google, ajouter aussi
`--dart-define=APP_GOOGLE_AUTH_ENABLED=true` au build. Le script n'affiche jamais
les secrets.

Équivalent manuel :

```bash
supabase link --project-ref <ref>
supabase db push
supabase secrets set GEMINI_API_KEY=...
supabase functions deploy analyze-meal
cd app && flutter build apk --release \
  --dart-define=APP_SUPABASE_URL=https://<ref>.supabase.co \
  --dart-define=APP_SUPABASE_ANON_KEY=<clé publishable>
```

L'IA ne renvoie que des aliments et des portions ; les calories sont toujours
recalculées sur le téléphone. Sans ces variables, l'application reste
lançable et démontrable (`AnalyseApiSimule`, `SynchroSimulee`).

Les mêmes `--dart-define` activent la vraie authentification (e-mail + mot de
passe). Sans serveur, l'écran d'entrée propose **« Découvrir sans compte »** :
la session reste sur l'appareil et toutes les fonctions locales marchent.

### Connexion Google

Le bouton **« Continuer avec Google »** utilise Supabase OAuth. Côté serveur :

1. Console Google Cloud → *APIs & Services* → *Credentials* → créer un
   **OAuth client ID** de type *Web application*.
2. URI de redirection autorisée : `https://<projet>.supabase.co/auth/v1/callback`.
3. Supabase → *Authentication* → *Providers* → **Google** : coller l'ID et le
   secret du client, activer le fournisseur.
4. Supabase → *Authentication* → *URL Configuration* → *Redirect URLs* :
   ajouter `com.nutrisnap.nutrisnap://login-callback`.

L'application déclare déjà ce lien profond dans `AndroidManifest.xml` ; le
retour du navigateur reconnecte l'utilisateur sans action supplémentaire.

## Portions, pas de balance

Toute l'interface parle en **louches, bols, cuillères, tasses, morceaux,
tranches, parts, pincées et sachets** (`app/lib/domain/nutrition/portions_africaines.dart`).
Aucun écran ne demande de peser un aliment. Les grammes restent une unité
interne, utilisée uniquement pour appliquer `kcal_100g × grammes / 100` avec
la base locale.

L'APK de développement est signé avec la clé debug. Pour publier, créer un
keystore et un `android/key.properties` (voir la documentation Flutter
« Signing the app ») ; `android/local.properties` (chemin du SDK) et le
keystore ne sont jamais versionnés.

## Vérifier le schéma cloud

```bash
supabase/tests/run.sh
```

Le script démarre un PostgreSQL jetable, applique la migration puis vérifie :
création automatique du profil, quota atomique de 3 analyses/jour, isolation
RLS entre utilisateurs, protection du catalogue en écriture et contraintes
santé (18 ans, seuil de 1 200 kcal).

## Vérifier le schéma local

```bash
sqlite3 /tmp/nutrisnap.db < app/assets/db/schema.sqlite.sql
```

## Vérifier la connexion au projet Supabase

```bash
APP_SUPABASE_URL=https://<ref>.supabase.co \
APP_SUPABASE_PUBLISHABLE_KEY=sb_publishable_... \
tools/check_supabase.sh
```

Contrôle l'authentification, la présence des tables, de la fonction de quota et
du bucket privé — avec exactement l'URL et la clé que l'application utilisera.

## Secrets

Aucune clé n'est versionnée. L'application ne contient que l'URL du projet et
la clé **publishable** Supabase. La clé `service_role` et la clé Gemini restent
dans les secrets des Edge Functions (voir `.env.example`).
