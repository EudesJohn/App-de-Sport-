-- =============================================================================
-- Essai Premium serveur : utilisateur autorisé une fois, aucun renouvellement.
-- =============================================================================

\set ON_ERROR_STOP on

insert into auth.users (id, email) values
  ('eeeeeeee-0000-0000-0000-000000000001', 'essai@nutrisnap.test'),
  ('eeeeeeee-0000-0000-0000-000000000002', 'autre-essai@nutrisnap.test'),
  ('eeeeeeee-0000-0000-0000-000000000003', 'ancienne-inscription@nutrisnap.test');

do $$
declare
  a public.abonnements;
  b public.abonnements;
begin
  -- L'essai au compte 1 vient du trigger d'inscription.
  select * into a from public.abonnements
   where utilisateur_id = 'eeeeeeee-0000-0000-0000-000000000001';
  assert a.plan = 'essai_premium';
  assert a.statut = 'essai';
  assert a.fin > now() + interval '6 days';
  assert a.fin <= now() + interval '8 days';
  assert not a.renouvellement_auto;
  assert public.plan_effectif('eeeeeeee-0000-0000-0000-000000000001') = 'essai_premium';

  begin
    b := public.demarrer_essai('eeeeeeee-0000-0000-0000-000000000001');
    raise exception 'un essai répété a été accepté';
  exception when others then
    assert sqlerrm = 'ESSAI_DEJA_UTILISE', format('erreur inattendue: %s', sqlerrm);
  end;

  assert (select count(*) from public.abonnements
           where utilisateur_id = 'eeeeeeee-0000-0000-0000-000000000001') = 1;

  -- Ancien compte créé avant l'activation du trigger : activation serveur
  -- autorisée une fois, puis refusée sur les appels suivants.
  delete from public.essais_utilises
   where utilisateur_id = 'eeeeeeee-0000-0000-0000-000000000003';
  update public.abonnements set statut = 'expire',
         debut = now() - interval '10 days', fin = now() - interval '3 days'
   where utilisateur_id = 'eeeeeeee-0000-0000-0000-000000000003';
  a := public.demarrer_essai('eeeeeeee-0000-0000-0000-000000000003');
  assert a.fin > now() + interval '6 days';
  begin
    b := public.demarrer_essai('eeeeeeee-0000-0000-0000-000000000003');
    raise exception 'un ancien compte a reçu deux essais';
  exception when others then
    assert sqlerrm = 'ESSAI_DEJA_UTILISE';
  end;
  raise notice 'OK  essai Premium créé et utilisable une seule fois';
end;
$$;

do $$
begin
  assert has_function_privilege('service_role', 'public.demarrer_essai(uuid)', 'EXECUTE');
  assert not has_function_privilege('authenticated', 'public.demarrer_essai(uuid)', 'EXECUTE');
  raise notice 'OK  démarrage d''essai réservé au serveur';
end;
$$;

select 'TESTS ESSAI SERVEUR PASSÉS' as resultat;
