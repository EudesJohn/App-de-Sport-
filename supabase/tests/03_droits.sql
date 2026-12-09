-- =============================================================================
-- Tests de `consommer_droit` / `etat_droits` (migration 0004).
-- =============================================================================

\set ON_ERROR_STOP on

insert into auth.users (id, email) values
  ('cccccccc-0000-0000-0000-000000000001', 'gratuit@nutrisnap.test'),
  ('cccccccc-0000-0000-0000-000000000002', 'premium@nutrisnap.test');

delete from public.abonnements where utilisateur_id in
  ('cccccccc-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0000-000000000002');
delete from public.essais_utilises where utilisateur_id in
  ('cccccccc-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0000-000000000002');

-- -----------------------------------------------------------------------------
-- 1. Plan gratuit : 3 scans par jour, puis refus
-- -----------------------------------------------------------------------------
do $$
declare r record; i integer;
begin
  for i in 1..3 loop
    select * into r from public.consommer_droit('cccccccc-0000-0000-0000-000000000001', 'scan_photo');
    assert r.autorise, format('scan %s devrait être autorisé', i);
    assert r.plan = 'gratuit';
    assert r.utilise_jour = i, format('compteur %s attendu, %s trouvé', i, r.utilise_jour);
  end loop;

  select * into r from public.consommer_droit('cccccccc-0000-0000-0000-000000000001', 'scan_photo');
  assert not r.autorise, 'le 4e scan doit être refusé';
  assert r.limite_jour = 3;
  assert r.message like '%pack de 50 scans%', format('message inattendu : %s', r.message);
  raise notice 'OK  gratuit : 3 scans puis refus avec message clair';
end;
$$;

-- -----------------------------------------------------------------------------
-- 2. Fonctionnalité non incluse (IA sur le plan gratuit)
-- -----------------------------------------------------------------------------
do $$
declare r record;
begin
  select * into r from public.consommer_droit('cccccccc-0000-0000-0000-000000000001', 'recette_ia');
  assert not r.autorise, 'recette_ia ne doit pas être incluse dans le plan gratuit';
  raise notice 'OK  fonctionnalité non incluse refusée';
end;
$$;

-- -----------------------------------------------------------------------------
-- 3. Pack de scans : les crédits prennent le relais après la limite du jour
-- -----------------------------------------------------------------------------
do $$
declare r record;
begin
  insert into public.credits_scans (utilisateur_id, solde)
  values ('cccccccc-0000-0000-0000-000000000001', 2)
  on conflict (utilisateur_id) do update set solde = 2;

  select * into r from public.consommer_droit('cccccccc-0000-0000-0000-000000000001', 'scan_photo');
  assert r.autorise, 'un crédit doit autoriser le scan';
  assert r.source = 'credit', format('source attendue credit, %s', r.source);
  assert r.scans_restants = 1;

  select * into r from public.consommer_droit('cccccccc-0000-0000-0000-000000000001', 'scan_photo');
  assert r.autorise and r.scans_restants = 0;

  select * into r from public.consommer_droit('cccccccc-0000-0000-0000-000000000001', 'scan_photo');
  assert not r.autorise, 'les crédits épuisés doivent refuser';
  raise notice 'OK  packs de scans consommés après la limite du jour';
end;
$$;

-- -----------------------------------------------------------------------------
-- 4. Premium : 15 scans par jour, retours à 0
-- -----------------------------------------------------------------------------
do $$
declare r record; i integer;
begin
  update public.credits_scans set solde = 0
   where utilisateur_id = 'cccccccc-0000-0000-0000-000000000002';

  insert into public.paiements
    (id, utilisateur_id, plan_ou_pack, montant, statut, reference_interne, reference_geniuspay)
  values
    ('dddddddd-0000-0000-0000-000000000001', 'cccccccc-0000-0000-0000-000000000002',
     'premium_mensuel', 1000, 'reussi', 'NUTRI-PREM', 'MTX-PREM');
  perform public.activer_abonnement('dddddddd-0000-0000-0000-000000000001');

  for i in 1..15 loop
    select * into r from public.consommer_droit('cccccccc-0000-0000-0000-000000000002', 'scan_photo');
    assert r.autorise, format('scan premium %s refusé', i);
    assert r.plan = 'premium_mensuel';
  end loop;
  select * into r from public.consommer_droit('cccccccc-0000-0000-0000-000000000002', 'scan_photo');
  assert not r.autorise, 'le 16e scan premium doit être refusé';
  assert r.limite_jour = 15;
  raise notice 'OK  premium : 15 scans par jour';
end;
$$;

-- -----------------------------------------------------------------------------
-- 5. Limite totale du plan gratuit : 10 recettes consultées
-- -----------------------------------------------------------------------------
do $$
declare r record; i integer;
begin
  for i in 1..10 loop
    select * into r from public.consommer_droit('cccccccc-0000-0000-0000-000000000001', 'recette_consultee');
    assert r.autorise, format('recette %s refusée', i);
  end loop;
  select * into r from public.consommer_droit('cccccccc-0000-0000-0000-000000000001', 'recette_consultee');
  assert not r.autorise, 'la 11e recette doit être refusée';
  assert r.message like '%limite de 10%', format('message inattendu : %s', r.message);
  raise notice 'OK  plan gratuit : 10 recettes au total';
end;
$$;

-- -----------------------------------------------------------------------------
-- 6. Réinitialisation : un autre jour repart à zéro
-- -----------------------------------------------------------------------------
do $$
declare r record;
begin
  update public.usage_quotidien
     set jour = current_date - 1
   where utilisateur_id = 'cccccccc-0000-0000-0000-000000000001'
     and fonctionnalite = 'scan_photo';

  select * into r from public.consommer_droit('cccccccc-0000-0000-0000-000000000001', 'scan_photo');
  assert r.autorise, 'le quota doit se réinitialiser le lendemain';
  assert r.utilise_jour = 1, format('nouveau compteur attendu 1, %s', r.utilise_jour);
  raise notice 'OK  quota réinitialisé le lendemain';
end;
$$;

-- -----------------------------------------------------------------------------
-- 7. État des droits lisible par l'utilisateur, sans exposer les autres
-- -----------------------------------------------------------------------------
grant select on public.usage_quotidien, public.credits_scans to authenticated;
grant execute on function public.mes_droits() to authenticated;

do $$
declare etat jsonb;
begin
  perform set_config('request.jwt.claim.sub', 'cccccccc-0000-0000-0000-000000000002', true);
  execute 'set local role authenticated';
  select public.mes_droits() into etat;
  execute 'reset role';
  perform set_config('request.jwt.claim.sub', '', true);

  assert etat ->> 'plan' = 'premium_mensuel',
    format('plan attendu premium_mensuel, trouvé %s', etat ->> 'plan');
  assert (etat -> 'limites' -> 'scan_photo' ->> 'jour')::numeric = 15;
  raise notice 'OK  mes_droits() renvoie le plan et les limites du bon utilisateur';
end;
$$;

select 'TESTS DROITS PASSÉS' as resultat;
