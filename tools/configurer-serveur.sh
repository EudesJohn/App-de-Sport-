#!/usr/bin/env bash
# Configure le projet NutriSnap (Supabase + Gemini) puis construit l'APK réel.
#
# Prérequis : remplir .env.local à la racine du projet, puis lancer :
#   bash tools/configurer-serveur.sh
#
# Le script passe par l'API Management Supabase (HTTPS) : aucun accès direct à
# PostgreSQL n'est nécessaire. Il ne réaffiche jamais les secrets.

set -euo pipefail
cd "$(dirname "$0")/.."

if [[ ! -f .env.local ]]; then
  echo "✗ .env.local absent. Copie .env.example en .env.local et remplis-le." >&2
  exit 1
fi

set -a
# shellcheck disable=SC1091
source .env.local
set +a

manquant=0
for variable in SUPABASE_ACCESS_TOKEN SUPABASE_PROJECT_REF; do
  if [[ -z "${!variable:-}" ]]; then
    echo "✗ $variable n'est pas rempli dans .env.local" >&2
    manquant=1
  fi
done
[[ $manquant -eq 1 ]] && exit 1

REF="$SUPABASE_PROJECT_REF"
export SUPABASE_ACCESS_TOKEN
API="https://api.supabase.com/v1/projects/$REF"
AUTH_HEADER="Authorization: Bearer $SUPABASE_ACCESS_TOKEN"

sql() {
  local fichier="$1"
  local code
  code=$(jq -n --rawfile query "$fichier" '{query: $query}' \
    | curl -sS -o /tmp/nutrisnap-sql.json -w '%{http_code}' \
        -X POST "$API/database/query" \
        -H "$AUTH_HEADER" -H 'Content-Type: application/json' --data-binary @-)
  if [[ "$code" != "200" && "$code" != "201" ]]; then
    echo "✗ Requête SQL refusée (HTTP $code) :" >&2
    cat /tmp/nutrisnap-sql.json >&2
    exit 1
  fi
}

echo "→ 1/6 Lecture de l'historique des migrations"
historique=$(jq -n '{query: "select version from supabase_migrations.schema_migrations order by version"}' \
  | curl -fsS -X POST "$API/database/query" \
      -H "$AUTH_HEADER" -H 'Content-Type: application/json' --data-binary @-)
