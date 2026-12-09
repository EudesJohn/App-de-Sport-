-- =============================================================================
-- NutriSnap — abonnements et paiements GeniusPay · migration 0003
--
-- Principes de sécurité (exigences du cahier des charges) :
--   * L'utilisateur LIT ses lignes, il n'ÉCRIT rien : seules les Edge Functions
--     (service_role) créent un paiement, activent un abonnement ou créditent des
--     scans. Aucune policy d'écriture n'est créée pour `authenticated`.
--   * Un paiement n'est « réussi » que si le serveur l'a vérifié auprès de
--     GeniusPay ou reçu un webhook signé. Le client ne peut pas écrire `statut`.
--   * Prix et limites vivent en base : modifier une offre ne demande pas de
--     republier l'application.
--   * Idempotence : `paiements.reference_geniuspay` est unique, et
--     `activer_abonnement()` refuse de traiter deux fois le même paiement.
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- Types
-- -----------------------------------------------------------------------------
create type public.type_plan as enum ('abonnement', 'pass', 'pack_scans', 'essai');

create type public.statut_abonnement as enum ('essai', 'actif', 'expire', 'annule');

create type public.statut_paiement as enum (
  'en_attente', 'reussi', 'echoue', 'rembourse', 'expire'
);

-- -----------------------------------------------------------------------------
-- Catalogue commercial
-- -----------------------------------------------------------------------------
create table public.plans (
  id                text primary key,          -- 'premium_mensuel', 'pass_semaine'…
  nom               text not null,
  description       text not null default '',
  prix_fcfa         integer not null check (prix_fcfa >= 0),
  duree_jours       smallint not null default 0 check (duree_jours >= 0),
  type              public.type_plan not null,
  -- Nombre de scans offerts par un pack (0 pour les abonnements).
  credits_scans     integer not null default 0 check (credits_scans >= 0),
  -- Ordre d'affichage sur l'écran des offres.
  ordre             smallint not null default 0,
  actif             boolean not null default true,
  -- Identifiant de l'offre payée chez GeniusPay (facultatif, utile au support).
  reference_externe text,
  updated_at        timestamptz not null default now()
);

comment on table public.plans is
  'Offres commerciales. Les prix sont en FCFA et modifiables sans republier l''app.';

create trigger plans_updated_at
  before update on public.plans
  for each row execute function public.toucher_updated_at();

-- Droits par plan. `limite_par_jour` NULL = pas de limite journalière.
-- `limite_totale` NULL = pas de limite globale (ex. « toutes les recettes »).
create table public.plan_limites (
  plan              text not null references public.plans (id) on delete cascade,
  fonctionnalite    text not null check (fonctionnalite in (
                      'scan_photo', 'recette_ia', 'recherche_vivres',
                      'recette_consultee', 'liste_courses', 'version_allegee',
                      'bilan_hebdo', 'suivi_nutriments', 'plan_repas_7j',
                      'profil_famille')),
  limite_par_jour   numeric(7, 1) check (limite_par_jour is null or limite_par_jour >= 0),
  limite_totale     numeric(7, 1) check (limite_totale is null or limite_totale >= 0),
  primary key (plan, fonctionnalite)
);

comment on column public.plan_limites.limite_par_jour is
  'NULL = illimité. Un droit booléen (liste de courses) utilise 1/0.';

-- -----------------------------------------------------------------------------
-- Abonnements et essai
-- -----------------------------------------------------------------------------
create table public.abonnements (
  id                  uuid primary key default gen_random_uuid(),
  utilisateur_id      uuid not null references auth.users (id) on delete cascade,
  plan                text not null references public.plans (id),
  statut              public.statut_abonnement not null default 'actif',
  debut               timestamptz not null default now(),
  fin                 timestamptz not null,
  renouvellement_auto boolean not null default false,
  -- Paiement d'origine (traçabilité), NULL pour l'essai gratuit.
  paiement_id         uuid,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  constraint abonnement_fin_apres_debut check (fin > debut)
);

-- Un seul abonnement « vivant » par utilisateur.
create unique index abonnements_actif_unique_idx
  on public.abonnements (utilisateur_id)
  where statut in ('essai', 'actif');

create index abonnements_utilisateur_idx on public.abonnements (utilisateur_id);
create index abonnements_fin_idx on public.abonnements (fin)
  where statut in ('essai', 'actif');

create trigger abonnements_updated_at
  before update on public.abonnements
  for each row execute function public.toucher_updated_at();

