# NutriSnap — éléments à obtenir avant une vraie mise en production

Cette liste sépare les accès à demander, les réglages à faire et le travail
encore nécessaire dans l'application. **Ne dépose aucun mot de passe ou secret
dans le chat, dans le code Flutter ou dans un commit.** Utilise `.env.local`
(ignoré par Git) et les gestionnaires de secrets des services.

## État actuel

- Le projet Supabase et ses migrations principales existent ; l'authentification
  par e-mail, les fonctions serveur de droits/essai/paiement et la sécurité du
  webhook sont en place.
- Les visuels de marque sont dans `app/assets/brand/`. Le thème est maintenant
  aligné sur le vert, le blanc et l'orange du logo dans les sources.
- La synchronisation du journal vers le cloud est **simulée** : les données
  locales restent sur le téléphone, mais ne sont pas encore sauvegardées dans
  Supabase.
- Google OAuth et les paiements GeniusPay réels restent désactivés tant que
  leurs accès et essais ne sont pas terminés. Les tests de paiement simulés ne
  prouvent pas qu'un encaissement Mobile Money fonctionne.
- L'APK de test 0.3.2 est compilé et signé ; le téléphone n'était pas connecté
  à ADB au dernier contrôle. La version 0.3.1 reste installée jusqu'à la
  reconnexion USB et l'installation de mise à jour.

## 1. Accès Supabase et configuration serveur

Le projet Supabase existant peut être conservé ; il n'est pas nécessaire d'en
créer un second si tu en as déjà l'accès.

À avoir dans un gestionnaire de mots de passe :

- accès propriétaire/administrateur au tableau de bord du projet ;
- référence du projet et URL ;
- clé publique `anon`/publishable pour construire l'application ;
- pour les opérations de déploiement automatisées : jeton d'accès personnel,
  mot de passe de base de données et, si un outil l'exige, clé `service_role`.

