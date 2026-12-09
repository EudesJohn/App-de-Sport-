# NutriSnap 0.3.2 — état de livraison

La version de travail 0.3.2 uniformise l'interface avec le logo : vert,
blanc et orange. Les captures golden ont été régénérées après ce changement.
La checklist complète des accès et prérequis se trouve dans
[`docs/preparation-production.md`](preparation-production.md).

## Interface et fonctionnalités

- Identité vert / blanc / orange issue du logo, composants Material 3 et typographie Roboto.
- Accueil de connexion compact, récupération de mot de passe et découverte sans compte.
- Tableau de bord avec objectif, repas, eau, marche et suggestion d'action du jour.
- Favoris de recettes, filtre de durée de préparation, garde-manger et liste de courses persistés.
- Prix lus depuis `plans`, inclusions lues depuis `plan_limites` en mode connecté.
- Historique des paiements lu sous RLS, sans numéro Mobile Money complet.

## Authentification et données

- La session Supabase est conservée dans le stockage sécurisé du téléphone.
- Les données locales de deux comptes utilisent des clés de stockage distinctes.
- OAuth est suivi via les événements de session, avec parcours de récupération séparé.
- Le mode découverte ne crée jamais de faux compte et ne valide jamais un mot de passe localement.
- Le fournisseur Google reste masqué tant que `APP_GOOGLE_AUTH_ENABLED` n'est pas activé pour un projet Google configuré.
- Mot de passe : 12 caractères minimum, majuscule, minuscule et chiffre pour les nouvelles inscriptions et modifications.
- La confirmation d'e-mail reste active. L'envoi SMTP doit être validé avec une adresse réelle avant publication.

## Paiements

- Les secrets GeniusPay restent exclusivement dans les Edge Functions.
- Le webhook signé vérifie montant, devise, référence et environnement avant activation.
- La livraison du webhook est réclamée atomiquement ; le paiement est aussi protégé contre les doubles activations en SQL.
- Le client de vérification ne peut pas activer d'abonnement : il attend l'activation par le webhook.
- Sans clés GeniusPay et secret webhook configurés, la création de paiement retourne une indisponibilité sans créer de transaction.
- L'essai Premium est créé côté base à la première inscription. Un ancien compte éligible peut demander son essai une fois via le serveur.
- La période de grâce de deux jours est calculée côté base.

## Vérification

Les tests automatiques incluent les parcours Flutter, l'isolation du stockage local,
les états OAuth/récupération, les migrations et privilèges SQL, les montants et signatures
du fournisseur GeniusPay avec `fetch` simulé. Les captures de référence chargent les
vraies polices ; les rectangles des premiers aperçus provenaient de la police Ahem
de l'environnement de test.

Les tests du fournisseur avec API simulée ne remplacent pas un encaissement sandbox.
Aucun numéro de test Mobile Money béninois confirmé n'a été obtenu.

Vérifications effectuées le 19 novembre 2026 : analyse Flutter sans avertissement,
112 tests Flutter, 8 tests fournisseur GeniusPay avec API simulée, 7 fichiers de tests
SQL sur moteur PostgreSQL isolé. Les migrations `20261114000005` à `20261114000008`
et les Edge Functions d'essai, droits et paiement ont été déployées.

Un compte QA temporaire a vérifié la connexion par mot de passe sur le vrai projet,
l'essai automatique, le refus d'un second essai (HTTP 409), le refus de l'activation
par le client (HTTP 403), le rejet d'un webhook non signé (HTTP 401) et le refus de
créer un paiement sans secrets configurés (HTTP 503). Ce compte a été supprimé ;
aucun e-mail n'a été envoyé.

## Points encore nécessaires avant production

- Renseigner de nouvelles clés GeniusPay sandbox et un secret webhook, puis valider les scénarios réels avec GeniusPay.
- Confirmer Celtiis, les frais exacts, les remboursements et le reversement marchand ; aucune route inconnue n'a été inventée.
- Tester connexion, confirmation d'e-mail, lien de récupération et retour navigateur sur un téléphone physique.
- Configurer Google dans Supabase et Google Cloud pour afficher ce moyen de connexion.
- Fournir une clé de signature Android définitive : l'APK d'essai utilise la signature debug du projet.
- Déployer/valider les notifications système de renouvellement, les plans de repas, les recettes IA et les profils famille avant de commercialiser ces avantages.
- Finaliser les textes légaux et le canal de support avant d'accepter de l'argent réel.
- Vérifier les règles Google Play/App Store applicables aux contenus numériques et aux liens de paiement pour les pays de distribution.

L'APK 0.3.2 a été compilé et sa signature vérifiée ; le téléphone n'était pas
détecté par ADB lors de cette livraison, donc la version 0.3.1 y reste installée.
L'APK d'essai n'est pas une validation de publication sur les stores.

## Recompiler sous Windows

```powershell
& .\tools\compiler-apk.ps1
```

Le script n'utilise que les valeurs publiques Supabase pour le build.
Les fichiers de sortie suivent désormais la version de `pubspec.yaml`, par exemple
`dist/NutriSnap-0.3.2.apk` et son SHA-256.
