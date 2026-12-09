-- =============================================================================
-- NutriSnap — application des limites de plan · migration 0004
--
-- Une seule fonction serveur décide : `consommer_droit()`. Toutes les
-- fonctionnalités payantes (scan photo, recettes IA, vivres, recettes) passent
-- par elle. Le téléphone ne calcule jamais ses propres limites.
--
-- Règles :
--   * plan effectif (abonnement actif, sinon gratuit) ;
--   * limite journalière issue de `plan_limites` (NULL = illimité) ;
--   * limite totale (ex. 10 recettes) ;
--   * pour les scans : si la limite du jour est atteinte, on puise dans les
--     crédits achetés (pack de 50) avant de refuser ;
--   * incrément atomique : deux requêtes simultanées ne peuvent pas dépasser
--     la limite.
-- =============================================================================

begin;

create or replace function public.consommer_droit(
  p_utilisateur    uuid,
  p_fonctionnalite text,
  p_quantite       integer default 1
)
returns table (
  autorise      boolean,
  plan          text,
  utilise_jour  numeric,
  limite_jour   numeric,
  source        text,
  scans_restants integer,
  message       text
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_plan          text;
  v_limite_jour   numeric;
  v_limite_totale numeric;
  v_utilise_jour  numeric;
  v_utilise_total numeric;
  v_compteur      numeric;
  v_credits       integer := 0;
  v_ligne         record;
begin
  if p_quantite < 1 then
    raise exception 'QUANTITE_INVALIDE';
  end if;

  v_plan := public.plan_effectif(p_utilisateur);

  select l.limite_par_jour, l.limite_totale
    into v_limite_jour, v_limite_totale
    from public.plan_limites l
   where l.plan = v_plan
     and l.fonctionnalite = p_fonctionnalite;

  -- Fonctionnalité absente du plan : 0 par défaut (droit non inclus).
  if not found then
    return query select false, v_plan, 0::numeric, 0::numeric, 'plan',
      coalesce((select c.solde from public.credits_scans c where c.utilisateur_id = p_utilisateur), 0),
      'Cette fonctionnalité n''est pas incluse dans ton offre.';
    return;
  end if;

  select coalesce(sum(u.compteur), 0)
    into v_utilise_total
    from public.usage_quotidien u
   where u.utilisateur_id = p_utilisateur
     and u.fonctionnalite = p_fonctionnalite;

  select coalesce(c.solde, 0) into v_credits
    from public.credits_scans c
   where c.utilisateur_id = p_utilisateur;

  -- Limite totale (ex. 10 recettes du plan gratuit).
  if v_limite_totale is not null and v_utilise_total + p_quantite > v_limite_totale then
    return query select false, v_plan, v_utilise_total, v_limite_jour, 'plan', v_credits,
      format('Tu as atteint ta limite de %s pour cette fonctionnalité.', v_limite_totale::int);
    return;
  end if;

  -- Limite journalière : on garantit la ligne du jour (compteur 0), puis on
  -- incrémente sous condition. L'UPDATE verrouille la ligne : deux appels
  -- simultanés ne peuvent pas dépasser la limite, et la toute première
  -- consommation de la journée est contrôlée comme les autres.
  insert into public.usage_quotidien
    (utilisateur_id, jour, fonctionnalite, compteur)
  values (p_utilisateur, current_date, p_fonctionnalite, 0)
  on conflict on constraint usage_quotidien_pkey do nothing;

  update public.usage_quotidien u
     set compteur = u.compteur + p_quantite,
         updated_at = now()
   where u.utilisateur_id = p_utilisateur
     and u.jour = current_date
     and u.fonctionnalite = p_fonctionnalite
     and (v_limite_jour is null or u.compteur + p_quantite <= v_limite_jour)
  returning u.compteur into v_compteur;

  if v_compteur is not null then
    return query select true, v_plan, v_compteur, v_limite_jour, 'plan', v_credits, null::text;
    return;
  end if;

  -- Limite du jour atteinte : les crédits de scans prennent le relais.
  if p_fonctionnalite = 'scan_photo' and v_credits >= p_quantite then
    update public.credits_scans
       set solde = solde - p_quantite,
           updated_at = now()
     where utilisateur_id = p_utilisateur
       and solde >= p_quantite;
    if found then
      select coalesce(sum(u.compteur), 0) into v_utilise_jour
        from public.usage_quotidien u
       where u.utilisateur_id = p_utilisateur
         and u.jour = current_date
         and u.fonctionnalite = p_fonctionnalite;
      return query select true, v_plan, v_utilise_jour, v_limite_jour, 'credit',
        v_credits - p_quantite, 'Scan décompté de ton pack.'::text;
      return;
    end if;
  end if;

  select coalesce(u.compteur, 0) into v_utilise_jour
    from public.usage_quotidien u
   where u.utilisateur_id = p_utilisateur
     and u.jour = current_date
     and u.fonctionnalite = p_fonctionnalite;

  return query select false, v_plan, coalesce(v_utilise_jour, 0), v_limite_jour, 'plan', v_credits,
    case
      when p_fonctionnalite = 'scan_photo'
        then format('Tu as utilisé tes %s scans du jour. Passe à Premium ou achète un pack de 50 scans.',
                    coalesce(v_limite_jour, 0)::int)
      else format('Limite du jour atteinte (%s).', coalesce(v_limite_jour, 0)::int)
    end;
end;
$$;

-- État des droits, pour afficher les compteurs dans l'application.
create or replace function public.etat_droits(p_utilisateur uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_plan text;
  v_resultat jsonb;
begin
  if p_utilisateur is null then
    raise exception 'UTILISATEUR_REQUIS';
  end if;
  v_plan := public.plan_effectif(p_utilisateur);

  select jsonb_build_object(
    'plan', v_plan,
    'abonnement', (
      select jsonb_build_object('plan', a.plan, 'statut', a.statut, 'fin', a.fin,
                                'renouvellement_auto', a.renouvellement_auto)
        from public.abonnements a
       where a.utilisateur_id = p_utilisateur
         and a.statut in ('essai', 'actif')
       limit 1
    ),
    'scans_restants', coalesce((select c.solde from public.credits_scans c
                                where c.utilisateur_id = p_utilisateur), 0),
    'essai_deja_utilise', exists(select 1 from public.essais_utilises e
                                  where e.utilisateur_id = p_utilisateur),
    'limites', coalesce((
      select jsonb_object_agg(l.fonctionnalite,
               jsonb_build_object('jour', l.limite_par_jour,
                                  'total', l.limite_totale,
                                  'utilise_jour', coalesce((
                                    select u.compteur from public.usage_quotidien u
                                     where u.utilisateur_id = p_utilisateur
                                       and u.jour = current_date
                                       and u.fonctionnalite = l.fonctionnalite), 0)))
        from public.plan_limites l
       where l.plan = v_plan), '{}'::jsonb)
  ) into v_resultat;

  return v_resultat;
end;
$$;

-- Variante destinée à l'application : elle ne peut lire QUE son propre état
-- (l'identifiant vient du JWT, jamais du client).
create or replace function public.mes_droits()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select public.etat_droits(auth.uid());
$$;

-- Seul le serveur consomme des droits ; l'utilisateur peut lire son état.
revoke all on function public.consommer_droit(uuid, text, integer) from public, anon, authenticated;
revoke all on function public.etat_droits(uuid) from public, anon, authenticated;

grant execute on function public.mes_droits() to authenticated;

commit;
