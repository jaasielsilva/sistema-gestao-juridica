-- post/grants-azure.sql  (usado pelo apply.sh quando DB_AZURE=true; idempotente; NAO e registrado em schema_version)
-- Azure SQL Database: usuario CONTIDO no proprio banco (nao ha CREATE LOGIN a partir do banco da aplicacao).
-- Mesmas permissoes de grants.sql: MANTENHA OS DOIS ARQUIVOS EM SINCRONIA.

IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'$(APP_DB_USER)')
    CREATE USER [$(APP_DB_USER)] WITH PASSWORD = N'$(APP_DB_PASSWORD)';
ELSE
    ALTER USER [$(APP_DB_USER)] WITH PASSWORD = N'$(APP_DB_PASSWORD)';

ALTER ROLE db_datareader ADD MEMBER [$(APP_DB_USER)];
ALTER ROLE db_datawriter ADD MEMBER [$(APP_DB_USER)];

-- NEXT VALUE FOR needs UPDATE permission on the sequence; the datawriter role does not grant it.
GRANT UPDATE ON OBJECT::dbo.tenant_id_seq TO [$(APP_DB_USER)];

-- A aplicacao nao pode mexer no controle de scripts nem reescrever/apagar a auditoria.
DENY INSERT, UPDATE, DELETE ON OBJECT::dbo.schema_version TO [$(APP_DB_USER)];
DENY UPDATE, DELETE ON OBJECT::dbo.evento_auditoria TO [$(APP_DB_USER)];
