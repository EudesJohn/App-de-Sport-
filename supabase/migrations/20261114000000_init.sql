-- =============================================================================
-- NutriSnap — schéma Supabase (PostgreSQL)
-- Migration 0001 · Novembre 2026
--
-- Principes :
--   * Les calories sont calculées par l'application à partir de aliments.kcal_100g.
--     Aucune colonne de ce schéma ne stocke une calorie « inventée par l'IA ».
--   * Les identifiants des lignes créées hors ligne sont générés côté client
--     (UUID v4), ce qui rend la synchronisation idempotente.
--   * Toutes les tables personnelles sont protégées par RLS (auth.uid()).
--   * Le catalogue (aliments, mesures, recettes) est en lecture seule pour les
--     clients ; il est alimenté par le service_role (script d'import, étape 2).
-- =============================================================================

begin;

-- Nécessaire pour gen_random_uuid() sur les anciennes instances.
create extension if not exists pgcrypto;

-- -----------------------------------------------------------------------------
-- Types
-- -----------------------------------------------------------------------------
create type public.sexe as enum ('femme', 'homme');

create type public.niveau_activite as enum ('sedentaire', 'legere', 'moderee');

create type public.type_repas as enum ('petit_dejeuner', 'dejeuner', 'diner', 'collation');

create type public.source_repas as enum ('photo', 'recette', 'manuel', 'mode_leger');

create type public.type_sauce as enum ('legere', 'moyenne', 'grasse', 'aucune');

-- -----------------------------------------------------------------------------
-- Utilitaire : mise à jour automatique de updated_at
-- -----------------------------------------------------------------------------
create or replace function public.toucher_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- -----------------------------------------------------------------------------
-- profiles : profil utilisateur synchronisé (1-1 avec auth.users)
-- -----------------------------------------------------------------------------
create table public.profiles (
  id                      uuid primary key references auth.users (id) on delete cascade,
  nom                     text not null default '',
  sexe                    public.sexe,
  age_ans                 smallint check (age_ans is null or age_ans between 18 and 120),
  taille_cm               numeric(5, 1) check (taille_cm is null or taille_cm between 100 and 230),
  poids_kg                numeric(5, 1) check (poids_kg is null or poids_kg between 30 and 350),
  poids_cible_kg          numeric(5, 1) check (poids_cible_kg is null or poids_cible_kg between 30 and 350),
  niveau_activite         public.niveau_activite not null default 'legere',
  rythme_kg_semaine       numeric(3, 2) not null default 0.50
                            check (rythme_kg_semaine between 0.25 and 1.00),
  objectif_kcal           numeric(6, 0) check (objectif_kcal is null or objectif_kcal >= 1200),
  besoin_entretien_kcal   numeric(6, 0) check (besoin_entretien_kcal is null or besoin_entretien_kcal > 0),
  mb_kcal                 numeric(6, 0),
  enceinte_allaitante     boolean not null default false,
  maladie_chronique       boolean not null default false,
  consentement_le         timestamptz,
  locale                  text not null default 'fr',
  onboarding_termine      boolean not null default false,
  created_at              timestamptz not null default now(),
  updated_at              timestamptz not null default now(),
  supprimer_le            timestamptz
);

comment on column public.profiles.objectif_kcal is
  'Objectif calculé par l''app (Mifflin-St Jeor + déficit, plancher 1200/1500 kcal). Jamais saisi librement.';

create trigger profiles_updated_at
  before update on public.profiles
  for each row execute function public.toucher_updated_at();

-- Création automatique du profil à l'inscription.
create or replace function public.creer_profil_utilisateur()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id) values (new.id)
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.creer_profil_utilisateur();

