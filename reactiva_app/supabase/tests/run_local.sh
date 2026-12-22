#!/usr/bin/env bash
# Levanta un PostgreSQL temporal y ejecuta las pruebas. Requiere binarios de PostgreSQL.
set -euo pipefail
cd "$(dirname "$0")/.."
BIN=${PGBIN:-/usr/lib/postgresql/16/bin}
D=$(mktemp -d); chmod 755 "$D"; mkdir "$D/sql"; cp ./*.sql tests/*.sql "$D/sql/"; chmod -R a+rX "$D/sql"
RUN=""; if [ "$(id -u)" = 0 ]; then chown nobody "$D"; RUN="runuser -u nobody --"; fi
cd "$D"
$RUN "$BIN/initdb" -D "$D/data" -U postgres >/dev/null
$RUN "$BIN/pg_ctl" -D "$D/data" -o "-k $D -c listen_addresses=''" -l "$D/log" -w start >/dev/null
trap '$RUN "$BIN/pg_ctl" -D "$D/data" -m immediate stop >/dev/null' EXIT
for f in stub_supabase 01_schema 02_functions 03_security accounting_test; do
  psql -q -v ON_ERROR_STOP=1 -h "$D" -U postgres -d postgres -f "$D/sql/$f.sql"
done
echo "TODAS LAS PRUEBAS PASARON"
