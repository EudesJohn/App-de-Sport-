\set ON_ERROR_STOP on

do $$
begin
  assert public.reclamer_webhook('livraison-test', 'payment.success', 'MTX-TEST');
  assert not public.reclamer_webhook('livraison-test', 'payment.success', 'MTX-TEST'),
    'un worker concurrent ne peut pas réclamer le même événement';

  perform public.finaliser_webhook('livraison-test', 'erreur_transitoire');
  assert public.reclamer_webhook('livraison-test', 'payment.success', 'MTX-TEST'),
    'un échec doit pouvoir être rejoué';
  perform public.finaliser_webhook('livraison-test', null);
  assert not public.reclamer_webhook('livraison-test', 'payment.success', 'MTX-TEST'),
    'un événement terminé ne doit pas être appliqué deux fois';
  assert (select tentatives from public.webhooks_recus where delivery_id = 'livraison-test') = 2;

  assert not has_function_privilege('authenticated', 'public.reclamer_webhook(text,text,text)', 'EXECUTE');
  assert not has_function_privilege('anon', 'public.finaliser_webhook(text,text)', 'EXECUTE');
  raise notice 'OK  réclamation atomique, rejeu sur erreur et finalisation idempotente';
end;
$$;
