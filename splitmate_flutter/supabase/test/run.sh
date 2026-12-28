#!/usr/bin/env bash
# Loads ../schema.sql into a throwaway local Postgres and runs rls_test.sql. Never touches a real
# Supabase project. Needs the Postgres server binaries; do not run as root.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
bin=${PG_BIN:-$(ls -d /usr/lib/postgresql/*/bin | sort -V | tail -1)}
dir=$(mktemp -d)
"$bin/initdb" -D "$dir/data" -A trust > "$dir/init.log"
"$bin/pg_ctl" -D "$dir/data" -o "-k $dir -c listen_addresses=" -l "$dir/pg.log" -w start > /dev/null
trap '"$bin/pg_ctl" -D "$dir/data" -m immediate stop > /dev/null; rm -rf "$dir"' EXIT
export PGOPTIONS='--client-min-messages=warning'
psql -h "$dir" -d postgres -q -v ON_ERROR_STOP=1 -f "$here/stubs.sql" -f "$here/../schema.sql" > /dev/null
psql -h "$dir" -d postgres -f "$here/rls_test.sql" > "$dir/out.log" 2>&1 || { grep -E 'FAIL|ERROR' "$dir/out.log"; exit 1; }
grep -vE '^\s*$|^-|allowed|denied|expect|^\(|push' "$dir/out.log"
