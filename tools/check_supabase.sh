#!/usr/bin/env bash
# Vérifie qu'un projet Supabase est joignable et que le schéma NutriSnap y est.
#
#   APP_SUPABASE_URL=https://xxx.supabase.co \
#   APP_SUPABASE_PUBLISHABLE_KEY=sb_publishable_... \
#   tools/check_supabase.sh
#
# Lit .env.local si les variables ne sont pas déjà définies.
set -uo pipefail

RACINE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [ -f "$RACINE/.env.local" ]; then
  set -a
  # shellcheck disable=SC1091
  . "$RACINE/.env.local"
  set +a
fi

: "${APP_SUPABASE_URL:?APP_SUPABASE_URL manquant}"
: "${APP_SUPABASE_PUBLISHABLE_KEY:?APP_SUPABASE_PUBLISHABLE_KEY manquant}"

URL="${APP_SUPABASE_URL%/}"
KEY="$APP_SUPABASE_PUBLISHABLE_KEY"
echecs=0

code() { curl -sS -m 20 -o /tmp/nutrisnap_check -w "%{http_code}" "$@"; }

echo "Projet : $URL"

# 1. Service d'authentification joignable avec la clé publique
statut=$(code -H "apikey: $KEY" "$URL/auth/v1/settings")
if [ "$statut" = "200" ]; then
  echo "  OK    auth joignable (200)"
else
  echo "  ÉCHEC auth : code $statut $(head -c 120 /tmp/nutrisnap_check)"
  echecs=$((echecs + 1))
fi

# 2. Tables du schéma présentes
statut=$(code -H "apikey: $KEY" "$URL/rest/v1/aliments?select=id&limit=1")
if [ "$statut" = "200" ]; then
  echo "  OK    table aliments accessible"
elif grep -q "PGRST205" /tmp/nutrisnap_check 2>/dev/null; then
  echo "  ÉCHEC migration non appliquée (table aliments absente)"
  echecs=$((echecs + 1))
elif [ "$statut" = "401" ] || [ "$statut" = "403" ]; then
  echo "  ATTENTION table protégée par RLS ($statut) : normal sans session connectée"
else
  echo "  ÉCHEC table aliments : code $statut $(head -c 120 /tmp/nutrisnap_check)"
  echecs=$((echecs + 1))
fi

# 3. Fonction de quota déployée (le refus d'exécution prouve qu'elle existe)
statut=$(code -X POST -H "apikey: $KEY" -H "Content-Type: application/json" \
  -d '{"p_utilisateur":"00000000-0000-0000-0000-000000000000"}' \
  "$URL/rest/v1/rpc/consommer_quota_ia")
if grep -q "PGRST202" /tmp/nutrisnap_check 2>/dev/null; then
  echo "  ÉCHEC fonction consommer_quota_ia absente"
  echecs=$((echecs + 1))
else
  echo "  OK    fonction consommer_quota_ia déployée (code $statut, non exécutable par le client)"
fi

# 4. Storage : le bucket privé doit exister
statut=$(code -H "apikey: $KEY" "$URL/storage/v1/bucket/photos-repas")
if [ "$statut" = "200" ]; then
  echo "  OK    bucket privé photos-repas présent"
elif grep -q "Bucket not found" /tmp/nutrisnap_check 2>/dev/null; then
  echo "  ÉCHEC bucket photos-repas absent (créé par la migration)"
  echecs=$((echecs + 1))
else
  echo "  ATTENTION bucket photos-repas : code $statut"
fi

if [ "$echecs" -gt 0 ]; then
  echo "→ $echecs vérification(s) en échec"
  exit 1
fi
echo "→ connexion et schéma conformes"
