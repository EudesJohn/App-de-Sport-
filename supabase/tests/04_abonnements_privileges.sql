-- =============================================================================
-- Contrôle des privilèges SQL des tables et fonctions d'abonnement.
-- =============================================================================

\set ON_ERROR_STOP on

do $$
declare
  t text;
begin
  -- Le catalogue est lisible sans compte, mais jamais modifiable par un client.
  assert has_table_privilege('anon', 'public.plans', 'SELECT');
  assert has_table_privilege('authenticated', 'public.plan_limites', 'SELECT');
  assert not has_table_privilege('anon', 'public.plans', 'INSERT');
  assert not has_table_privilege('authenticated', 'public.plan_limites', 'UPDATE');

  -- Les tables personnelles sont en lecture seule côté client ; RLS limite les
  -- lignes visibles à auth.uid(). Les webhooks ne sont pas exposés au client.
  foreach t in array array[
    'public.abonnements',
    'public.paiements',
    'public.credits_scans',
    'public.usage_quotidien',
    'public.essais_utilises'
  ] loop
    assert has_table_privilege('authenticated', t, 'SELECT'),
      format('SELECT authenticated manquant sur %s', t);
    assert not has_table_privilege('authenticated', t, 'INSERT'),
      format('INSERT authenticated interdit sur %s', t);
    assert not has_table_privilege('authenticated', t, 'UPDATE'),
      format('UPDATE authenticated interdit sur %s', t);
    assert not has_table_privilege('authenticated', t, 'DELETE'),
      format('DELETE authenticated interdit sur %s', t);
  end loop;
  assert not has_table_privilege('anon', 'public.paiements', 'SELECT');
  assert not has_table_privilege('authenticated', 'public.paiements_evenements', 'SELECT');
  assert not has_table_privilege('authenticated', 'public.webhooks_recus', 'SELECT');

  -- Les RPC mutantes sont serveur uniquement. mes_droits() est la seule
  -- fonction de lecture de cet ensemble exposée à la session utilisateur.
  assert has_function_privilege('service_role', 'public.activer_abonnement(uuid)', 'EXECUTE');
  assert not has_function_privilege('authenticated', 'public.activer_abonnement(uuid)', 'EXECUTE');
  assert has_function_privilege('service_role', 'public.consommer_droit(uuid,text,integer)', 'EXECUTE');
  assert not has_function_privilege('authenticated', 'public.consommer_droit(uuid,text,integer)', 'EXECUTE');
  assert has_function_privilege('authenticated', 'public.mes_droits()', 'EXECUTE');
  assert not has_function_privilege('anon', 'public.mes_droits()', 'EXECUTE');

  -- Le rôle serveur a les droits directs requis par les Edge Functions.
  assert has_table_privilege('service_role', 'public.paiements', 'INSERT');
  assert has_table_privilege('service_role', 'public.paiements', 'UPDATE');
  assert has_table_privilege('service_role', 'public.webhooks_recus', 'INSERT');

  raise notice 'OK  privilèges d''abonnement minimaux et fonctions serveur protégées';
end;
$$;

select 'TESTS PRIVILEGES ABONNEMENTS PASSÉS' as resultat;
