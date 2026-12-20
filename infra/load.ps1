# Carrega massa FICTICIA no escritorio de demonstracao: N clientes e um processo por cliente.
# Usa os scripts de database/seed. Pode ser repetido (nao duplica).
#   powershell -ExecutionPolicy Bypass -File infra\load.ps1 -Quantidade 250000
[CmdletBinding()]
param([string]$ResourceGroup = 'rg-gj-demo', [int]$Quantidade = 250000)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$repo = Split-Path -Parent $PSScriptRoot

$sqlServer = az sql server list -g $ResourceGroup --query "[0].name" -o tsv
if (-not $sqlServer) { throw "Servidor SQL nao encontrado em $ResourceGroup. Rode infra\deploy.ps1 antes." }

$bytes = New-Object byte[] 24
[System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
$adminPassword = 'Aa1_' + ([Convert]::ToBase64String($bytes) -replace '[^A-Za-z0-9]', '')
az sql server update -g $ResourceGroup -n $sqlServer --admin-password $adminPassword -o none
if ($LASTEXITCODE -ne 0) { throw 'Nao foi possivel definir a senha administrativa temporaria.' }

$myIp = (Invoke-RestMethod -Uri 'https://api.ipify.org').Trim()
az sql server firewall-rule create -g $ResourceGroup -s $sqlServer -n load-temp --start-ip-address $myIp --end-ip-address $myIp -o none
if ($LASTEXITCODE -ne 0) { throw 'Nao foi possivel liberar o IP no firewall.' }
try {
    $env:SQLCMDPASSWORD = $adminPassword
    $env:DB_HOST = "$sqlServer.database.windows.net"
    $env:QTD = "$Quantidade"
    docker run --rm -e SQLCMDPASSWORD -e DB_HOST -e QTD -v "$repo\database\seed:/seed:ro" -v "$repo\infra\db:/infra-db:ro" `
        --entrypoint bash mcr.microsoft.com/mssql/server:2022-latest /infra-db/load.sh
    if ($LASTEXITCODE -ne 0) { throw 'Falha na carga.' }
} finally {
    Remove-Item Env:SQLCMDPASSWORD -ErrorAction SilentlyContinue
    az sql server firewall-rule delete -g $ResourceGroup -s $sqlServer -n load-temp -o none
}
