#!/usr/bin/env bash
# Migration'ları ve SQL yetki testlerini geçici bir PostgreSQL'de çalıştırır.
set -euo pipefail
DIR="$(cd "$(dirname "$0")/.." && pwd)"
PGBIN=${PGBIN:-/usr/lib/postgresql/16/bin}
TMP=$(mktemp -d)
trap '"$PGBIN/pg_ctl" -D "$TMP/data" stop -m fast >/dev/null 2>&1 || true; rm -rf "$TMP"' EXIT
RUNAS=""
if [ "$(id -u)" = "0" ]; then chown -R postgres "$TMP"; RUNAS="sudo -u postgres"; fi
$RUNAS "$PGBIN/initdb" -D "$TMP/data" -U postgres >/dev/null
$RUNAS "$PGBIN/pg_ctl" -D "$TMP/data" -o "-k $TMP -p 54329 -c listen_addresses=''" -l "$TMP/log" start >/dev/null
export PGHOST=$TMP PGPORT=54329 PGUSER=postgres
psql -q -v ON_ERROR_STOP=1 -f "$DIR/tests/supabase_shim.sql" postgres
for f in "$DIR"/migrations/*.sql; do psql -q -v ON_ERROR_STOP=1 -f "$f" postgres; done
psql -q -v ON_ERROR_STOP=1 -c "grant select, insert, update, delete on all tables in schema public to authenticated; grant usage on all sequences in schema public to authenticated; grant select,insert,update,delete on storage.objects to authenticated;" postgres
psql -v ON_ERROR_STOP=1 -f "$DIR/tests/authz_test.sql" postgres
