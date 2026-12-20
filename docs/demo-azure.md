# Demonstração no Azure — operação e roteiro

Ambiente separado da VPS (ADR 0009). Somente dados fictícios.

## Comandos
```powershell
az login
powershell -ExecutionPolicy Bypass -File infra\deploy.ps1                                        # cria/atualiza tudo
powershell -ExecutionPolicy Bypass -File infra\deploy.ps1 -CustomDomain demo.erpcorporativo.cloud
powershell -ExecutionPolicy Bypass -File infra\load.ps1 -Quantidade 250000                       # massa fictícia
powershell -ExecutionPolicy Bypass -File infra\teardown.ps1                                      # apaga tudo
```
Usuários: `admin@demo.example` e `advogada@demo.example`. Senha:
```powershell
az containerapp secret show -g rg-gj-demo -n gj-backend --secret-name demo-password --query value -o tsv
```

## Azure DevOps (uma vez)
1. Em `dev.azure.com`, crie a organização e um projeto privado.
2. *Project settings → Service connections → Azure Resource Manager*, "App registration (automatic)" com
   *Workload identity federation*, escopo no grupo `rg-gj-demo`, nome `azure-demo`.
3. *Organization settings → Agent pools → Default → New agent*: instale o agente Windows no seu PC.
4. *Pipelines → New → GitHub* (autorize o repositório) → *Existing YAML* → `azure-pipelines.yml`, branch `demo`.

Se o grupo for apagado pelo teardown, recrie o ambiente localmente e refaça a service connection (o papel dela é no grupo).

## Roteiro (cerca de 10 minutos)
1. **Antes:** abra a aplicação 3 minutos antes para aquecer (containers e banco acordam); deixe o PC com Docker e o agente ligados.
2. **Arquitetura:** mostre `infra/main.bicep` e, no portal, o grupo `rg-gj-demo`.
3. **Commit:** faça uma mudança visível e `git push origin demo`.
4. **Pipeline:** testes → what-if → imagens → scripts SQL → deploy → smoke test, com login OIDC (sem senha guardada).
5. **App:** login, painel, clientes e processos (busca e paginação com massa grande), prazos, radar e tarefas.
6. **Segurança:** MFA na tela Segurança; auditoria; isolamento entre escritórios (testes de integração);
   API sem acesso externo; usuário do banco sem DDL.
7. **Escala:** mostre as réplicas subindo no portal durante o k6 (`tests/load/load.js`) e o Application Insights.
8. **Custo:** Budget no Cost Management e banco com pausa automática.

Apresente só números medidos neste ambiente (registre em `docs/testes-de-carga/`). Os da VPS (§10.3 do
`ESTADO-ATUAL.md`) são de outra infraestrutura.