-- -----------------------------------------------------------------------------
-- Catalogue : aliments, mesures, recettes
-- -----------------------------------------------------------------------------
create table public.aliments (
  id                text primary key,
  nom               text not null,
  categorie         text not null,
  kcal_100g         numeric(6, 1) not null check (kcal_100g >= 0),
  proteines_100g    numeric(5, 1) not null default 0 check (proteines_100g >= 0),
  glucides_100g     numeric(5, 1) not null default 0 check (glucides_100g >= 0),
  lipides_100g      numeric(5, 1) not null default 0 check (lipides_100g >= 0),
  est_plat          boolean not null default false,
  est_personnalise  boolean not null default false,
  -- Traçabilité exigée par le cahier des charges (§7) : chaque ligne dit d'où elle vient.
  source            text not null default 'saisie_utilisateur',
  source_ref        text,
  version           integer not null default 1 check (version >= 1),
  cree_le           timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  supprimer_le      timestamptz,
  constraint aliments_macros_coherentes check (
    -- Contrôle de cohérence énergétique (tolérance large : fibres, eau, arrondis).
    abs(kcal_100g - (4 * proteines_100g + 4 * glucides_100g + 9 * lipides_100g))
      <= greatest(30, 0.20 * kcal_100g)
  )
);

create index aliments_version_idx on public.aliments (version);
create index aliments_categorie_idx on public.aliments (categorie);
-- Index de recherche simple. La recherche tolérante aux fautes de frappe et aux
-- accents est faite localement par l'app (domain/catalog/food_catalog.dart) :
-- le serveur ne sert qu'à la synchronisation du catalogue.
create index aliments_nom_idx on public.aliments (lower(nom));

create trigger aliments_updated_at
  before update on public.aliments
  for each row execute function public.toucher_updated_at();

create table public.mesures (
  id          uuid primary key default gen_random_uuid(),
  aliment_id  text not null references public.aliments (id) on delete cascade,
  unite       text not null,  -- slug : cuillere_soupe, bol, louche…
  libelle     text not null,  -- affichage : « cuillère à soupe »
  quantite    numeric(5, 2) not null default 1 check (quantite > 0),
  grammes     numeric(7, 1) not null check (grammes > 0),
  unique (aliment_id, unite),
  constraint mesures_unite_valide check (
    unite in ('cuillere_soupe', 'cuillere_cafe', 'louche', 'bol', 'tasse',
              'poignee', 'morceau', 'part', 'verre', 'tranche', 'sachet',
              'assiette', 'portion')
  )
);

create index mesures_aliment_idx on public.mesures (aliment_id);

create table public.recettes (
  id              text primary key,
  nom             text not null,
  description     text not null default '',
  parts           smallint not null check (parts between 1 and 50),
  portion_texte   text not null default '1 part',
  temps_minutes   smallint not null default 0 check (temps_minutes >= 0),
  etapes          jsonb not null default '[]'::jsonb,
  tags            text[] not null default '{}',
  version_recette text,  -- id de la recette « riche » si version allégée
  source          text not null default 'nutrisnap',
  version         integer not null default 1,
  updated_at      timestamptz not null default now(),
  supprimer_le    timestamptz
);

create trigger recettes_updated_at
  before update on public.recettes
  for each row execute function public.toucher_updated_at();

create table public.recette_ingredients (
  id          uuid primary key default gen_random_uuid(),
  recette_id  text not null references public.recettes (id) on delete cascade,
  aliment_id  text not null references public.aliments (id),
  quantite    numeric(5, 2) not null check (quantite > 0),
  unite       text not null,
  note        text
);

create index recette_ingredients_recette_idx on public.recette_ingredients (recette_id);

-- -----------------------------------------------------------------------------
-- Journal : repas et lignes de repas
-- -----------------------------------------------------------------------------
create table public.repas (
  id              uuid primary key,  -- UUID généré côté client (offline first)
  utilisateur_id  uuid not null references auth.users (id) on delete cascade,
  date_jour       date not null,
  type_repas      public.type_repas not null,
  source          public.source_repas not null default 'manuel',
  total_kcal      numeric(7, 1) not null default 0 check (total_kcal >= 0),
  note            text,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  supprimer_le    timestamptz
);

create index repas_utilisateur_jour_idx on public.repas (utilisateur_id, date_jour desc);
create index repas_updated_at_idx on public.repas (updated_at);

