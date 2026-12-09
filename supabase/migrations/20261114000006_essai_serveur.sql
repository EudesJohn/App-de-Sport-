-- =============================================================================
-- Essai Premium : activation authentifiée, serveur uniquement, une fois/compte
-- =============================================================================

begin;

create or replace function public.demarrer_essai(p_utilisateur uuid)
returns public.abonnements
language plpgsql
security definer
set search_path = public
as $$
declare
  v_offre public.plans;
  v_abonnement public.abonnements;
begin
  if p_utilisateur is null then
    raise exception 'UTILISATEUR_REQUIS';
  end if;

  -- Sérialise deux activations pour le même compte.
  perform 1 from auth.users where id = p_utilisateur for update;
  if not found then raise exception 'UTILISATEUR_INCONNU'; end if;
  if exists (select 1 from public.essais_utilises where utilisateur_id = p_utilisateur) then
    raise exception 'ESSAI_DEJA_UTILISE';
  end if;

  select * into v_offre
    from public.plans
   where id = 'essai_premium'
     and type = 'essai'
     and actif;
  if not found then
    raise exception 'ESSAI_INDISPONIBLE';
  end if;

  if exists (
    select 1 from public.abonnements
     where utilisateur_id = p_utilisateur
       and statut in ('essai', 'actif')
       and fin > now()
  ) then
    raise exception 'ABONNEMENT_DEJA_ACTIF';
  end if;

  -- La PK sur utilisateur_id arbitre aussi les demandes simultanées.
  begin
    insert into public.essais_utilises (utilisateur_id) values (p_utilisateur);
  exception when unique_violation then
    raise exception 'ESSAI_DEJA_UTILISE';
  end;

  -- Une ancienne ligne étiquetée active mais déjà échue ne doit pas empêcher
  -- l'essai à cause de l'index unique partiel.
  update public.abonnements set statut = 'expire'
   where utilisateur_id = p_utilisateur and statut in ('actif', 'essai') and fin <= now();

  insert into public.abonnements
    (utilisateur_id, plan, statut, debut, fin, renouvellement_auto)
  values
    (p_utilisateur, v_offre.id, 'essai', now(),
     now() + make_interval(days => v_offre.duree_jours), false)
  returning * into v_abonnement;

  return v_abonnement;
end;
$$;

revoke all on function public.demarrer_essai(uuid) from public, anon, authenticated;
grant execute on function public.demarrer_essai(uuid) to service_role;

commit;
