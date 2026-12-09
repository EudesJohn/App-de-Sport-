# GeniusPay — résumé de la documentation (étape 1)

Relevé le 14/11/2026 sur la documentation officielle :
`https://geniuspay.ci/doc` (API Marchand), `https://geniuspay.ci/docs/subscription-api`
(abonnements), `https://pay.genius.ci/docs/linkpay` (LinkPay, page de frais),
`https://geniuspay.ci/docs/sdk` (webhooks côté SDK).

Rien ci-dessous n'est déduit ni inventé : chaque point vient de ces pages.
Les points incertains sont listés explicitement en fin de document.

---

## 1. Pays, opérateurs, devises

| Pays | ISO2 | Devise | Opérateurs | Codes PawaPay |
|---|---|---|---|---|
| **Bénin** | BJ | XOF | **MTN, Moov** | `MTN_MOMO_BEN`, `MOOV_BEN` |
| Cameroun | CM | XAF | MTN, Orange | `MTN_MOMO_CMR`, `ORANGE_CMR` |
| Côte d'Ivoire | CI | XOF | Wave, MTN, Orange | via Wave & Paystack |
| RD Congo | CD | CDF/USD | Airtel, Orange, Vodacom | `AIRTEL_COD`, `ORANGE_COD`, `VODACOM_MPESA_COD` |
| Gabon | GA | XAF | Airtel | `AIRTEL_GAB` |
| Kenya | KE | KES | M-Pesa | `MPESA_KEN` |
| Congo | CG | XAF | Airtel, MTN | `AIRTEL_COG`, `MTN_MOMO_COG` |
| Rwanda | RW | RWF | Airtel, MTN | `AIRTEL_RWA`, `MTN_MOMO_RWA` |
| Sénégal | SN | XOF | Free, Orange | `FREE_SEN`, `ORANGE_SEN` |
| Sierra Leone | SL | SLE | Orange | `ORANGE_SLE` |
| Ouganda | UG | UGX | Airtel, MTN | `AIRTEL_UGA`, `MTN_MOMO_UGA` |
| Zambie | ZM | ZMW | MTN, Zamtel | `MTN_MOMO_ZMB`, `ZAMTEL_ZMB` |

> **Celtiis Cash n'apparaît nulle part dans la documentation.** Au Bénin,
> GeniusPay ne liste que MTN MoMo et Moov Money. Proposer Celtiis dans
> l'application serait un bouton qui échoue : soit on l'enlève, soit on l'affiche
> grisé « bientôt disponible » en attendant une confirmation du support.

Devises acceptées : XOF (défaut), EUR, USD, XAF, CDF, KES, RWF, SLE, UGX, ZMW.
Les conversions sont transparentes, le solde marchand est tenu en **XOF**.

## 2. Frais

Barème publié (page LinkPay) :

- **GeniusPay : 100 FCFA fixes + 2 %**
- **Opérateur : 1,5 %** (Orange/MTN/Moov), Wave 1 %, Paystack 1,5 % + 100 (max 2 000)

Exemple officiel : 10 000 FCFA via Wave → 100 (Wave) + 300 (GeniusPay) = 9 600 net.
Sur nos prix (100 % opérateur mobile money) :

| Produit | Prix | Frais estimés | Net |
|---|---|---|---|
| Premium mois | 1 000 | 100 + 20 + 15 = 135 | ≈ 865 FCFA |
| Premium an | 8 000 | 100 + 160 + 120 = 380 | ≈ 7 620 FCFA |
| Pass semaine | 300 | 100 + 6 + 4,5 = 110,5 | ≈ 190 FCFA |
| Pack 50 scans | 250 | 100 + 5 + 3,75 = 108,75 | ≈ 141 FCFA |

> Le pass semaine et le pack photo sont **écrasés par les 100 FCFA fixes** (−37 %
> et −44 %). Deux options : monter les prix (pass 500, pack 500), ou vendre ces
> deux produits par lots (5 passages, 3 packs). À trancher.

## 3. Créer un paiement

`POST https://geniuspay.ci/api/v1/merchant/payments`

