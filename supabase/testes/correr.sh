#!/usr/bin/env bash
# Aplica todas as migrações numa base temporária e corre os testes de permissões.
# Precisa de um Postgres local; a ligação vem das variáveis PGHOST, PGPORT e PGUSER.
# NUNCA apontar para a base do Supabase.
set -euo pipefail
cd "$(dirname "$0")/.."
BD="trama_teste_$$"
createdb "$BD"
trap 'dropdb --if-exists "$BD"' EXIT
P=(psql -X -q -v ON_ERROR_STOP=1 -d "$BD")
"${P[@]}" -f testes/00_stubs.sql
for m in migrations/*.sql; do "${P[@]}" -f "$m"; done
"${P[@]}" -f testes/permissoes.sql
