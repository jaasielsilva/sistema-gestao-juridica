-- Dados FICTICIOS do ambiente de demonstracao. Nunca colocar dado real de cliente aqui.
-- Nao e um script de schema: nao entra em schema_version. So carrega se o escritorio de demonstracao nao existir.
-- __DEMO_HASH__ e substituido pelo hash BCrypt da senha de demonstracao (infra/db/run.sh).
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF EXISTS (SELECT 1 FROM dbo.tenant WHERE nome = N'Escritorio Demonstracao')
BEGIN
    UPDATE dbo.usuario SET senha_hash = '__DEMO_HASH__' WHERE email LIKE '%@demo.example';
    PRINT 'Demonstracao ja carregada (senha atualizada).';
    RETURN;
END

BEGIN TRANSACTION;

DECLARE @t BIGINT = NEXT VALUE FOR dbo.tenant_id_seq;
INSERT INTO dbo.tenant (id, nome) VALUES (@t, N'Escritorio Demonstracao');

INSERT INTO dbo.usuario (nome, email, senha_hash, papel, ativo, tenant_id, email_verificado) VALUES
 (N'Administrador Demo', N'admin@demo.example', '__DEMO_HASH__', 'ADMIN', 1, @t, 1),
 (N'Advogada Demo', N'advogada@demo.example', '__DEMO_HASH__', 'USER', 1, @t, 1);
DECLARE @admin BIGINT = (SELECT id FROM dbo.usuario WHERE email = N'admin@demo.example');
DECLARE @adv BIGINT = (SELECT id FROM dbo.usuario WHERE email = N'advogada@demo.example');

INSERT INTO dbo.cliente (tenant_id, tipo, nome, documento, email, cidade, uf, observacoes) VALUES
 (@t, 'PF', N'Marina Exemplo da Silva', '99900000188', N'marina@cliente.example', N'São Paulo', 'SP', N'Cliente fictício'),
 (@t, 'PF', N'Carlos Modelo Pereira', '99900000269', N'carlos@cliente.example', N'Campinas', 'SP', N'Cliente fictício'),
 (@t, 'PF', N'Beatriz Amostra Souza', '99900000340', N'beatriz@cliente.example', N'Santos', 'SP', N'Cliente fictício'),
 (@t, 'PF', N'João Teste Oliveira', '99900000420', N'joao@cliente.example', N'Curitiba', 'PR', N'Cliente fictício'),
 (@t, 'PF', N'Luana Fictícia Rocha', '99900000501', N'luana@cliente.example', N'Recife', 'PE', N'Cliente fictício'),
 (@t, 'PF', N'Rafael Ensaio Lima', '99900000692', N'rafael@cliente.example', N'Niterói', 'RJ', N'Cliente fictício'),
 (@t, 'PJ', N'Padaria Imaginária Ltda', '99999991000125', N'contato@padaria.example', N'São Paulo', 'SP', N'Empresa fictícia'),
 (@t, 'PJ', N'Transportes Hipotéticos S.A.', '99999992000170', N'juridico@transportes.example', N'Belo Horizonte', 'MG', N'Empresa fictícia');

INSERT INTO dbo.processo (tenant_id, cliente_id, numero, tipo, area_juridica, tribunal, comarca, vara, advogado_nome,
                          advogado_oab, situacao, etapa, etapa_atualizada_em)
SELECT @t, c.id, v.numero, v.tipo, v.area, N'TJSP', N'São Paulo', v.vara, N'Advogada Demo', 'OAB/SP 000000',
       v.situacao, v.etapa, DATEADD(DAY, -v.dias, SYSUTCDATETIME())