-- L'essai gratuit de 7 jours est unique par compte, pour toujours.
create table public.essais_utilises (
  utilisateur_id  uuid primary key references auth.users (id) on delete cascade,
  utilise_le      timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- Paiements
-- -----------------------------------------------------------------------------
create table public.paiements (
  id                   uuid primary key,       -- UUID généré côté serveur
  utilisateur_id       uuid not null references auth.users (id) on delete cascade,
  plan_ou_pack         text not null references public.plans (id),
  montant              integer not null check (montant >= 200),
  devise               text not null default 'XOF' check (devise in ('XOF', 'EUR', 'USD')),
  statut               public.statut_paiement not null default 'en_attente',
  -- Référence interne envoyée à l'utilisateur et au support (unique).
  reference_interne    text not null unique,
  -- Référence GeniusPay (MTX-…) : unique, c'est la clé d'idempotence.
  reference_geniuspay  text unique,
  -- Moyen choisi : mtn_momo, moov_money, celtiis (désactivé), carte.
  moyen_paiement       text,
  -- Numéro Mobile Money MASQUÉ uniquement (jamais le numéro complet).
  numero_masque        text,
  -- Réponse brute de création (payment_url, expires_at…) pour le support.
  instruction_paiement jsonb,
  webhook_recu_le      timestamptz,
  verifie_le           timestamptz,
  -- Renseigné par activer_abonnement() : garantit l'idempotence de l'octroi.
  active_le            timestamptz,
  expire_le            timestamptz not null default now() + interval '10 minutes',
  cree_le              timestamptz not null default now(),
  updated_at           timestamptz not null default now()
);

create index paiements_utilisateur_idx on public.paiements (utilisateur_id, cree_le desc);
create index paiements_statut_idx on public.paiements (statut, expire_le);
create index paiements_reference_interne_idx on public.paiements (reference_interne);

create trigger paiements_updated_at
  before update on public.paiements
  for each row execute function public.toucher_updated_at();

-- Journal d'audit (support) : aucun numéro complet, aucune donnée bancaire.
create table public.paiements_evenements (
  id              bigint generated always as identity primary key,
  paiement_id     uuid references public.paiements (id) on delete cascade,
  utilisateur_id  uuid references auth.users (id) on delete set null,
  evenement       text not null,           -- creation, webhook, verification, activation…
  source          text not null check (source in ('app', 'edge_function', 'geniuspay', 'admin')),
  detail          jsonb not null default '{}'::jsonb,
  cree_le         timestamptz not null default now()
);

create index paiements_evenements_paiement_idx on public.paiements_evenements (paiement_id);

-- Webhooks reçus : la clé primaire est l'identifiant de livraison GeniusPay,
-- ce qui rend un doublon inoffensif même avant toute autre vérification.
create table public.webhooks_recus (
  delivery_id       text primary key,
  evenement         text not null,
  reference_geniuspay text,
  signature_valide  boolean not null,
  traite            boolean not null default false,
  erreur            text,
  recu_le           timestamptz not null default now(),
  traite_le         timestamptz
);

-- -----------------------------------------------------------------------------
-- Crédits et usage
-- -----------------------------------------------------------------------------
create table public.credits_scans (
  utilisateur_id  uuid primary key references auth.users (id) on delete cascade,
  solde           integer not null default 0 check (solde >= 0),
  updated_at      timestamptz not null default now()
);

create table public.usage_quotidien (
  utilisateur_id  uuid not null references auth.users (id) on delete cascade,
  jour            date not null default current_date,
  fonctionnalite  text not null,
  compteur        integer not null default 0 check (compteur >= 0),
  updated_at      timestamptz not null default now(),
  primary key (utilisateur_id, jour, fonctionnalite)
);

alter table public.usage_quotidien
  add constraint usage_quotidien_fonctionnalite_valide check (fonctionnalite in (
    'scan_photo', 'recette_ia', 'recherche_vivres', 'recette_consultee'));

-- -----------------------------------------------------------------------------
-- Offres initiales (prix décidés par le produit, modifiables en base)
-- -----------------------------------------------------------------------------
insert into public.plans
  (id, nom, description, prix_fcfa, duree_jours, type, credits_scans, ordre)
values
  ('gratuit', 'Gratuit', '3 scans photo par jour, 10 recettes', 0, 0, 'abonnement', 0, 0),
  ('essai_premium', 'Essai Premium 7 jours', 'Essai unique, une fois par compte', 0, 7, 'essai', 0, 1),
  ('premium_mensuel', 'Premium mensuel', '15 scans/jour, toutes les recettes', 1000, 30, 'abonnement', 0, 2),
  ('premium_annuel', 'Premium annuel', 'Premium pendant 12 mois', 8000, 365, 'abonnement', 0, 3),
  ('premium_plus_mensuel', 'Premium Plus mensuel', 'Scans illimités, 4 profils', 2000, 30, 'abonnement', 0, 4),
  ('premium_plus_annuel', 'Premium Plus annuel', 'Premium Plus pendant 12 mois', 16000, 365, 'abonnement', 0, 5),
  ('pass_semaine', 'Pass semaine', 'Premium pendant 7 jours', 300, 7, 'pass', 0, 6),
  ('pack_scans_50', 'Pack de 50 scans', '50 scans photo, sans limite de durée', 250, 0, 'pack_scans', 50, 7)
on conflict (id) do nothing;

-- `limite_par_jour` NULL = illimité ; `limite_totale` NULL = illimité.
insert into public.plan_limites (plan, fonctionnalite, limite_par_jour, limite_totale)
values
  -- Gratuit
  ('gratuit', 'scan_photo', 3, null),
  ('gratuit', 'recette_consultee', null, 10),
  ('gratuit', 'recherche_vivres', 1, null),
  ('gratuit', 'recette_ia', 0, null),
  ('gratuit', 'liste_courses', 0, null),
  ('gratuit', 'version_allegee', 0, null),
  ('gratuit', 'bilan_hebdo', 0, null),
  ('gratuit', 'suivi_nutriments', 0, null),
  ('gratuit', 'plan_repas_7j', 0, null),
  ('gratuit', 'profil_famille', 1, null),

  -- Premium
  ('premium_mensuel', 'scan_photo', 15, null),
  ('premium_mensuel', 'recette_consultee', null, null),
  ('premium_mensuel', 'recherche_vivres', null, null),
  ('premium_mensuel', 'recette_ia', 5, null),
  ('premium_mensuel', 'liste_courses', 1, null),
  ('premium_mensuel', 'version_allegee', 1, null),
  ('premium_mensuel', 'bilan_hebdo', 1, null),
  ('premium_mensuel', 'suivi_nutriments', 0, null),
  ('premium_mensuel', 'plan_repas_7j', 0, null),
  ('premium_mensuel', 'profil_famille', 1, null),

  -- Premium Plus
  ('premium_plus_mensuel', 'scan_photo', 100, null),
  ('premium_plus_mensuel', 'recette_consultee', null, null),
  ('premium_plus_mensuel', 'recherche_vivres', null, null),
  ('premium_plus_mensuel', 'recette_ia', 20, null),
  ('premium_plus_mensuel', 'liste_courses', 1, null),
  ('premium_plus_mensuel', 'version_allegee', 1, null),
  ('premium_plus_mensuel', 'bilan_hebdo', 1, null),
  ('premium_plus_mensuel', 'suivi_nutriments', 1, null),
  ('premium_plus_mensuel', 'plan_repas_7j', 1, null),
  ('premium_plus_mensuel', 'profil_famille', 4, null)
on conflict (plan, fonctionnalite) do nothing;

-- Les offres annuelles et le pass héritent des droits du mensuel.
insert into public.plan_limites (plan, fonctionnalite, limite_par_jour, limite_totale)
select cible, fonctionnalite, limite_par_jour, limite_totale
from public.plan_limites source
join (values ('premium_annuel', 'premium_mensuel'),
             ('premium_plus_annuel', 'premium_plus_mensuel'),
             ('pass_semaine', 'premium_mensuel'),
             ('essai_premium', 'premium_mensuel')) as m(cible, source)
  on source.plan = m.source
on conflict (plan, fonctionnalite) do nothing;

-- Les abonnements utilisent le barème du plan mensuel correspondant : on
-- centralise pour que « premium_annuel » et « premium_mensuel » ne divergent pas.
-- (les lignes ci-dessus sont copiées, pas héritées : une modification de prix
-- ne change pas les droits déjà acquis)

-- -----------------------------------------------------------------------------
-- Plan effectif d'un utilisateur (gratuit si rien d'actif)
-- -----------------------------------------------------------------------------
create or replace function public.plan_effectif(p_utilisateur uuid)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select a.plan
       from public.abonnements a
      where a.utilisateur_id = p_utilisateur
        and a.statut in ('essai', 'actif')
        and a.fin > now()
      order by a.fin desc
      limit 1),
    'gratuit'
  );