En-têtes : `X-API-Key: pk_sandbox_…` / `pk_live_…`, `X-API-Secret: sk_sandbox_…` /
`sk_live_…`, `Content-Type: application/json`.

| Paramètre | Type | Requis | Notes |
|---|---|---|---|
| `amount` | number | oui | en XOF, **minimum 200** |
| `currency` | string | non | XOF / EUR / USD |
| `payment_method` | string | non | `wave`, `pawapay`, `paystack`, `orange_money`, `mtn_money`, `card`. **Omis → page de checkout hébergée** |
| `gateway` | string | non | `wave`, `pawapay`, `orange_money`, `mtn_momo`, `moov_money` |
| `mmo_provider` | string | non | code PawaPay, ex. `MTN_MOMO_BEN`, `MOOV_BEN` |
| `description` | string | non | max 500 caractères |
| `customer.name/email/phone/country` | string | non | téléphone au format international recommandé |
| `success_url`, `error_url` | string | non | redirections |
| `metadata` | objet | non | renvoyé tel quel dans les réponses **et les webhooks** |

Réponse 201 : `data.reference` (format `MTX-XXXXXXXXXX`), `status: pending`,
`payment_url` (= `checkout_url` en mode checkout), `fees`, `net_amount`,
`environment`, `expires_at`.

Deux modes possibles, et c'est un choix d'architecture :

1. **Checkout hébergé** (sans `payment_method`) : une `checkout_url` unique où le
   client choisit l'opérateur. Le moins de code, mais pas de logos MTN/Moov dans
   notre écran et un aller-retour navigateur.
2. **Paiement ciblé** (`payment_method` + `mmo_provider`) : l'application envoie
   directement sur l'opérateur choisi, ce que demande le cahier des charges
   (écran avec logos et numéro). Un `payment_url` est renvoyé.

La doc indique que le lien de checkout **expire au bout de 24 h**, alors que le
cahier des charges demande 10 minutes. Les deux ne sont pas contradictoires : on
applique notre propre fenêtre de 10 minutes côté serveur et on expire la ligne
`paiements` nous-mêmes, sans dépendre de GeniusPay.

## 4. Vérifier un paiement

`GET /api/v1/merchant/payments/{reference}` (mêmes en-têtes) renvoie
`status` ∈ `pending | processing | completed | failed | expired`, `amount`,
`currency`, `fees`, `net_amount`, `payment_method`, `customer`, `metadata`,
`created_at`, `completed_at`.

C'est **la** source de vérité côté serveur avant d'activer un abonnement.
`GET /api/v1/merchant/payments` liste avec filtres (`status`, `payment_method`,
`from`, `to`, `search`, `per_page`).

## 5. Webhooks et signature

Création : `POST /api/v1/merchant/webhooks` avec `{name, url, events[]}`. Le
secret `whsec_…` n'est affiché **qu'à la création** — à stocker immédiatement.

En-têtes reçus : `X-Webhook-Signature`, `X-Webhook-Timestamp`, `X-Webhook-Event`,
`X-Webhook-Delivery`, `X-Webhook-Environment`, `User-Agent: GeniusPay-Webhook/1.0`.

Signature : **HMAC-SHA256** de `timestamp + "." + corps JSON brut`, avec le
secret `whsec_`. Anti-rejeu : rejeter si `|now - timestamp| > 300 s`.
Événements : `payment.initiated`, `.success`, `.failed`, `.cancelled`,
`.refunded`, `.expired`, `cashout.*`, `webhook.test`.

Payload : `{id, event, timestamp, created_at, data:{reference, amount, currency,
fees, net_amount, status, payment_method, provider, customer_phone, metadata,
merchant_id}, environment, api_version}`.

> Le payload ne porte pas de `metadata` garantie à 100 % dans tous les cas : la
> fonction serveur doit **retrouver le paiement par `data.reference`** et
> seulement utiliser `metadata` comme indice.

## 6. Mode test (sandbox)

