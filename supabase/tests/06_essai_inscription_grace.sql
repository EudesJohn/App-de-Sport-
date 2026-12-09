-- =============================================================================
-- Essai automatique à l'inscription et période de grâce appliquée côté DB.
-- =============================================================================

\set ON_ERROR_STOP on

insert into auth.users (id, email) values
  ('ffffffff-0000-0000-0000-000000000001', 'auto-essai@nutrisnap.test');

do $$
declare fin_abonnement timestamptz;
begin
  select fin into fin_abonnement from public.abonnements
   where utilisateur_id = 'ffffffff-0000-0000-0000-000000000001';
  assert fin_abonnement > now() + interval '6 days';
  assert public.plan_effectif('ffffffff-0000-0000-0000-000000000001') = 'essai_premium';
  assert exists (select 1 from public.essais_utilises
    where utilisateur_id = 'ffffffff-0000-0000-0000-000000000001');

  update public.abonnements
     set debut = now() - interval '9 days', fin = now() - interval '1 day'
   where utilisateur_id = 'ffffffff-0000-0000-0000-000000000001';
  perform public.expirer_abonnements();
  assert public.plan_effectif('ffffffff-0000-0000-0000-000000000001') = 'essai_premium',
    'accès conservé pendant les deux jours de grâce';

  update public.abonnements set fin = now() - interval '3 days'
   where utilisateur_id = 'ffffffff-0000-0000-0000-000000000001';
  assert public.plan_effectif('ffffffff-0000-0000-0000-000000000001') = 'gratuit',
    'retour au plan gratuit après la grâce';

  raise notice 'OK  essai créé à l''inscription et grâce serveur de deux jours';
end;
$$;

select 'TESTS ESSAI ET GRÂCE PASSÉS' as resultat;
