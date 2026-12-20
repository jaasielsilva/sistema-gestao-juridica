# Apaga TODO o ambiente de demonstracao (grupo de recursos inteiro, inclusive o banco). Irreversivel.
#   powershell -ExecutionPolicy Bypass -File infra\teardown.ps1
# O Budget e da assinatura e e mantido (nao gera custo). Registros DNS na Hostinger sao removidos a mao.
[CmdletBinding()]
param([string]$ResourceGroup = 'rg-gj-demo')
$ErrorActionPreference = 'Stop'

if ((az group exists -n $ResourceGroup) -ne 'true') { Write-Host "Grupo $ResourceGroup nao existe."; return }
az resource list -g $ResourceGroup --query "[].{nome:name,tipo:type}" -o table
$answer = Read-Host "Digite o nome do grupo ($ResourceGroup) para apagar tudo acima"
if ($answer -cne $ResourceGroup) { Write-Host 'Cancelado.'; return }
az group delete -n $ResourceGroup --yes
if ($LASTEXITCODE -ne 0) { throw 'Falha ao apagar o grupo.' }
Write-Host 'Ambiente apagado.'
