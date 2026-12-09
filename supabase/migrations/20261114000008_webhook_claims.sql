-- =============================================================================
-- Réclamation atomique des webhooks : un seul worker traite une livraison.
-- =============================================================================

begin;

alter table public.webhooks_recus
  add column if not exists traitement_jusqua timestamptz,
  add column if not exists tentatives smallint not null default 0;

create or replace function public.reclamer_webhook(
  p_delivery_id text,
  p_evenement text,
  p_reference text
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
begin
  if p_delivery_id is null or length(p_delivery_id) = 0 or length(p_delivery_id) > 255 then
    raise exception 'WEBHOOK_ID_INVALIDE';
  end if;

  insert into public.webhooks_recus
    (delivery_id, evenement, reference_geniuspay, signature_valide, traite)
  values (p_delivery_id, p_evenement, p_reference, true, false)
  on conflict (delivery_id) do nothing;

  update public.webhooks_recus
     set traitement_jusqua = now() + interval '5 minutes',
         tentatives = tentatives + 1,
         evenement = p_evenement,
         reference_geniuspay = p_reference,
         erreur = null
   where delivery_id = p_delivery_id
     and signature_valide
     and not traite
     and (traitement_jusqua is null or traitement_jusqua < now());

  return found;
end;
$$;

create or replace function public.finaliser_webhook(
  p_delivery_id text,
  p_erreur text default null
)
returns void
language sql
security definer
set search_path = public
as $$
  update public.webhooks_recus
     set traite = (p_erreur is null),
         traitement_jusqua = null,
         erreur = left(p_erreur, 500),
         traite_le = case when p_erreur is null then now() else null end
   where delivery_id = p_delivery_id;
$$;

revoke all on function public.reclamer_webhook(text, text, text)
  from public, anon, authenticated;
revoke all on function public.finaliser_webhook(text, text)
  from public, anon, authenticated;
grant execute on function public.reclamer_webhook(text, text, text) to service_role;
grant execute on function public.finaliser_webhook(text, text) to service_role;

commit;
