-- =============================================================================
-- Tests des abonnements et paiements (migration 0003).
-- Vérifie : catalogue d'offres, plan effectif, activation idempotente,
-- prolongation, pack de scans, essai unique, expiration, RLS en lecture seule.
-- =============================================================================

\set ON_ERROR_STOP on

-- Utilisateurs de test (le trigger crée leur profil).
insert into auth.users (id, email) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'abonne@nutrisnap.test'),
  ('aaaaaaaa-0000-0000-0000-000000000002', 'autre@nutrisnap.test');

-- Ces scénarios testent le plan gratuit et l'achat hors période d'essai.
-- L'attribution automatique à l'inscription est vérifiée séparément en 06.
delete from public.abonnements where utilisateur_id in
  ('aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000002');
delete from public.essais_utilises where utilisateur_id in
  ('aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000002');

-- -----------------------------------------------------------------------------
-- 1. Catalogue commercial
-- -----------------------------------------------------------------------------
do $$
declare n integer; l integer;
begin
  select count(*) into n from public.plans where actif;
  assert n = 8, format('8 offres attendues, trouvé %s', n);
  select count(*) into l from public.plan_limites;
  assert l >= 30, format('limites manquantes (%s)', l);

  -- Les droits Premium Plus dépassent ceux de Premium.
  assert (select limite_par_jour from public.plan_limites
           where plan = 'premium_plus_mensuel' and fonctionnalite = 'scan_photo')
       > (select limite_par_jour from public.plan_limites
           where plan = 'premium_mensuel' and fonctionnalite = 'scan_photo');
  raise notice 'OK  catalogue d''offres et limites cohérents (% offres, % limites)', n, l;
end;
$$;

-- -----------------------------------------------------------------------------
-- 2. Plan effectif : gratuit par défaut
-- -----------------------------------------------------------------------------
do $$
begin
  assert public.plan_effectif('aaaaaaaa-0000-0000-0000-000000000001') = 'gratuit',
    'un nouvel utilisateur doit être en gratuit';
  raise notice 'OK  plan effectif par défaut = gratuit';
end;
$$;

-- -----------------------------------------------------------------------------
-- 3. Paiement réussi → abonnement actif, une seule fois
-- -----------------------------------------------------------------------------
insert into public.paiements
  (id, utilisateur_id, plan_ou_pack, montant, statut, reference_interne,
   reference_geniuspay, moyen_paiement, numero_masque, verifie_le)
values
  ('bbbbbbbb-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001',
   'premium_mensuel', 1000, 'reussi', 'NUTRI-1', 'MTX-AAAA000001',
   'mtn_momo', '+229****1234', now());

do $$
declare
  a public.abonnements;
  b public.abonnements;
  fin_apres_premier timestamptz;
begin
  a := public.activer_abonnement('bbbbbbbb-0000-0000-0000-000000000001');
  assert a.id is not null, 'aucun abonnement créé';
  assert a.plan = 'premium_mensuel';
  assert a.statut = 'actif';
  assert a.fin > now() + interval '29 days', 'durée de 30 jours attendue';
  fin_apres_premier := a.fin;

  -- Deuxième appel (webhook reçu deux fois) : rien ne doit bouger.
  b := public.activer_abonnement('bbbbbbbb-0000-0000-0000-000000000001');
  assert b.fin = fin_apres_premier, 'un paiement rejoué ne doit pas prolonger';
  assert public.plan_effectif('aaaaaaaa-0000-0000-0000-000000000001') = 'premium_mensuel';

  raise notice 'OK  activation idempotente (fin inchangée au 2e appel)';
end;
$$;

-- -----------------------------------------------------------------------------
-- 4. Un second paiement prolonge à partir de la fin actuelle
-- -----------------------------------------------------------------------------
insert into public.paiements
  (id, utilisateur_id, plan_ou_pack, montant, statut, reference_interne,
   reference_geniuspay, verifie_le)
values
  ('bbbbbbbb-0000-0000-0000-000000000002', 'aaaaaaaa-0000-0000-0000-000000000001',
   'premium_annuel', 8000, 'reussi', 'NUTRI-2', 'MTX-AAAA000002', now());

do $$
declare
  avant timestamptz;
  apres timestamptz;
begin
  select fin into avant from public.abonnements
   where utilisateur_id = 'aaaaaaaa-0000-0000-0000-000000000001';
  perform public.activer_abonnement('bbbbbbbb-0000-0000-0000-000000000002');
  select fin into apres from public.abonnements
   where utilisateur_id = 'aaaaaaaa-0000-0000-0000-000000000001';
  assert apres > avant + interval '360 days', 'l''annuel doit rallonger de 365 jours';
  assert (select count(*) from public.abonnements
           where utilisateur_id = 'aaaaaaaa-0000-0000-0000-000000000001') = 1,
    'un seul abonnement vivant à la fois';
  raise notice 'OK  prolongation à partir de la fin actuelle';
end;
$$;

-- -----------------------------------------------------------------------------
-- 5. Pack de scans : crédité une seule fois
-- -----------------------------------------------------------------------------
insert into public.paiements
  (id, utilisateur_id, plan_ou_pack, montant, statut, reference_interne,
   reference_geniuspay, verifie_le)
