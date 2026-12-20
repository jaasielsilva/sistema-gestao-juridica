#!/usr/bin/env bash
# Massa ficticia no escritorio de demonstracao. Variaveis: DB_HOST, SQLCMDPASSWORD, QTD
set -euo pipefail
sql() { /opt/mssql-tools18/bin/sqlcmd -b -l 60 -S "$DB_HOST" -d appdb -U gjadmin "$@"; }

tenant="$(sql -h -1 -W -Q "SET NOCOUNT ON; SELECT id FROM dbo.tenant WHERE nome = N'Escritorio Demonstracao'" | tr -d '\r' | head -n1)"
[[ "$tenant" =~ ^[0-9]+$ ]] || { echo "Escritorio de demonstracao nao encontrado" >&2; exit 1; }

echo "* clientes (tenant $tenant)"; time sql -v tenant="$tenant" qtd="$QTD" -i /seed/carga_clientes.sql
echo "* processos";                 time sql -v tenant="$tenant" -i /seed/carga_processos.sql
sql -Q "SET NOCOUNT ON; SELECT (SELECT COUNT(*) FROM dbo.cliente WHERE tenant_id=$tenant) AS clientes, (SELECT COUNT(*) FROM dbo.processo WHERE tenant_id=$tenant) AS processos; EXEC sp_spaceused;"