- Clés `pk_sandbox_…` / `sk_sandbox_…`, secret webhook `whsec_…` distinct.
- `X-Webhook-Environment: sandbox` et `"environment": "sandbox"` dans le payload.
- Transactions simulées, aucun frais réel.
- Une console de test existe (`labpay.genius.ci`) pour déclencher des paiements
  par opérateur, dont « MTN Mobile Money BJ » et « Moov Money BJ ».

## 7. Paiements récurrents

Il existe une API « Subscription & Billing », mais elle est **adossée à Stripe** :

- endpoint distinct : `POST https://api.geniuspay.ci/v1/merchant/subscriptions`
  (authentification `Authorization: Bearer …`, différente de l'API marchand) ;
- `payment_method` accepté : **`stripe_card` ou `stripe_checkout` uniquement** ;
- montant minimum **500 XOF/mois**, `billing_cycle` ∈ daily, weekly, monthly,
  quarterly, yearly ; `trial_days` max 30 ;
- statuts `trialing`, `active`, `pending`, `past_due`, `cancelled`, `expired`,
  `grace_period_days` (3 par défaut), `reminder_schedule` (`7d`, `3d`, `1d`).

Conclusion : **pas de prélèvement récurrent par Mobile Money**. Le renouvellement
automatique n'est possible que par carte bancaire. Pour MTN/Moov, on applique le
plan B prévu au cahier des charges : rappel à J-3 et J-1, bouton « Renouveler »,
expiration propre, 2 jours de grâce.

## 8. Remboursements et retraits

- Le webhook `payment.refunded` existe, et `cashout.requested/approved/
  completed/failed` pour les retraits.
- `GET /account/balance` donne `available`, `pending`, `total` en XOF ; le site
  annonce un reversement « sous 48 h ».
- **Je n'ai pas trouvé, dans les pages publiques, l'endpoint de création d'un
  remboursement ni celui de demande de retrait** (probablement dans le dashboard).
  À confirmer auprès du support avant d'écrire le code de remboursement.

## 9. Points incertains à confirmer (ne rien coder d'ici là)

1. **Celtiis Cash** : non documenté. À confirmer avec GeniusPay — sinon on
   n'affiche pas l'opérateur.
2. **Remboursements** : endpoint exact, délais, qui porte les frais.
3. **Retraits/versements** : endpoint API ou uniquement dashboard ? fréquence ?
4. **Numéros de test Mobile Money** : la doc ne donne pas de numéros de test
   MTN/Moov (seules les cartes Stripe `4242…` sont documentées). À demander.
5. **Cohérence des bases d'URL** : `geniuspay.ci/api/v1/merchant` (API marchand)
   vs `api.geniuspay.ci/v1/merchant` (subscriptions, Bearer). Laquelle est
   canonique aujourd'hui ?
6. **Frais exacts par opérateur au Bénin** : le barème publié est global ;
   confirmer MTN BJ / Moov BJ, et si les 100 FCFA fixes s'appliquent aux petits
   montants (250–300 FCFA).
7. **Minimum 200 XOF** : confirme que le pack à 250 FCFA passe, mais pas un
   produit à 150 FCFA.
8. **Notification de paiement** : la doc ne décrit pas de canal « push » vers
   l'app ; on utilisera Supabase Realtime + polling de secours.
9. **Règles Google Play / App Store** : à vérifier dans leurs conditions en
   vigueur au moment de publier. Les abonnements numériques vendus dans l'app
   peuvent devoir passer par la facturation des stores ; prévoir un lien web
   (checkout GeniusPay) comme solution de repli.

## 10. Conséquences pour la conception

- Le plan « Pass semaine » à 300 FCFA et le pack à 250 FCFA rapportent moins de
  la moitié du prix à cause des frais fixes → à revoir.
- Pas d'abonnement récurrent Mobile Money → le modèle principal est
  **achat one-shot + rappels**, avec renouvellement optionnel par carte.
- Paiement ciblé par opérateur (`payment_method` + `mmo_provider`) pour garder
  l'écran avec logos et numéro ; repli sur la page hébergée si l'opérateur
  change.
- Le serveur reste seul juge : création de paiement, vérification `GET
  /payments/{reference}`, activation par webhook signé et idempotent.