values
  ('bbbbbbbb-0000-0000-0000-000000000003', 'aaaaaaaa-0000-0000-0000-000000000002',
   'pack_scans_50', 250, 'reussi', 'NUTRI-3', 'MTX-AAAA000003', now());

do $$
declare v_solde integer;
begin
  insert into public.credits_scans (utilisateur_id, solde)
  values ('aaaaaaaa-0000-0000-0000-000000000002', 5)
  on conflict (utilisateur_id) do update set solde = 5;

  perform public.activer_abonnement('bbbbbbbb-0000-0000-0000-000000000003');
  perform public.activer_abonnement('bbbbbbbb-0000-0000-0000-000000000003');

  select c.solde into v_solde from public.credits_scans c
   where c.utilisateur_id = 'aaaaaaaa-0000-0000-0000-000000000002';
  assert v_solde = 55, format('solde attendu 55, trouvé %s', v_solde);
  -- Un pack n'ouvre aucun abonnement.
  assert public.plan_effectif('aaaaaaaa-0000-0000-0000-000000000002') = 'gratuit';
  raise notice 'OK  pack crédité une seule fois (5 + 50 = 55)';
end;
$$;

-- -----------------------------------------------------------------------------
-- 6. Un paiement « en attente » n'active rien
-- -----------------------------------------------------------------------------
insert into public.paiements
  (id, utilisateur_id, plan_ou_pack, montant, statut, reference_interne)
values
  ('bbbbbbbb-0000-0000-0000-000000000004', 'aaaaaaaa-0000-0000-0000-000000000002',
   'premium_mensuel', 1000, 'en_attente', 'NUTRI-4');

do $$
begin
  begin
    perform public.activer_abonnement('bbbbbbbb-0000-0000-0000-000000000004');
    raise exception 'un paiement en attente a été activé';
  exception when others then
    assert sqlerrm = 'PAIEMENT_NON_REUSSI', format('erreur inattendue : %s', sqlerrm);
  end;
  raise notice 'OK  paiement en attente refusé';
end;
$$;

-- -----------------------------------------------------------------------------
-- 7. Essai gratuit : une seule fois par compte
-- -----------------------------------------------------------------------------
do $$
begin
  insert into public.essais_utilises (utilisateur_id)
  values ('aaaaaaaa-0000-0000-0000-000000000001');
  begin
    insert into public.essais_utilises (utilisateur_id)
    values ('aaaaaaaa-0000-0000-0000-000000000001');
    raise exception 'essai accordé deux fois';
  exception when unique_violation then null;
  end;
  raise notice 'OK  essai gratuit unique par compte';
end;
$$;

-- -----------------------------------------------------------------------------
-- 8. Expiration : abonnement échu → gratuit, paiement expiré
-- -----------------------------------------------------------------------------
do $$
declare n integer;
begin
  -- Simule un abonnement arrivé à échéance (le CHECK impose fin > debut).
  update public.abonnements
     set debut = now() - interval '40 days',
         fin = now() - interval '1 day'
   where utilisateur_id = 'aaaaaaaa-0000-0000-0000-000000000001';

  n := public.expirer_abonnements();
  assert n = 1, format('1 abonnement à expirer attendu, %s', n);
   assert public.plan_effectif('aaaaaaaa-0000-0000-0000-000000000001') = 'premium_annuel',
     'les droits sont conservés pendant les deux jours de grâce';

  update public.paiements set expire_le = now() - interval '1 minute'
   where id = 'bbbbbbbb-0000-0000-0000-000000000004';
  n := public.expirer_paiements_en_attente();
  assert n = 1, format('1 paiement à expirer attendu, %s', n);
  raise notice 'OK  expiration des abonnements et des paiements en attente';
end;
$$;

-- -----------------------------------------------------------------------------
-- 9. RLS : lecture seule pour l'utilisateur
-- -----------------------------------------------------------------------------
grant select on public.abonnements, public.paiements, public.credits_scans,
  public.usage_quotidien, public.plans, public.plan_limites to authenticated;

do $$
declare n integer;
begin
  perform set_config('request.jwt.claim.sub', 'aaaaaaaa-0000-0000-0000-000000000002', true);
  execute 'set local role authenticated';

  select count(*) into n from public.abonnements where utilisateur_id = 'aaaaaaaa-0000-0000-0000-000000000001';
  assert n = 0, 'fuite : un utilisateur voit l''abonnement d''un autre';

  select count(*) into n from public.plans;
  assert n = 8, 'les offres doivent être lisibles';

  begin
    insert into public.abonnements (utilisateur_id, plan, statut, fin)
    values ('aaaaaaaa-0000-0000-0000-000000000002', 'premium_mensuel', 'actif', now() + interval '30 days');
    raise exception 'un client a pu créer un abonnement';
  exception when insufficient_privilege then null;
  end;

  begin
    update public.paiements set statut = 'reussi'
     where utilisateur_id = 'aaaaaaaa-0000-0000-0000-000000000002';
    raise exception 'un client a pu modifier un paiement';
  exception when insufficient_privilege then null;
  end;

  execute 'reset role';
  perform set_config('request.jwt.claim.sub', '', true);
  raise notice 'OK  RLS : lecture de ses lignes, écriture impossible';
end;
$$;

select 'TESTS ABONNEMENTS PASSÉS' as resultat;
