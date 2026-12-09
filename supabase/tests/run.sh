#!/usr/bin/env bash
# Lance un PostgreSQL jetable, y applique toutes les migrations NutriSnap,
# puis exécute les tests SQL.
# Usage : supabase/tests/run.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PGBIN="$(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | tail -1 || true)"
if [ -z "$PGBIN" ]; then
  PGBIN="$(dirname "$(command -v pg_ctl)")"
fi

DATA="$(mktemp -d)"
PORT="${PGPORT_TEST:-55439}"
SOCK="/tmp/nutrisnap_pg"
mkdir -p "$SOCK"

cleanup() {
  "$PGBIN/pg_ctl" -D "$DATA" -m immediate stop >/dev/null 2>&1 || true
  rm -rf "$DATA" "$SOCK"
}
trap cleanup EXIT

"$PGBIN/initdb" -D "$DATA" -U postgres -A trust >/dev/null
"$PGBIN/pg_ctl" -D "$DATA" -o "-p $PORT -k $SOCK" -l "$DATA/pg.log" start >/dev/null
sleep 1

PSQL=(psql -h "$SOCK" -p "$PORT" -U postgres -q)
"${PSQL[@]}" -f "$ROOT/supabase/tests/stubs.sql"

for migration in "$ROOT"/supabase/migrations/*.sql; do
  echo "→ $(basename "$migration")"
  "${PSQL[@]}" -v ON_ERROR_STOP=1 -f "$migration"
done

if [ -f "$ROOT/supabase/seed.sql" ]; then
  echo "→ seed.sql"
  "${PSQL[@]}" -v ON_ERROR_STOP=1 -f "$ROOT/supabase/seed.sql"
fi

# Chaque fichier de test s'exécute dans sa propre transaction.
for test in "$ROOT"/supabase/tests/[0-9]*.sql; do
  echo "→ $(basename "$test")"
  "${PSQL[@]}" -1 -f "$test"
done