FROM (VALUES
 ('99900000188', '10000015120268260100', 'CIVIL', N'Responsabilidade civil', N'1ª Vara Cível', 'EM_ANDAMENTO', 'ELABORACAO_PECA', 1),
 ('99900000269', '10000023620268260100', 'TRABALHISTA', N'Rescisão contratual', N'2ª Vara do Trabalho', 'URGENTE', 'ANALISE', 5),
 ('99900000340', '10000032120268260100', 'FAMILIA', N'Guarda', N'1ª Vara de Família', 'EM_ANDAMENTO', 'AGUARDANDO_DECISAO', 12),
 ('99900000420', '10000040620268260100', 'BANCARIO', N'Revisional de contrato', N'3ª Vara Cível', 'PENDENTE', 'CONTATO', 2),
 ('99900000501', '10000058820268260100', 'CIVIL', N'Consumidor', N'Juizado Especial Cível', 'EM_ANDAMENTO', 'PROTOCOLADO', 6),
 ('99900000692', '10000067320268260100', 'CRIMINAL', N'Defesa', N'1ª Vara Criminal', 'SUSPENSO', 'RECURSO', 20),
 ('99999991000125', '10000075820268260100', 'EMPRESARIAL', N'Contratos', N'2ª Vara Empresarial', 'EM_ANDAMENTO', 'CUMPRIMENTO', 3),
 ('99999992000170', '10000084320268260100', 'ADMINISTRATIVO', N'Licitação', N'1ª Vara da Fazenda', 'ENCERRADO', 'CONCLUSAO', 30),
 ('99999992000170', '10000092820268260100', 'TRABALHISTA', N'Horas extras', N'5ª Vara do Trabalho', 'URGENTE', 'ELABORACAO_PECA', 9),
 ('99900000188', '10000101320268260100', 'CIVIL', N'Cobrança', N'4ª Vara Cível', 'EM_ANDAMENTO', 'ANALISE', 0)
) AS v (documento, numero, tipo, area, vara, situacao, etapa, dias)
JOIN dbo.cliente c ON c.tenant_id = @t AND c.documento = v.documento;

-- Prazos relativos a hoje: a demonstracao sempre tem vencido, vencendo hoje e proximos.
INSERT INTO dbo.prazo (tenant_id, processo_id, tipo, data_vencimento, status, responsavel_id)
SELECT @t, p.id, v.tipo, DATEADD(DAY, v.dias, CAST(SYSUTCDATETIME() AS DATE)), 'ABERTO', @adv
FROM (VALUES
 ('10000015120268260100', 'CONTESTACAO', 0),
 ('10000023620268260100', 'REPLICA', -2),
 ('10000032120268260100', 'ALEGACOES_FINAIS', 4),
 ('10000058820268260100', 'MANIFESTACAO_DESPACHO', 7),
 ('10000075820268260100', 'APRESENTACAO_CALCULOS', 15),
 ('10000092820268260100', 'RECURSO_ORDINARIO', 1)
) AS v (numero, tipo, dias)
JOIN dbo.processo p ON p.tenant_id = @t AND p.numero = v.numero;

UPDATE p SET proximo_prazo = x.venc
FROM dbo.processo p
JOIN (SELECT processo_id, MIN(data_vencimento) AS venc FROM dbo.prazo WHERE tenant_id = @t GROUP BY processo_id) x
  ON x.processo_id = p.id
WHERE p.tenant_id = @t;

INSERT INTO dbo.tarefa (tenant_id, titulo, status, prioridade, prazo, responsavel_id, criado_por_id, ordem) VALUES
 (@t, N'Revisar minuta de contestação', 'A_FAZER', 'URGENTE', CAST(SYSUTCDATETIME() AS DATE), @adv, @admin, 0),
 (@t, N'Reunir documentos do cliente', 'A_FAZER', 'MEDIA', NULL, @adv, @admin, 1),
 (@t, N'Calcular verbas rescisórias', 'EM_ANDAMENTO', 'ALTA', NULL, @adv, @admin, 0),
 (@t, N'Aguardar laudo pericial', 'AGUARDANDO', 'BAIXA', NULL, @adv, @admin, 0),
 (@t, N'Protocolar petição inicial', 'CONCLUIDA', 'MEDIA', NULL, @adv, @admin, 0);

COMMIT TRANSACTION;
PRINT 'Demonstracao carregada.';