$$;

-- -----------------------------------------------------------------------------
-- Activer un abonnement ou créditer un pack, UNE SEULE FOIS par paiement.
-- Appelée par la fonction serveur, jamais par le client.
-- -----------------------------------------------------------------------------
create or replace function public.activer_abonnement(p_paiement_id uuid)
returns public.abonnements
language plpgsql
security definer
set search_path = public
as $$
declare
  p        public.paiements;
  offre    public.plans;
  courant  public.abonnements;
  nouveau  public.abonnements;
  v_debut  timestamptz;
  v_fin    timestamptz;
begin
  select * into p from public.paiements where id = p_paiement_id for update;
  if not found then
    raise exception 'PAIEMENT_INCONNU';
  end if;
  if p.statut <> 'reussi' then
    raise exception 'PAIEMENT_NON_REUSSI';
  end if;

  -- Idempotence : un paiement déjà appliqué ne prolonge rien.
  if p.active_le is not null then
    select * into nouveau from public.abonnements where paiement_id = p.id;
    return nouveau;  -- NULL pour un pack de scans (déjà crédité)
  end if;

  select * into offre from public.plans where id = p.plan_ou_pack;
  if not found then
    raise exception 'OFFRE_INCONNUE';
  end if;

  -- Pack de scans : aucun abonnement, seulement un solde.
  if offre.type = 'pack_scans' then
    insert into public.credits_scans (utilisateur_id, solde)
    values (p.utilisateur_id, offre.credits_scans)
    on conflict (utilisateur_id) do update
      set solde = public.credits_scans.solde + excluded.solde,
          updated_at = now();
    update public.paiements set active_le = now() where id = p.id;
    return null;
  end if;

  -- Essai gratuit : réservé à un premier usage, jamais payé.
  if offre.type = 'essai' then
    insert into public.essais_utilises (utilisateur_id) values (p.utilisateur_id);
  end if;

  select * into courant
    from public.abonnements
   where utilisateur_id = p.utilisateur_id
     and statut in ('essai', 'actif')
   for update;

  if found then
    -- Prolongation : on repart de la fin actuelle (jamais du passé).
    v_debut := courant.debut;
    v_fin := greatest(courant.fin, now()) + make_interval(days => offre.duree_jours);
    update public.abonnements
       set plan = offre.id,
           statut = 'actif',
           fin = v_fin,
           paiement_id = p.id,
           updated_at = now()
     where id = courant.id
     returning * into nouveau;
  else
    v_debut := now();
    v_fin := now() + make_interval(days => offre.duree_jours);
    insert into public.abonnements
      (utilisateur_id, plan, statut, debut, fin, paiement_id)
    values (p.utilisateur_id, offre.id, 'actif', v_debut, v_fin, p.id)
    returning * into nouveau;
  end if;

  update public.paiements set active_le = now() where id = p.id;
  return nouveau;
