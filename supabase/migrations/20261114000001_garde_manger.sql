-- =============================================================================
-- NutriSnap — « Mes vivres » (garde-manger) · migration 0002
--
-- Ce que l'utilisateur a chez lui, pour proposer des plats réalisables.
-- Les scores de correspondance ne sont PAS stockés côté serveur : ils dépendent
-- du catalogue local et du garde-manger du moment, ils sont recalculés en
-- millisecondes sur l'appareil (table locale `correspondances_recettes`, qui
-- n'est qu'un cache). Stocker un score côté cloud serait une donnée périmée
-- dès la première modification du garde-manger.
-- =============================================================================

begin;

create table public.garde_manger (
  id              uuid primary key,               -- UUID généré côté client
  utilisateur_id  uuid not null references auth.users (id) on delete cascade,
  -- `aliment_id` peut être NULL si l'utilisateur a saisi un vivre libre
  -- (« poisson séché du marché ») ; le nom est alors conservé tel quel.
  aliment_id      text references public.aliments (id) on delete set null,
  aliment_nom     text not null default '',
  quantite        numeric(6, 2) check (quantite is null or quantite > 0),
  unite           text,
  -- « Utiliser d'abord ce qui va se périmer ».
  prioritaire     boolean not null default false,
  peremption_le   date,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  supprimer_le    timestamptz,
  constraint garde_manger_identifie check (aliment_id is not null or length(aliment_nom) > 0),
  constraint garde_manger_unite_valide check (
    unite is null or unite in ('cuillere_soupe', 'cuillere_cafe', 'louche', 'bol',
                               'tasse', 'poignee', 'morceau', 'part', 'verre',
                               'tranche', 'sachet', 'assiette', 'portion', 'gramme')
  )
);

-- Un même aliment ne doit apparaître qu'une fois dans un garde-manger actif.
create unique index garde_manger_aliment_unique_idx
  on public.garde_manger (utilisateur_id, aliment_id)
  where supprimer_le is null and aliment_id is not null;

create index garde_manger_utilisateur_idx
  on public.garde_manger (utilisateur_id)
  where supprimer_le is null;

create trigger garde_manger_updated_at
  before update on public.garde_manger
  for each row execute function public.toucher_updated_at();

alter table public.garde_manger enable row level security;

create policy garde_manger_lecture on public.garde_manger
  for select to authenticated using (auth.uid() = utilisateur_id);
create policy garde_manger_ecriture on public.garde_manger
  for insert to authenticated with check (auth.uid() = utilisateur_id);
create policy garde_manger_maj on public.garde_manger
  for update to authenticated using (auth.uid() = utilisateur_id)
  with check (auth.uid() = utilisateur_id);
create policy garde_manger_suppression on public.garde_manger
  for delete to authenticated using (auth.uid() = utilisateur_id);

commit;
