-- =============================================================================
-- Attribution automatique de l'essai à l'inscription + grâce gérée serveur.
-- =============================================================================

begin;

create or replace function public.accorder_essai_a_inscription()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_plan public.plans;
begin
  select * into v_plan from public.plans
   where id = 'essai_premium' and actif and type = 'essai';
  if not found then return new; end if;

  insert into public.essais_utilises (utilisateur_id)
  values (new.id)
  on conflict (utilisateur_id) do nothing;

  insert into public.abonnements
    (utilisateur_id, plan, statut, debut, fin, renouvellement_auto)
  select new.id, v_plan.id, 'essai', now(),
         now() + make_interval(days => v_plan.duree_jours), false
   where not exists (
     select 1 from public.abonnements
      where utilisateur_id = new.id and statut in ('essai', 'actif')
   );

  return new;
end;
$$;

drop trigger if exists on_auth_user_created_trial on auth.users;
create trigger on_auth_user_created_trial
  after insert on auth.users
  for each row execute function public.accorder_essai_a_inscription();

revoke all on function public.accorder_essai_a_inscription()
  from public, anon, authenticated;

create or replace function public.plan_effectif(p_utilisateur uuid)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (
      select a.plan
        from public.abonnements a
       where a.utilisateur_id = p_utilisateur
         and a.statut in ('essai', 'actif', 'annule', 'expire')
         and a.fin + interval '2 days' > now()
       order by a.fin desc
       limit 1
    ),
    'gratuit'
  );
$$;

create or replace function public.expirer_abonnements()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare n integer;
begin
  update public.abonnements
     set statut = 'expire'
   where statut in ('essai', 'actif', 'annule')
     and fin <= now();
  get diagnostics n = row_count;
  return n;
end;
$$;

-- Renvoie l'abonnement encore effectif, y compris pendant les deux jours de
-- grâce après expiration. Aucune écriture d'abonnement n'est faite par le client.
create or replace function public.etat_droits(p_utilisateur uuid)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'plan', public.plan_effectif(p_utilisateur),
    'abonnement', (
      select jsonb_build_object(
        'plan', a.plan,
        'statut', case when a.fin <= now() then 'expire' else a.statut::text end,
        'fin', a.fin,
        'renouvellement_auto', a.renouvellement_auto
      )
      from public.abonnements a
      where a.utilisateur_id = p_utilisateur
        and a.statut in ('essai', 'actif', 'annule', 'expire')
        and a.fin + interval '2 days' > now()
      order by a.fin desc
      limit 1
    ),
    'scans_restants', coalesce((
      select c.solde from public.credits_scans c
      where c.utilisateur_id = p_utilisateur
    ), 0),
    'essai_deja_utilise', exists (
      select 1 from public.essais_utilises e
      where e.utilisateur_id = p_utilisateur
    ),
    'limites', coalesce((
      select jsonb_object_agg(
        l.fonctionnalite,
        jsonb_build_object(
          'jour', l.limite_par_jour,
          'total', l.limite_totale,
          'utilise_jour', coalesce((
            select u.compteur from public.usage_quotidien u
            where u.utilisateur_id = p_utilisateur
              and u.jour = current_date
              and u.fonctionnalite = l.fonctionnalite
          ), 0)
        )
      )
      from public.plan_limites l
      where l.plan = public.plan_effectif(p_utilisateur)
    ), '{}'::jsonb)
  );
$$;

revoke all on function public.plan_effectif(uuid) from public, anon, authenticated;
grant execute on function public.plan_effectif(uuid) to service_role;
revoke all on function public.etat_droits(uuid) from public, anon, authenticated;
grant execute on function public.etat_droits(uuid) to service_role;
revoke all on function public.expirer_abonnements() from public, anon, authenticated;
grant execute on function public.expirer_abonnements() to service_role;

commit;