create trigger repas_updated_at
  before update on public.repas
  for each row execute function public.toucher_updated_at();

create table public.repas_lignes (
  id            uuid primary key,  -- UUID client
  repas_id      uuid not null references public.repas (id) on delete cascade,
  aliment_id    text,              -- peut être null : aliment personnalisé supprimé
  aliment_nom   text not null,
  grammes       numeric(7, 1) not null check (grammes > 0),
  unite         text,
  quantite      numeric(5, 2),
  -- Valeurs FIGÉES au moment de la saisie : l'historique ne change pas si le
  -- catalogue est mis à jour (F2.5). Elles sont calculées par l'app, pas par l'IA.
  kcal          numeric(7, 1) not null check (kcal >= 0),
  proteines_g   numeric(6, 1) not null default 0 check (proteines_g >= 0),
  glucides_g    numeric(6, 1) not null default 0 check (glucides_g >= 0),
  lipides_g     numeric(6, 1) not null default 0 check (lipides_g >= 0),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create index repas_lignes_repas_idx on public.repas_lignes (repas_id);

create trigger repas_lignes_updated_at
  before update on public.repas_lignes
  for each row execute function public.toucher_updated_at();

-- -----------------------------------------------------------------------------
-- Suivi : poids, eau, marche
-- -----------------------------------------------------------------------------
create table public.suivi_poids (
  id              uuid primary key,
  utilisateur_id  uuid not null references auth.users (id) on delete cascade,
  date_jour       date not null,
  poids_kg        numeric(5, 1) not null check (poids_kg between 30 and 350),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  unique (utilisateur_id, date_jour)
);

create trigger suivi_poids_updated_at
  before update on public.suivi_poids
  for each row execute function public.toucher_updated_at();

create table public.suivi_eau (
  id              uuid primary key,
  utilisateur_id  uuid not null references auth.users (id) on delete cascade,
  date_jour       date not null,
  verres          smallint not null default 0 check (verres between 0 and 40),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  unique (utilisateur_id, date_jour)
);

create trigger suivi_eau_updated_at
  before update on public.suivi_eau
  for each row execute function public.toucher_updated_at();

create table public.activite_marche (
  id              uuid primary key,
  utilisateur_id  uuid not null references auth.users (id) on delete cascade,
  date_jour       date not null,
  pas             integer not null default 0 check (pas >= 0),
  minutes         smallint not null default 0 check (minutes between 0 and 600),
  kcal_brulees    numeric(6, 1) not null default 0 check (kcal_brulees >= 0),
  compensation    boolean not null default false,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);

create index activite_marche_utilisateur_jour_idx
  on public.activite_marche (utilisateur_id, date_jour desc);

create trigger activite_marche_updated_at
  before update on public.activite_marche
  for each row execute function public.toucher_updated_at();

-- -----------------------------------------------------------------------------
-- IA : cache d'analyses, quota quotidien, paramètres
-- -----------------------------------------------------------------------------
create table public.analyses_photo (
  id              uuid primary key default gen_random_uuid(),
  utilisateur_id  uuid not null references auth.users (id) on delete cascade,
  photo_hash      text not null,  -- SHA-256 de la photo compressée
  plat_hash       text,           -- hash « plat + sauce + portions » (cache partagé)
  plat_nom        text,
  confiance       numeric(3, 2) check (confiance is null or confiance between 0 and 1),
  -- Réponse brute validée de Gemini : aliments + portions, JAMAIS de calories.
  -- (« analyse » est un mot réservé PostgreSQL, d'où le suffixe _json.)
  analyse_json    jsonb not null,
  sauce           public.type_sauce,
  modele          text not null default 'gemini-flash',
  source_mode     text not null default 'gemini'
                    check (source_mode in ('gemini', 'mlkit', 'manuel', 'cache')),
  created_at      timestamptz not null default now(),
  expire_le       timestamptz not null default now() + interval '90 days',
  unique (utilisateur_id, photo_hash)
);

create index analyses_photo_cache_idx
  on public.analyses_photo (utilisateur_id, plat_hash);

create table public.quotas_ia (
  utilisateur_id  uuid not null references auth.users (id) on delete cascade,
  jour            date not null default current_date,
  analyses        smallint not null default 0 check (analyses >= 0),
  limite          smallint not null default 3 check (limite > 0),
  updated_at      timestamptz not null default now(),
  primary key (utilisateur_id, jour)
);

create table public.parametres_app (
  cle          text primary key,
  valeur       jsonb not null,
  description  text not null default '',
  updated_at   timestamptz not null default now()
);

insert into public.parametres_app (cle, valeur, description) values
  ('limites_ia',    '{"analyses_par_jour": 3}', 'Quota gratuit d''analyses photo par utilisateur et par jour'),
  ('marche',        '{"minutes_max_par_jour": 45, "kcal_par_kg_par_minute": 0.05}', 'Plafond de compensation par la marche'),
  ('sante',         '{"kcal_min_femme": 1200, "kcal_min_homme": 1500, "perte_max_kg_semaine": 1.0, "imc_cible_min": 18.5}', 'Seuils de sécurité santé'),
  ('vision',        '{"modele": "gemini-2.5-flash", "max_pixels": 1024, "qualite_jpeg": 70, "fourchette_haute": 0.20}', 'Paramètres d''analyse photo')
on conflict (cle) do nothing;

create table public.catalogue_versions (
  version       integer primary key,
  nb_aliments   integer not null default 0,
  nb_recettes   integer not null default 0,
  notes         text not null default '',
  publie_le     timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- Fonction atomique de quota (appelée UNIQUEMENT par l'Edge Function)
-- -----------------------------------------------------------------------------
create or replace function public.consommer_quota_ia(
  p_utilisateur uuid,
  p_limite      smallint default null
)
returns table (autorise boolean, analyses smallint, limite smallint)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_limite   smallint;
  v_analyses smallint;
begin
  select coalesce(
           p_limite,
           (select (valeur ->> 'analyses_par_jour')::smallint
              from public.parametres_app where cle = 'limites_ia'),
           3::smallint
         )
    into v_limite;

  insert into public.quotas_ia as q (utilisateur_id, jour, analyses, limite)
  values (p_utilisateur, current_date, 1, v_limite)
  on conflict (utilisateur_id, jour) do update
    set analyses   = q.analyses + 1,
        limite     = greatest(q.limite, excluded.limite),
        updated_at = now()
    where q.analyses < greatest(q.limite, excluded.limite)
  returning q.analyses, q.limite into v_analyses, v_limite;

  if v_analyses is null then
    -- Quota déjà atteint : on relit l'état courant sans incrémenter.
    select q.analyses, q.limite
      into v_analyses, v_limite
      from public.quotas_ia q
     where q.utilisateur_id = p_utilisateur and q.jour = current_date;
    return query select false, coalesce(v_analyses, v_limite), v_limite;
  end if;

  return query select true, v_analyses, v_limite;
end;
$$;

revoke all on function public.consommer_quota_ia(uuid, smallint) from public;
revoke all on function public.consommer_quota_ia(uuid, smallint) from anon;
revoke all on function public.consommer_quota_ia(uuid, smallint) from authenticated;

-- -----------------------------------------------------------------------------
-- Row Level Security
-- -----------------------------------------------------------------------------
alter table public.profiles            enable row level security;
alter table public.aliments            enable row level security;
alter table public.mesures             enable row level security;
alter table public.recettes            enable row level security;
alter table public.recette_ingredients enable row level security;
alter table public.repas               enable row level security;
alter table public.repas_lignes        enable row level security;
alter table public.suivi_poids         enable row level security;
alter table public.suivi_eau           enable row level security;
alter table public.activite_marche     enable row level security;
alter table public.analyses_photo      enable row level security;
alter table public.quotas_ia           enable row level security;
alter table public.parametres_app      enable row level security;
alter table public.catalogue_versions  enable row level security;

-- Profil : chacun ne voit et ne modifie que le sien.
create policy profils_lecture on public.profiles
  for select to authenticated using (auth.uid() = id);
create policy profils_maj on public.profiles
  for update to authenticated using (auth.uid() = id) with check (auth.uid() = id);
create policy profils_insertion on public.profiles
  for insert to authenticated with check (auth.uid() = id);
create policy profils_suppression on public.profiles
  for delete to authenticated using (auth.uid() = id);

-- Journal et suivi : lecture/écriture réservées au propriétaire.
create policy repas_lecture on public.repas
  for select to authenticated using (auth.uid() = utilisateur_id);
create policy repas_ecriture on public.repas
  for insert to authenticated with check (auth.uid() = utilisateur_id);
create policy repas_maj on public.repas
  for update to authenticated using (auth.uid() = utilisateur_id)
  with check (auth.uid() = utilisateur_id);
create policy repas_suppression on public.repas
  for delete to authenticated using (auth.uid() = utilisateur_id);

create policy repas_lignes_lecture on public.repas_lignes
  for select to authenticated using (
    exists (select 1 from public.repas r
             where r.id = repas_id and r.utilisateur_id = auth.uid())
  );
create policy repas_lignes_ecriture on public.repas_lignes
  for insert to authenticated with check (
    exists (select 1 from public.repas r
             where r.id = repas_id and r.utilisateur_id = auth.uid())
  );
create policy repas_lignes_maj on public.repas_lignes
  for update to authenticated using (
    exists (select 1 from public.repas r
             where r.id = repas_id and r.utilisateur_id = auth.uid())
  ) with check (
    exists (select 1 from public.repas r
             where r.id = repas_id and r.utilisateur_id = auth.uid())
  );
create policy repas_lignes_suppression on public.repas_lignes
  for delete to authenticated using (
    exists (select 1 from public.repas r
             where r.id = repas_id and r.utilisateur_id = auth.uid())
  );

create policy suivi_poids_tout on public.suivi_poids
  for all to authenticated using (auth.uid() = utilisateur_id)
  with check (auth.uid() = utilisateur_id);

create policy suivi_eau_tout on public.suivi_eau
  for all to authenticated using (auth.uid() = utilisateur_id)
  with check (auth.uid() = utilisateur_id);

create policy activite_marche_tout on public.activite_marche
  for all to authenticated using (auth.uid() = utilisateur_id)
  with check (auth.uid() = utilisateur_id);

create policy analyses_photo_lecture on public.analyses_photo
  for select to authenticated using (auth.uid() = utilisateur_id);
create policy analyses_photo_suppression on public.analyses_photo
  for delete to authenticated using (auth.uid() = utilisateur_id);
-- Insertion réservée à l'Edge Function (service_role) : le client ne peut pas
-- fabriquer un résultat d'analyse dans le cache.

create policy quotas_lecture on public.quotas_ia
  for select to authenticated using (auth.uid() = utilisateur_id);

-- Catalogue : lecture pour tout utilisateur connecté, écriture service_role only.
create policy aliments_lecture on public.aliments
  for select to authenticated using (supprimer_le is null);
create policy mesures_lecture on public.mesures
  for select to authenticated using (true);
create policy recettes_lecture on public.recettes
  for select to authenticated using (supprimer_le is null);
create policy recette_ingredients_lecture on public.recette_ingredients
  for select to authenticated using (true);
create policy parametres_lecture on public.parametres_app
  for select to authenticated using (true);
create policy catalogue_versions_lecture on public.catalogue_versions
  for select to authenticated using (true);

-- -----------------------------------------------------------------------------
-- Storage : photos de repas, privées, purge après 30 jours
-- -----------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos-repas', 'photos-repas', false, 1048576, array['image/jpeg'])
on conflict (id) do nothing;

create policy photos_repas_insertion on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'photos-repas'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy photos_repas_lecture on storage.objects
  for select to authenticated
  using (
    bucket_id = 'photos-repas'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy photos_repas_suppression on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'photos-repas'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

commit;