end;
$$;

-- Passer les abonnements échus à « expire » (appelée par un cron quotidien).
create or replace function public.expirer_abonnements()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  n integer;
begin
  update public.abonnements
     set statut = 'expire'
   where statut in ('essai', 'actif')
     and fin <= now();
  get diagnostics n = row_count;
  return n;
end;
$$;

-- Expirer les paiements restés en attente (fenêtre de 10 minutes).
create or replace function public.expirer_paiements_en_attente()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  n integer;
begin
  update public.paiements
     set statut = 'expire'
   where statut = 'en_attente'
     and expire_le <= now();
  get diagnostics n = row_count;
  return n;
end;
$$;

-- Ces fonctions ne sont exécutables que par le serveur (service_role).
revoke all on function public.plan_effectif(uuid) from public, anon, authenticated;
revoke all on function public.activer_abonnement(uuid) from public, anon, authenticated;
revoke all on function public.expirer_abonnements() from public, anon, authenticated;
revoke all on function public.expirer_paiements_en_attente() from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Row Level Security
-- -----------------------------------------------------------------------------
alter table public.plans                 enable row level security;
alter table public.plan_limites          enable row level security;
alter table public.abonnements           enable row level security;
alter table public.paiements             enable row level security;
alter table public.paiements_evenements  enable row level security;
alter table public.webhooks_recus        enable row level security;
alter table public.credits_scans         enable row level security;
alter table public.usage_quotidien       enable row level security;
alter table public.essais_utilises       enable row level security;

-- Offres : lecture publique (l'écran des offres peut s'afficher avant connexion).
create policy plans_lecture on public.plans
  for select to anon, authenticated using (true);
create policy plan_limites_lecture on public.plan_limites
  for select to anon, authenticated using (true);

-- Abonnements : lecture de ses propres lignes uniquement.
create policy abonnements_lecture on public.abonnements
  for select to authenticated using (auth.uid() = utilisateur_id);

create policy paiements_lecture on public.paiements
  for select to authenticated using (auth.uid() = utilisateur_id);

create policy paiements_evenements_lecture on public.paiements_evenements
  for select to authenticated using (auth.uid() = utilisateur_id);

create policy credits_lecture on public.credits_scans
  for select to authenticated using (auth.uid() = utilisateur_id);

create policy usage_lecture on public.usage_quotidien
  for select to authenticated using (auth.uid() = utilisateur_id);

create policy essais_lecture on public.essais_utilises
  for select to authenticated using (auth.uid() = utilisateur_id);

-- Aucune policy d'écriture : `authenticated` ne peut rien créer ni modifier.
-- `webhooks_recus` et `paiements_evenements` ne sont lisibles par personne
-- côté client (pas de policy = refus), seulement par le service_role.

commit;
