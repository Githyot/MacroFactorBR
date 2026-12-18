#!/usr/bin/env bash
# Aplica as migrations de supabase/migrations que ainda não rodaram no projeto, pela API de
# gerenciamento do Supabase (só precisa do token de acesso, não da senha do banco).
# Registra cada uma em supabase_migrations.schema_migrations, a mesma tabela da CLI.
# read_only: false é obrigatório: sem ele a API roda a consulta numa transação só de leitura.
# Uso: SUPABASE_ACCESS_TOKEN=... PROJECT_REF=... scripts/supabase-migrate.sh
set -euo pipefail

api="https://api.supabase.com/v1/projects/${PROJECT_REF}/database/query"

query() {
  local body out status
  body=$(jq -n --arg q "$1" '{query: $q, read_only: false}')
  out=$(mktemp)
  status=$(curl -sS -o "$out" -w '%{http_code}' -X POST "$api" \
    -H "Authorization: Bearer ${SUPABASE_ACCESS_TOKEN}" \
    -H 'Content-Type: application/json' \
    -d "$body")
  if [ "${status:0:1}" != "2" ]; then
    echo "::error::A API do Supabase respondeu $status: $(cat "$out")" >&2
    return 1
  fi
  cat "$out"
}

query "create schema if not exists supabase_migrations; create table if not exists supabase_migrations.schema_migrations (version text primary key, statements text[], name text)" >/dev/null

applied=$(query "select version from supabase_migrations.schema_migrations" | jq -r '.[].version')

for file in supabase/migrations/*.sql; do
  base=$(basename "$file" .sql)
  version=${base%%_*}
  name=${base#*_}
  if grep -qx "$version" <<<"$applied"; then
    echo "já aplicada: $base"
    continue
  fi
  echo "aplicando: $base"
  sql=$(cat "$file")
  # Migration e registro na mesma transação: se falhar, nada fica pela metade.
  query "begin;
${sql}
insert into supabase_migrations.schema_migrations (version, name) values ('${version}', '${name}');
commit;" >/dev/null
done
echo "banco em dia"