Comment les retrouver : ouvre le projet sur
[Supabase Dashboard](https://supabase.com/dashboard). L'URL, la référence et la
clé publique se trouvent dans **Project Settings → API** (ou **API Keys** selon
l'écran). Le mot de passe de base se gère dans **Project Settings → Database**.
Un jeton personnel se crée dans les réglages du compte Supabase, rubrique
**Access Tokens**. Ne régénère pas le mot de passe de base sans vérifier les
services qui l'utilisent.

Les variables de déploiement se mettent dans `.env.local` à la racine, selon
`.env.example`. Dans l'APK, seules l'URL et la clé publique Supabase sont
acceptables. **`service_role`, le jeton d'accès, le mot de passe DB et les clés
des fournisseurs ne doivent jamais être transmis à Flutter.**

## 2. Connexion Google

À obtenir : un compte Google Cloud, un écran de consentement OAuth, un identifiant
OAuth de type **Web application** et son secret.

Étapes :

1. Ouvre [Google Cloud Console](https://console.cloud.google.com/) et sélectionne
   ou crée le projet Google de NutriSnap.
2. Dans **Google Auth Platform / OAuth consent screen**, complète le nom de
   l'application, l'adresse d'assistance, les domaines et les liens publics de
   confidentialité. En phase de test, ajoute les comptes Google autorisés comme
   testeurs. Publie/configure la vérification demandée par Google avant une
   ouverture générale.
3. Dans **Clients → Create client → Web application**, crée l'identifiant OAuth.
   Comme URL de redirection autorisée, saisis exactement
   `https://<REFERENCE_SUPABASE>.supabase.co/auth/v1/callback`.
4. Dans Supabase, ouvre **Authentication → Sign In / Providers → Google** et
   colle le Client ID et le Client Secret. Active Google.
5. Dans **Authentication → URL Configuration**, ajoute comme URL de redirection
   autorisée `com.nutrisnap.nutrisnap://login-callback`.
6. Garde `GOOGLE_CLIENT_ID` et `GOOGLE_CLIENT_SECRET` dans `.env.local` pour le
   script de configuration. Le secret reste serveur uniquement. Après validation
   du fournisseur, les scripts de build activent le bouton si ces deux variables
   existent ; seul un booléen est compilé, jamais les identifiants Google.
7. Teste sur un téléphone : ouverture du navigateur Google, consentement,
   retour dans NutriSnap, première connexion, reconnexion et annulation.

Le schéma de redirection Supabase et le lien de retour Android sont deux URLs
différentes : il faut bien inscrire chacune au bon endroit.

## 3. E-mails d'inscription et récupération

À obtenir : un domaine contrôlé par NutriSnap et un fournisseur SMTP (par
exemple Brevo, Resend ou un autre fournisseur qui autorise ton volume et ton
pays). Prépare une adresse d'envoi telle que `support@ton-domaine` ou
`no-reply@ton-domaine`.

Étapes :

1. Crée le compte du fournisseur d'e-mail et vérifie le domaine d'envoi.
2. Ajoute dans le DNS les enregistrements d'authentification demandés par le
   fournisseur (SPF, DKIM et, si proposé, DMARC).
3. Crée des identifiants SMTP (hôte, port TLS, utilisateur et mot de passe SMTP).
   Ce n'est pas forcément le mot de passe de connexion au fournisseur.
4. Dans Supabase, ouvre **Authentication → SMTP Settings** et saisis ces
   identifiants, l'adresse expéditrice et le nom NutriSnap.
5. Personnalise les modèles de confirmation et de réinitialisation ; vérifie que
   chaque lien retourne vers une page/application contrôlée par NutriSnap.
6. Teste réception, dossier indésirable, expiration du lien et changement de
   mot de passe avec plusieurs fournisseurs d'e-mail. Vérifie les limites
   d'envoi et le quota du forfait Supabase et du fournisseur SMTP.

La confirmation d'adresse est déjà activée. Tant que le SMTP de production n'est
pas validé, ne promets pas que les e-mails arriveront de façon fiable.

## 4. Paiements GeniusPay / Mobile Money

À obtenir auprès de [GeniusPay](https://geniuspay.ci/) : compte marchand accepté,
accès au tableau de bord, clés de sandbox, secret de webhook sandbox et, après
validation, clés de production. Les pièces exactes de vérification d'entreprise,
les frais, plafonds et délais de reversement dépendent du marchand : demande la
liste écrite au support GeniusPay avant de fixer les prix.

Étapes :

1. Ouvre le compte marchand et termine les vérifications d'identité/entreprise
   et de règlement demandées par GeniusPay.
2. Dans le tableau de bord sandbox, récupère la clé API et le secret sandbox.
   Crée un webhook vers l'URL de la fonction `webhook-geniuspay`, abonne-le aux
   événements de paiement pertinents et conserve le secret `whsec_` lorsqu'il
   est présenté.
3. **Révoque l'ancien secret GeniusPay qui a été exposé précédemment** et crée
   de nouveaux secrets ; ne le réutilise pas, même en sandbox.
4. Enregistre les clés sandbox et le secret webhook comme secrets des Edge
   Functions Supabase (`GENIUSPAY_API_KEY`, `GENIUSPAY_API_SECRET`,
   `GENIUSPAY_WEBHOOK_SECRET`, `GENIUSPAY_ENVIRONMENT=sandbox`). Ne les mets pas
   dans `.env` Flutter, dans une capture d'écran ou dans un ticket public.
5. Déploie les fonctions de paiement et vérifie un paiement réussi, annulé,
   expiré, échoué, un webhook répété, une mauvaise signature et une différence
   de montant/devise. Vérifie que seul le webhook serveur valide active le plan.
6. Demande à GeniusPay des numéros/scénarios de test MTN et Moov béninois, puis
   teste-les dans leur environnement de test. Les documents consultés listent
   MTN MoMo et Moov Money pour le Bénin, mais aucun numéro de test confirmé ;
   **Celtiis n'est pas confirmé**.
7. Confirme par écrit les frais exacts, le minimum de paiement, les
   remboursements, les litiges, les reversements et l'accès à la production.
   Passe aux clés live seulement après tous les essais sandbox.

Les paiements Mobile Money ne se renouvellent pas automatiquement d'après la
documentation actuelle du projet ; il faut donc gérer rappel, expiration et
renouvellement manuel.

**Attention aux magasins :** un abonnement qui débloque des fonctions numériques
dans une application peut devoir utiliser Google Play Billing ou Apple In-App
Purchase. Avant d'afficher un checkout GeniusPay dans l'application distribuée
par un magasin, vérifie la règle actuelle pour chaque pays et chaque programme
d'exception. Voir les
[règles Google Play](https://support.google.com/googleplay/android-developer/answer/9858738?hl=fr)
et les [règles Apple](https://developer.apple.com/app-store/review/guidelines/#in-app-purchase).
Choisir tôt le mode de facturation évite de refaire l'écran d'abonnement.

## 5. Analyse photo par IA (facultatif)

Si tu veux activer l'analyse photo distante, crée un projet/une clé sur
[Google AI Studio](https://aistudio.google.com/apikey), consulte quotas, prix,
conditions d'utilisation et disponibilité dans ton pays, puis ajoute
`GEMINI_API_KEY` aux secrets des Edge Functions Supabase. Déploie et teste
`analyze-meal` avec quota épuisé, panne réseau, photo floue et aliment inconnu.
Ne mets jamais cette clé dans l'APK. Les calories doivent continuer à être
calculées depuis le catalogue nutritionnel local, pas inventées par le modèle.

Si la fonction photo n'est pas requise pour la première sortie, reporte-la :
elle n'est pas nécessaire à l'inscription, au journal local ou au paiement.

## 6. Synchronisation, données et exploitation — travail à réaliser

Ce ne sont pas seulement des comptes à acheter : il faut compléter et tester le
produit avant de présenter le cloud comme sauvegarde.

- Remplacer `SynchroSimulee` par une synchronisation authentifiée Supabase avec
  file hors ligne, reprises, résolution de conflits et règles RLS par compte.
- Définir quelles données synchroniser, leur durée de conservation, export et
  suppression de compte ; vérifier que deux comptes du même téléphone restent
  isolés.
- Configurer sauvegardes Supabase adaptées, durée de rétention et essai de
  restauration. Une sauvegarde non restaurée en exercice n'est pas vérifiée.
- Ajouter surveillance des erreurs, alertes sur les Edge Functions, journaux
  sans données personnelles/secrets et procédure de réponse aux incidents.
- Terminer les fonctions vendues comme Premium (notamment profils famille,
  fonctions/recettes IA et rappels système si elles sont annoncées) et contrôler
  les droits côté serveur, pas seulement dans l'interface.
- Les rappels locaux sur le téléphone ne nécessitent pas de fournisseur payant,
  mais il faut les implémenter, demander les permissions Android/iOS et tester
  après redémarrage et économie de batterie. Si des notifications envoyées par
  le serveur sont souhaitées, créer un projet Firebase, y enregistrer
  l'application Android avec le package actuel, intégrer Firebase Messaging dans
  Flutter et l'envoi FCM côté Edge Function, puis stocker les identifiants de
  service Firebase uniquement comme secret serveur. Ce travail n'est pas encore
  fait.
- Faire une revue de sécurité des politiques RLS, du stockage photo, des
  Edge Functions, du rate limiting et du cycle de vie des secrets.
- Préparer politique de confidentialité, conditions d'utilisation, suppression
  de compte, contact/support, prix/renouvellement, avertissement nutritionnel et
  déclaration des données collectées dans les consoles des magasins.

La persistance actuelle est locale. Une mise à jour installée avec le même
identifiant Android et une signature compatible conserve normalement les données
de l'application ; ne désinstalle pas l'app et ne change pas l'identifiant de
package. La migration des formats locaux doit aussi être testée à chaque version.

## 7. Publication Android

À obtenir : un compte développeur Google Play vérifié, les coordonnées de
l'éditeur et une clé d'upload Android conservée durablement.

Étapes :

1. Crée le compte sur [Google Play Console](https://play.google.com/console/about/)
   et termine les contrôles d'identité/organisation et frais affichés par Google.
   Les exigences de tests préalables dépendent notamment du type de compte ; suis
   celles affichées dans ta console.
2. Crée l'application avec le package actuel
   `com.nutrisnap.nutrisnap`. Ne le change plus après la publication.
3. Génère une clé d'upload avec `keytool`, configure la signature `release` de
   Gradle et active Play App Signing. Garde le keystore et ses mots de passe dans
   un coffre chiffré avec une copie de secours ; ne les envoie pas dans le chat,
   dans Git ou dans l'APK.
4. Prépare un Android App Bundle (AAB), augmente le numéro de version à chaque
   livraison, puis teste une piste interne/fermée et la mise à jour sans
   désinstallation.
5. Remplis la fiche Play (nom, description, icône, captures, catégorie), les
   formulaires de sécurité/confidentialité, les informations d'assistance et les
   déclarations de contenu. Publie d'abord en test, examine les rapports, puis
   demande la mise en production.

Après avoir configuré la clé et les deux variables publiques Supabase dans
`.env.local`, le script Windows fait l'APK de test. Pour le fichier du Play
Store, depuis `app/`, lance `flutter build appbundle --release --no-pub` avec les
mêmes deux `--dart-define` Supabase ; le fichier attendu est
`app/build/app/outputs/bundle/release/app-release.aab`. Vérifie que le build est
bien signé avec la clé release avant de téléverser l'AAB.

La 0.3.1 installée est signée avec la clé debug du projet : ce n'est pas une clé
de publication. Il faut mettre en place la vraie signature avant une livraison
sur le Play Store.

Une application signée avec une autre clé ne peut pas remplacer directement
cette installation debug. Ne désinstalle pas NutriSnap pour tester la signature
finale. Fais ce test sur un second téléphone ou après avoir vérifié une vraie
sauvegarde/export : tant que la synchronisation cloud n'est pas réalisée, une
désinstallation efface les données locales.

Commande de génération (lance-la depuis la racine du projet, puis réponds aux
questions avec les informations de l'éditeur et un mot de passe fort conservé
dans le coffre ; ne réutilise pas un mot de passe de compte) :

```powershell
keytool -genkeypair -v -keystore app/android/nutrisnap-upload.jks `
  -keyalg RSA -keysize 2048 -validity 10000 -alias nutrisnap-upload
```

Crée ensuite `app/android/key.properties` localement, sans le versionner :

```properties
storePassword=<mot-de-passe-du-keystore>
keyPassword=<mot-de-passe-de-la-cle>
keyAlias=nutrisnap-upload
storeFile=nutrisnap-upload.jks
```

Le build Gradle utilise cette clé quand le fichier est présent, et reste sur la
clé debug pour les builds de développement. Après génération, conserve une copie
chiffrée hors du PC. Ne supprime jamais cette clé : les futures mises à jour
Android doivent garder la signature compatible. La rotation ou la perte de clé
nécessite la procédure de récupération Google Play si Play App Signing est
activé.

## 8. Publication iOS (uniquement si elle est souhaitée)

Le dossier iOS n'est pas encore présent dans ce projet. Il faut un Mac compatible
avec Xcode, un compte Apple Developer, l'identifiant Bundle ID, les certificats
et profils de signature, les captures et la fiche App Store Connect, puis
tester sur iPhone. Les abonnements numériques devront respecter les règles
Apple de facturation et de liens externes applicables au storefront choisi.

## Ordre conseillé

1. Finir les couleurs/tests, synchronisation cloud et sauvegarde/restauration.
2. Obtenir domaine + SMTP ; tester confirmation et récupération d'e-mail.
3. Obtenir Google OAuth ; activer et tester le retour sur Android.
4. Obtenir GeniusPay sandbox ; valider webhooks, montants, remboursements et
   règles de magasin avant les clés live.
5. Décider si Gemini est indispensable à la première version ; sinon le reporter.
6. Finaliser règles de confidentialité, suppression/export et revue de sécurité.
7. Créer la clé de publication et le compte Play, lancer les tests fermés, puis
   publier seulement après validation de tous les parcours critiques.
