-- =============================================================================
-- NutriSnap — quota des analyses photo anonymes · migration 0005
--
-- Le scan photo coûte un appel Gemini : on le protège même quand l'appelant
-- n'a pas encore de compte (l'application fonctionne sans authentification).
-- Le quota des comptes connectés reste géré par `consommer_droit()` ; cette
-- table ne sert qu'aux appareils anonymes, avec une limite par adresse IP.
--
-- Aucune donnée personnelle : uniquement l'IP de l'appel (fournie par Supabase)
-- et un compteur journalier. Les lignes de plus de 7 jours sont purgées par la
-- fonction de consommation.
-- =============================================================================

begin;

create table if not exists public.analyses_photo_ip (
  ip         text        not null,
  jour       date        not null default current_date,
  compteur   integer     not null default 0,
  updated_at timestamptz not null default now(),
  primary key (ip, jour)
);

alter table public.analyses_photo_ip enable row level security;

comment on table public.analyses_photo_ip is
  'Compteur d''analyses photo par IP et par jour, pour les appels anonymes. Service role uniquement.';

-- Incrémente le compteur du jour si la limite n'est pas atteinte.
-- Atomique : deux appels simultanés ne peuvent pas dépasser la limite.
create or replace function public.consommer_analyse_ip(
  p_ip     text,
  p_limite integer default 3
)
returns table (autorise boolean, utilise integer, limite integer)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_compteur integer;
begin
  if p_ip is null or length(trim(p_ip)) = 0 then
    raise exception 'IP_REQUISE';
  end if;
  if p_limite < 1 then
    raise exception 'LIMITE_INVALIDE';
  end if;

  -- Purge opportuniste : la table reste minuscule.
  delete from public.analyses_photo_ip where jour < current_date - 7;

  insert into public.analyses_photo_ip (ip, jour, compteur)
  values (left(p_ip, 64), current_date, 1)
  on conflict on constraint analyses_photo_ip_pkey do update
    set compteur = public.analyses_photo_ip.compteur + 1,
        updated_at = now()
    where public.analyses_photo_ip.compteur < p_limite
  returning compteur into v_compteur;

  if v_compteur is not null then
    return query select true, v_compteur, p_limite;
    return;
  end if;

  select a.compteur into v_compteur
    from public.analyses_photo_ip a
   where a.ip = left(p_ip, 64)
     and a.jour = current_date;

  return query select false, coalesce(v_compteur, 0), p_limite;
end;
$$;

-- Seul le serveur (service_role) consomme ce quota.
revoke all on function public.consommer_analyse_ip(text, integer)
  from public, anon, authenticated;

commit;