jq -e 'type == "array"' <<< "$historique" >/dev/null || {
  echo "✗ Historique introuvable : initialiser le schéma via Supabase CLI avant ce script." >&2
  exit 1
}
echo "→ 2/6 Application des migrations manquantes"
for migration in supabase/migrations/*.sql; do
  version=$(basename "$migration" .sql | cut -d_ -f1)
  nom=$(basename "$migration" .sql | cut -d_ -f2-)
  if jq -e --arg v "$version" 'any(.[]; .version == $v)' <<< "$historique" >/dev/null; then
    continue
  fi
  echo "  · $nom"
  # La migration et sa trace sont validées dans la même transaction ; un
  # déploiement interrompu ne rejoue pas une migration déjà appliquée.
  sql_temp=$(mktemp)
  awk -v version="$version" -v nom="$nom" '
    /^commit;/ {
      printf "insert into supabase_migrations.schema_migrations (version, name) values (\047%s\047, \047%s\047);\n", version, nom;
    }
    {print}
  ' "$migration" > "$sql_temp"
  sql "$sql_temp"
  rm -f "$sql_temp"
done

echo "→ 3/6 Clé Gemini pour la fonction analyze-meal"
if [[ -n "${GEMINI_API_KEY:-}" ]]; then
  code=$(curl -sS -o /tmp/nutrisnap-secrets.json -w '%{http_code}' \
    -X POST "$API/secrets" \
    -H "$AUTH_HEADER" -H 'Content-Type: application/json' \
    -d "$(jq -n --arg k "$GEMINI_API_KEY" '[{name: "GEMINI_API_KEY", value: $k}]')")
  if [[ "$code" != "200" && "$code" != "201" ]]; then
    echo "✗ Enregistrement du secret refusé (HTTP $code) :" >&2
    cat /tmp/nutrisnap-secrets.json >&2
    exit 1
  fi
  echo "  ✓ Clé Gemini enregistrée"
else
  echo "  ⚠ GEMINI_API_KEY vide : la fonction sera déployée mais le scan réel échouera." >&2
fi

echo "→ 4/6 Déploiement des fonctions sans secret GeniusPay"
for fonction in analyze-meal verifier-droit demarrer-essai; do
  npx --yes supabase@latest functions deploy "$fonction" \
    --remote="$REF" --use-api --yes
done

if [[ -n "${GENIUSPAY_API_KEY:-}" && -n "${GENIUSPAY_API_SECRET:-}" && -n "${GENIUSPAY_WEBHOOK_SECRET:-}" ]]; then
  echo "→ Déploiement des fonctions de paiement GeniusPay"
  code=$(curl -sS -o /tmp/nutrisnap-geniuspay.json -w '%{http_code}' \
    -X POST "$API/secrets" -H "$AUTH_HEADER" -H 'Content-Type: application/json' \
    -d "$(jq -n --arg k "$GENIUSPAY_API_KEY" --arg s "$GENIUSPAY_API_SECRET" --arg w "$GENIUSPAY_WEBHOOK_SECRET" --arg e "${GENIUSPAY_ENVIRONMENT:-sandbox}" \
      '[{name: "GENIUSPAY_API_KEY", value: $k}, {name: "GENIUSPAY_API_SECRET", value: $s}, {name: "GENIUSPAY_WEBHOOK_SECRET", value: $w}, {name: "GENIUSPAY_ENVIRONMENT", value: $e}]')")
  [[ "$code" == "200" || "$code" == "201" ]] || { cat /tmp/nutrisnap-geniuspay.json >&2; exit 1; }
  for fonction in creer-paiement verifier-paiement webhook-geniuspay; do
    npx --yes supabase@latest functions deploy "$fonction" \
      --remote="$REF" --use-api --yes
  done
else
  echo "  ⚠ Fonctions de paiement non déployées : ajoute des clés GeniusPay sandbox dans .env.local." >&2
fi

echo "→ 5/6 Authentification : Google + retour dans l'application"
if [[ -n "${GOOGLE_CLIENT_ID:-}" && -n "${GOOGLE_CLIENT_SECRET:-}" ]]; then
  corps=$(jq -n \
    --arg id "$GOOGLE_CLIENT_ID" \
    --arg secret "$GOOGLE_CLIENT_SECRET" \
    '{
      external_google_enabled: true,
      external_google_client_id: $id,
      external_google_secret: $secret,
      uri_allow_list: "com.nutrisnap.nutrisnap://login-callback",
      site_url: "com.nutrisnap.nutrisnap://login-callback"
    }')
  code=$(curl -sS -o /tmp/nutrisnap-auth.json -w '%{http_code}' \
    -X PATCH "$API/config/auth" \
    -H "$AUTH_HEADER" -H "Content-Type: application/json" \
    -d "$corps")
  if [[ "$code" != "200" ]]; then
    echo "✗ Configuration Google refusée (HTTP $code) :" >&2
    cat /tmp/nutrisnap-auth.json >&2
    exit 1
  fi
  echo "  ✓ Fournisseur Google activé, redirection autorisée"
else
  echo "  ⚠ GOOGLE_CLIENT_ID / GOOGLE_CLIENT_SECRET absents : Google reste désactivé." >&2
fi

echo "→ 6/6 Construction de l'APK réel"
if [[ -z "${SUPABASE_ANON_KEY:-}" ]]; then
  SUPABASE_ANON_KEY=$(curl -sS "$API/api-keys?reveal=true" -H "$AUTH_HEADER" \
    | jq -r '[.[] | select(.name == "anon" or .type == "publishable")][0].api_key // empty')
  if [[ -z "$SUPABASE_ANON_KEY" ]]; then
    echo "✗ Clé publique introuvable. Copie-la depuis Settings → API." >&2
    exit 1
  fi
  sed -i "s|^SUPABASE_ANON_KEY=.*|SUPABASE_ANON_KEY=$SUPABASE_ANON_KEY|" .env.local
fi

cd app
export PATH="/tmp/flutter/bin:$PATH"
build_options=(
  "--dart-define=APP_SUPABASE_URL=https://$REF.supabase.co"
  "--dart-define=APP_SUPABASE_ANON_KEY=$SUPABASE_ANON_KEY"
)
if [[ -n "${GOOGLE_CLIENT_ID:-}" && -n "${GOOGLE_CLIENT_SECRET:-}" ]]; then
  build_options+=("--dart-define=APP_GOOGLE_AUTH_ENABLED=true")
fi
flutter build apk --release "${build_options[@]}"

ADB="${ANDROID_HOME:-$HOME/android-sdk}/platform-tools/adb"
if [[ -x "$ADB" ]] && "$ADB" get-state >/dev/null 2>&1; then
  "$ADB" install -r build/app/outputs/flutter-apk/app-release.apk
  "$ADB" shell am force-stop com.nutrisnap.nutrisnap
  "$ADB" shell am start --user 0 -n com.nutrisnap.nutrisnap/.MainActivity
  echo "✓ APK réel installé et lancé (serveur https://$REF.supabase.co)."
else
  echo "✓ APK réel prêt : app/build/app/outputs/flutter-apk/app-release.apk"
  echo "  (téléphone non détecté, installation manuelle possible)"
fi
