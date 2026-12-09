-- =============================================================================
-- NutriSnap — privilèges explicites pour les tables d'abonnement · migration 0006
--
-- La RLS filtre les lectures utilisateur ; les GRANT ci-dessous définissent
-- séparément les opérations permises. Aucune écriture de données sensibles
-- n'est accordée aux rôles anon/authenticated.
-- =============================================================================

begin;

-- Retirer d'éventuels privilèges hérités des privilèges par défaut Supabase.
revoke all privileges on table
  public.plans,
  public.plan_limites,
  public.abonnements,
  public.paiements,
  public.paiements_evenements,
  public.webhooks_recus,
  public.credits_scans,
  public.usage_quotidien,
  public.essais_utilises
from anon, authenticated;

-- Les événements d'audit contiennent des détails internes destinés au support,
-- pas à l'historique client. Retirer aussi la policy créée précédemment.
drop policy if exists paiements_evenements_lecture on public.paiements_evenements;

-- Le catalogue tarifaire et ses limites sont consultables avant connexion.
grant select on table public.plans, public.plan_limites to anon, authenticated;

-- Un utilisateur connecté ne peut lire que ses propres lignes grâce aux
-- policies RLS de la migration abonnements. Les tables de webhooks restent
-- exclusivement serveur/support.
grant select on table
  public.abonnements,
  public.paiements,
  public.credits_scans,
  public.usage_quotidien,
  public.essais_utilises
to authenticated;

-- Droits minimaux utilisés par les Edge Functions via la clé service_role.
-- Les écritures de crédits, usages et abonnements sont faites par des
-- fonctions SECURITY DEFINER ; l'Edge Function écrit directement paiements,
-- événements d'audit et reçus de webhook.
grant select on table
  public.plans,
  public.plan_limites,
  public.abonnements,
  public.credits_scans,
  public.usage_quotidien,
  public.essais_utilises
to service_role;

grant select, insert, update on table public.paiements to service_role;
grant select, insert on table public.paiements_evenements to service_role;
grant select, insert, update on table public.webhooks_recus to service_role;
grant usage, select on sequence public.paiements_evenements_id_seq to service_role;

-- SECURITY DEFINER n'est pas une raison pour laisser l'exécution publique.
-- Les Edge Functions appellent les fonctions d'écriture avec service_role.
revoke all on function public.plan_effectif(uuid)
  from public, anon, authenticated;
revoke all on function public.activer_abonnement(uuid)
  from public, anon, authenticated;
revoke all on function public.expirer_abonnements()
  from public, anon, authenticated;
revoke all on function public.expirer_paiements_en_attente()
  from public, anon, authenticated;
revoke all on function public.consommer_droit(uuid, text, integer)
  from public, anon, authenticated;
revoke all on function public.etat_droits(uuid)
  from public, anon, authenticated;
revoke all on function public.mes_droits()
  from public, anon;

grant execute on function public.plan_effectif(uuid) to service_role;
grant execute on function public.activer_abonnement(uuid) to service_role;
grant execute on function public.expirer_abonnements() to service_role;
grant execute on function public.expirer_paiements_en_attente() to service_role;
grant execute on function public.consommer_droit(uuid, text, integer) to service_role;
grant execute on function public.etat_droits(uuid) to service_role;
grant execute on function public.mes_droits() to authenticated;

commit;
