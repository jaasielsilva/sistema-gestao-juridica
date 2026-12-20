# Cria ou atualiza o ambiente de demonstracao no Azure (ADR 0009). Recriavel com um comando:
#   powershell -ExecutionPolicy Bypass -File infra\deploy.ps1
# Requer: az login, Docker em execucao. Somente ofertas gratuitas.
# Nenhum segredo fica no repositorio: sao gerados na primeira execucao e guardados nos secrets do Container App.
[CmdletBinding()]
param(
    [string]$ResourceGroup = 'rg-gj-demo',
    [string]$Location = 'centralus',
    [string]$CustomDomain = '',
    [switch]$SkipRoleAssignment,   # usado pelo pipeline
    [switch]$WhatIfOnly
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$repo = Split-Path -Parent $PSScriptRoot

function Invoke-Native {
    param([scriptblock]$Command)
    & $Command
    if ($LASTEXITCODE -ne 0) { throw "Comando falhou (codigo $LASTEXITCODE): $Command" }
}

function New-Secret {
    param([int]$Bytes = 32)
    $b = New-Object byte[] $Bytes
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $rng.GetBytes($b)
    [Convert]::ToBase64String($b)
}

# Letras, numeros e os simbolos aceitos pelo apply.sh; sempre com as 4 classes.
function New-Password { 'Aa1_' + ((New-Secret 24) -replace '[^A-Za-z0-9]', '') }

function Get-AppSecret {
    param([string]$Name)
    $exists = az containerapp list -g $ResourceGroup --query "[?name=='gj-backend'].name" -o tsv
    if (-not $exists) { return $null }
    $value = az containerapp secret show -g $ResourceGroup -n gj-backend --secret-name $Name --query value -o tsv
    if ($LASTEXITCODE -ne 0) { throw "Nao foi possivel ler o secret $Name. Abortando para nao trocar as chaves." }
    $value
}

function Publish-Template {
    param([hashtable]$Values, [string]$Mode = 'create')
    $params = @{}
    foreach ($k in $Values.Keys) { $params[$k] = @{ value = $Values[$k] } }
    $file = Join-Path ([IO.Path]::GetTempPath()) ("gj-params-" + [guid]::NewGuid() + ".json")
    try {
        @{ '$schema' = 'https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#'
           contentVersion = '1.0.0.0'; parameters = $params } | ConvertTo-Json -Depth 5 | Set-Content -Path $file -Encoding ascii
        if ($Mode -eq 'what-if') {
            Invoke-Native { az deployment group what-if -g $ResourceGroup -f "$repo\infra\main.bicep" -p "@$file" }
        } else {
            $out = az deployment group create -g $ResourceGroup -n gj-demo -f "$repo\infra\main.bicep" -p "@$file" --query properties.outputs -o json
            if ($LASTEXITCODE -ne 0) { throw 'Deployment do Bicep falhou.' }
            ($out -join "`n") | ConvertFrom-Json
        }
    } finally {
        Remove-Item $file -Force -ErrorAction SilentlyContinue   # o arquivo contem segredos
    }
}

Invoke-Native { az account show -o none }
Invoke-Native { az extension add -n containerapp --upgrade --only-show-errors }
if (-not $WhatIfOnly) { Invoke-Native { docker info --format '{{.ServerVersion}}' } }

if ((az group exists -n $ResourceGroup) -ne 'true') {
    Invoke-Native { az group create -n $ResourceGroup -l $Location --tags ambiente=demonstracao -o none }
}

$tag = (git -C $repo rev-parse --short=12 HEAD)
# Com mudancas locais, a tag precisa ser nova para o Container Apps criar outra revisao.
if (git -C $repo status --porcelain) { $tag = "$tag-$(Get-Date -Format yyyyMMddHHmmss)" }
$sqlAdminPassword = New-Password   # trocada a cada execucao: so e usada aqui, para aplicar os scripts

$base = @{
    deployApps = $false; assignRoles = (-not $SkipRoleAssignment.IsPresent)
    sqlAdminPassword = $sqlAdminPassword; imageTag = $tag; customDomain = $CustomDomain
}

if ($WhatIfOnly) { Publish-Template -Values $base -Mode 'what-if'; return }

# Segredos da aplicacao: reaproveita os que ja existem (trocar a chave do MFA invalidaria os MFAs).
$appDbPassword = Get-AppSecret 'db-password';   if (-not $appDbPassword) { $appDbPassword = New-Password }
$jwtSecret     = Get-AppSecret 'jwt-secret';    if (-not $jwtSecret)     { $jwtSecret = New-Secret 48 }
$mfaKey        = Get-AppSecret 'mfa-key';       if (-not $mfaKey)        { $mfaKey = New-Secret 32 }
$escavadorKey  = Get-AppSecret 'escavador-key'; if (-not $escavadorKey)  { $escavadorKey = New-Secret 32 }
$demoPassword  = Get-AppSecret 'demo-password'; if (-not $demoPassword)  { $demoPassword = New-Password }

Write-Host '== 1/5 Infraestrutura base'
$o = Publish-Template -Values $base

Write-Host '== 2/5 Imagens'
Invoke-Native { az acr login -n $o.acrName.value }
$server = $o.acrServer.value
foreach ($app in 'backend', 'frontend') {
    Invoke-Native { docker build -t "local/gj-$app" "$repo\$app" }
    Invoke-Native { docker build -f "$repo\infra\docker\$app.Dockerfile" --build-arg "BASE=local/gj-$app" -t "$server/${app}:$tag" "$repo\infra\docker" }
    Invoke-Native { docker push "$server/${app}:$tag" }
}

Write-Host '== 3/5 Scripts SQL e dados ficticios'
$sqlServer = $o.sqlServerName.value
$myIp = (Invoke-RestMethod -Uri 'https://api.ipify.org').Trim()
Invoke-Native { az sql server firewall-rule create -g $ResourceGroup -s $sqlServer -n deploy-temp --start-ip-address $myIp --end-ip-address $myIp -o none }
try {
    # Hash BCrypt da senha de demonstracao (htpasswd do Apache; o Spring aceita o prefixo $2y$).
    $env:DEMO_PASSWORD = $demoPassword
    $hashLine = docker run --rm -e DEMO_PASSWORD httpd:2.4-alpine sh -c 'htpasswd -nbBC 10 demo $DEMO_PASSWORD'
    if ($LASTEXITCODE -ne 0) { throw 'Falha ao gerar o hash da senha de demonstracao.' }
    $env:DEMO_HASH = ($hashLine | Select-Object -First 1).Substring(5).Trim()
    $env:DB_HOST = $o.sqlFqdn.value; $env:DB_NAME = 'appdb'; $env:DB_USER = 'gjadmin'
    $env:DB_PASSWORD = $sqlAdminPassword; $env:APP_DB_USER = 'app_runtime'; $env:APP_DB_PASSWORD = $appDbPassword
    Invoke-Native {
        docker run --rm -e DB_HOST -e DB_NAME -e DB_USER -e DB_PASSWORD -e APP_DB_USER -e APP_DB_PASSWORD -e DEMO_HASH `
            -v "$repo\database:/database:ro" -v "$repo\infra\db:/infra-db:ro" `
            --entrypoint bash mcr.microsoft.com/mssql/server:2022-latest /infra-db/run.sh
    }
} finally {
    Remove-Item Env:DB_PASSWORD, Env:APP_DB_PASSWORD, Env:DEMO_HASH, Env:DEMO_PASSWORD -ErrorAction SilentlyContinue
    az sql server firewall-rule delete -g $ResourceGroup -s $sqlServer -n deploy-temp -o none
}

Write-Host '== 4/5 Aplicacao'
$full = $base.Clone()
$full.deployApps = $true
$full.appDbPassword = $appDbPassword; $full.jwtSecret = $jwtSecret; $full.mfaKey = $mfaKey
$full.escavadorKey = $escavadorKey; $full.demoPassword = $demoPassword
$o = Publish-Template -Values $full
# A senha do banco pode ter mudado sem gerar revisao nova: reinicia para o backend ler os secrets atuais.
$revision = az containerapp show -g $ResourceGroup -n gj-backend --query properties.latestRevisionName -o tsv
Invoke-Native { az containerapp revision restart -g $ResourceGroup -n gj-backend --revision $revision -o none }

if ($CustomDomain) {
    # O Bicep reescreve o ingress; religa o dominio a cada deploy (o certificado gerenciado e gratuito).
    Invoke-Native { az containerapp hostname add -g $ResourceGroup -n gj-frontend --hostname $CustomDomain -o none }
    Invoke-Native { az containerapp hostname bind -g $ResourceGroup -n gj-frontend --hostname $CustomDomain --environment cae-gj-demo --validation-method CNAME -o none }
}

Write-Host '== 5/5 Smoke test'
$url = "https://$($o.frontendHost.value)"
$ok = $false
for ($i = 1; $i -le 30 -and -not $ok; $i++) {
    try {
        $login = Invoke-RestMethod -Method Post -Uri "$url/api/v1/auth/login" -ContentType 'application/json' -TimeoutSec 90 `
            -Body (@{ email = 'admin@demo.example'; senha = $demoPassword } | ConvertTo-Json)
        $ok = $true
    } catch {
        Write-Host "  aguardando a aplicacao acordar ($i/30): $($_.Exception.Message)"
        Start-Sleep -Seconds 10
    }
}
if (-not $ok) { throw 'Smoke test falhou: o login nao respondeu.' }
$auth = @{ Authorization = "Bearer $($login.accessToken)" }
$clientes = Invoke-RestMethod -Uri "$url/api/v1/clientes" -Headers $auth -TimeoutSec 90
$page = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 90
if ($page.StatusCode -ne 200 -or -not $clientes) { throw 'Smoke test falhou.' }
Write-Host 'Smoke test OK: pagina inicial, login e listagem de clientes.'

Write-Host ""
Write-Host "Aplicacao: $($o.publicUrl.value)"
Write-Host "Endereco do Azure: $url"
Write-Host "Usuario: admin@demo.example"
Write-Host "Senha:   az containerapp secret show -g $ResourceGroup -n gj-backend --secret-name demo-password --query value -o tsv"
Write-Host "DNS (se usar dominio proprio): CNAME -> $($o.frontendHost.value) ; TXT asuid -> $($o.domainVerificationId.value)"
