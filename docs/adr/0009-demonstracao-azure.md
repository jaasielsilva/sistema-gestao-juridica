# ADR 0009 — Ambiente de demonstração no Azure (somente ofertas gratuitas)

- **Status:** aceito (2026-12-20)

## Contexto
É preciso um ambiente recriável para demonstrar o fluxo do commit ao app no ar, sem custo e sem tocar na VPS.

## Decisão
- Região Central US (East US 2, a primeira escolha, recusou criar servidor SQL na assinatura gratuita); IaC em Bicep (`infra/`); um script (`infra/deploy.ps1`) usado localmente e pelo Azure DevOps.
- Azure SQL Database, oferta free serverless, com `freeLimitExhaustionBehavior = AutoPause`.
- Container Apps (frontend público, backend interno), escala a zero; backend até 3 réplicas.
- Azure Container Registry Standard (gratuito por 12 meses na conta gratuita), com identidade gerenciada para o pull.
- Segredos em secrets do Container Apps (sem Key Vault, para não gerar cobrança).
- Application Insights com teto diário de ingestão.
- Usuário `app_runtime` como usuário contido (`database/post/grants-azure.sql`), sem DDL.

## Consequências
- Primeiro acesso depois de ocioso é lento (containers e banco acordando).
- Jobs agendados do backend (limpeza das 03:30) não rodam com zero réplicas.
- Sem e-mail (cadastro desligado; usuários fictícios já verificados).
- O banco aceita conexões de serviços do Azure (sem VNet, para ficar no gratuito); a proteção é senha forte e TLS validado.
- `grants.sql` e `grants-azure.sql` precisam ser mantidos em sincronia.
- Depois do período gratuito (ACR: 12 meses; crédito: 30 dias) os limites mudam: rode o teardown quando não precisar mais.
