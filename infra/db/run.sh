#!/usr/bin/env bash
# Roda dentro do conteiner mssql-tools: aplica os scripts do projeto no Azure SQL e carrega os dados ficticios.
# Trabalha numa copia com fim de linha LF, para o checksum ser o mesmo no Windows e no Linux.
# Variaveis: DB_HOST, DB_NAME, DB_USER, DB_PASSWORD, APP_DB_USER, APP_DB_PASSWORD, DEMO_HASH
set -euo pipefail
: "${DEMO_HASH:?DEMO_HASH e obrigatorio}"

rm -rf /tmp/db && mkdir -p /tmp/db
cp -r /database /tmp/db/database
cp /infra-db/seed-demo.sql /tmp/db/seed-demo.sql
find /tmp/db -type f \( -name '*.sql' -o -name '*.sh' \) -exec sed -i 's/\r$//' {} +

DB_AZURE=true bash /tmp/db/database/apply.sh

echo "* dados ficticios de demonstracao"
sed "s|__DEMO_HASH__|$DEMO_HASH|g" /tmp/db/seed-demo.sql > /tmp/db/seed.sql
/opt/mssql-tools18/bin/sqlcmd -b -l 60 -S "$DB_HOST" -d "$DB_NAME" -U "$DB_USER" -P "$DB_PASSWORD" -i /tmp/db/seed.sql
