// Ambiente de demonstracao no Azure (ADR 0009). Somente ofertas gratuitas.
// Executado por infra/deploy.ps1 em duas fases: deployApps=false (base) e deployApps=true (aplicacao).
// Segredos chegam como parametros @secure(); nenhum valor fica no repositorio.
targetScope = 'resourceGroup'

param location string = resourceGroup().location
param deployApps bool = false
@description('false no pipeline: a identidade dele nao precisa poder conceder papeis.')
param assignRoles bool = true
param dbName string = 'appdb'
param sqlAdminLogin string = 'gjadmin'
@secure()
param sqlAdminPassword string
param appDbUser string = 'app_runtime'
param imageTag string = 'latest'
@description('Dominio proprio opcional, ex.: demo.erpcorporativo.cloud')
param customDomain string = ''
@secure()
param appDbPassword string = ''
@secure()
param jwtSecret string = ''
@secure()
param mfaKey string = ''
@secure()
param escavadorKey string = ''
@secure()
param demoPassword string = ''

var suffix = uniqueString(resourceGroup().id)
var acrName = 'acrgj${suffix}'
var backendName = 'gj-backend'
var frontendName = 'gj-frontend'
var acrPullRole = subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '7f951dda-4ed3-4680-a7ca-43fe172d538d')

resource logs 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: 'log-gj-demo'
  location: location
  properties: {
    sku: { name: 'PerGB2018' }
    retentionInDays: 30
    // Teto diario para ficar dentro da franquia gratuita de ingestao.
    workspaceCapping: { dailyQuotaGb: json('0.15') }
  }
}

resource insights 'Microsoft.Insights/components@2020-02-02' = {
  name: 'appi-gj-demo'
  location: location
  kind: 'web'
  properties: {
    Application_Type: 'web'
    WorkspaceResourceId: logs.id
  }
}

// ACR Standard: gratuito nos 12 primeiros meses da conta gratuita. Depois disso passa a ser cobrado.
resource acr 'Microsoft.ContainerRegistry/registries@2023-07-01' = {
  name: acrName
  location: location
  sku: { name: 'Standard' }
  properties: { adminUserEnabled: false }
}

resource identity 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' = {
  name: 'id-gj-apps'
  location: location
}

resource acrPull 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (assignRoles) {
  name: guid(acr.id, identity.id, 'AcrPull')
  scope: acr
  properties: {
    principalId: identity.properties.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: acrPullRole
  }
}

resource sqlServer 'Microsoft.Sql/servers@2023-08-01-preview' = {
  name: 'sql-gj-${suffix}'
  location: location
  properties: {
    administratorLogin: sqlAdminLogin
    administratorLoginPassword: sqlAdminPassword
    minimalTlsVersion: '1.2'
    publicNetworkAccess: 'Enabled'
  }
}

// 0.0.0.0 = "permitir servicos do Azure" (Container Apps sem VNet). O IP de quem faz o deploy entra temporariamente.
resource sqlAllowAzure 'Microsoft.Sql/servers/firewallRules@2023-08-01-preview' = {
  parent: sqlServer
  name: 'AllowAzureServices'
  properties: { startIpAddress: '0.0.0.0', endIpAddress: '0.0.0.0' }
}

resource database 'Microsoft.Sql/servers/databases@2023-08-01-preview' = {
  parent: sqlServer
  name: dbName
  location: location
  sku: { name: 'GP_S_Gen5', tier: 'GeneralPurpose', family: 'Gen5', capacity: 2 }
  properties: {
    useFreeLimit: true
    // Nunca cobrar: ao esgotar a cota do mes, o banco pausa ate o mes seguinte.
    freeLimitExhaustionBehavior: 'AutoPause'
    autoPauseDelay: 60
    minCapacity: json('0.5')
    maxSizeBytes: 34359738368
    requestedBackupStorageRedundancy: 'Local'
  }
}

resource environment 'Microsoft.App/managedEnvironments@2024-03-01' = {
  name: 'cae-gj-demo'
  location: location
  properties: {
    appLogsConfiguration: {
      destination: 'log-analytics'
      logAnalyticsConfiguration: {
        customerId: logs.properties.customerId
        sharedKey: logs.listKeys().primarySharedKey
      }
    }
  }
}

var frontendHost = '${frontendName}.${environment.properties.defaultDomain}'
var publicUrl = empty(customDomain) ? 'https://${frontendHost}' : 'https://${customDomain}'
var allowedOrigins = empty(customDomain) ? 'https://${frontendHost}' : 'https://${customDomain},https://${frontendHost}'
var jdbcUrl = 'jdbc:sqlserver://${sqlServer.properties.fullyQualifiedDomainName}:1433;databaseName=${dbName};encrypt=true;trustServerCertificate=false;hostNameInCertificate=*.database.windows.net;loginTimeout=60'

resource backend 'Microsoft.App/containerApps@2024-03-01' = if (deployApps) {
  name: backendName
  location: location
  identity: { type: 'UserAssigned', userAssignedIdentities: { '${identity.id}': {} } }
  dependsOn: [acrPull, database]
  properties: {
    managedEnvironmentId: environment.id
    configuration: {
      // Interno: so o nginx do frontend alcanca a API.
      ingress: { external: false, targetPort: 8080, allowInsecure: true, transport: 'http' }
      registries: [{ server: acr.properties.loginServer, identity: identity.id }]
      secrets: [
        { name: 'db-password', value: appDbPassword }
        { name: 'jwt-secret', value: jwtSecret }
        { name: 'mfa-key', value: mfaKey }
        { name: 'escavador-key', value: escavadorKey }
        { name: 'demo-password', value: demoPassword }
        { name: 'appinsights', value: insights.properties.ConnectionString }
      ]
    }
    template: {
      containers: [
        {
          name: 'backend'
          image: '${acr.properties.loginServer}/backend:${imageTag}'
          resources: { cpu: json('0.5'), memory: '1Gi' }
          env: [
            { name: 'DB_URL', value: jdbcUrl }
            { name: 'DB_USER', value: appDbUser }
            { name: 'DB_PASSWORD', secretRef: 'db-password' }
            { name: 'JWT_SECRET', secretRef: 'jwt-secret' }
            { name: 'MFA_ENCRYPTION_KEY', secretRef: 'mfa-key' }
            { name: 'ESCAVADOR_ENCRYPTION_KEY', secretRef: 'escavador-key' }
            { name: 'APPLICATIONINSIGHTS_CONNECTION_STRING', secretRef: 'appinsights' }
            { name: 'APP_BASE_URL', value: publicUrl }
            { name: 'CORS_ALLOWED_ORIGINS', value: allowedOrigins }
            { name: 'REGISTRATION_ENABLED', value: 'false' }
            { name: 'COOKIE_SECURE', value: 'true' }
            { name: 'SWAGGER_ENABLED', value: 'false' }
            { name: 'FORWARD_HEADERS_STRATEGY', value: 'native' }
            // Redes internas do Container Apps (10/8 e 100.64/10) sao proxies confiaveis para o IP real.
            { name: 'TOMCAT_INTERNAL_PROXIES', value: '10\\.\\d+\\.\\d+\\.\\d+|100\\.\\d+\\.\\d+\\.\\d+|127\\.\\d+\\.\\d+\\.\\d+' }
            // Cota gratuita do banco: sem conexoes ociosas e sem health check no banco, para ele poder pausar.
            { name: 'SPRING_DATASOURCE_HIKARI_MINIMUM_IDLE', value: '0' }
            { name: 'SPRING_DATASOURCE_HIKARI_MAXIMUM_POOL_SIZE', value: '5' }
            { name: 'SPRING_DATASOURCE_HIKARI_IDLE_TIMEOUT', value: '60000' }
            { name: 'SPRING_DATASOURCE_HIKARI_CONNECTION_TIMEOUT', value: '60000' }
            { name: 'MANAGEMENT_HEALTH_DB_ENABLED', value: 'false' }
          ]
          probes: [
            // Folga para a JVM subir e o banco pausado acordar.
            { type: 'Startup', httpGet: { path: '/actuator/health/liveness', port: 8080 }, periodSeconds: 10, failureThreshold: 30 }
            { type: 'Liveness', httpGet: { path: '/actuator/health/liveness', port: 8080 }, periodSeconds: 30 }
          ]
        }
      ]
      // Escala horizontal por requisicoes simultaneas; a zero quando ocioso (cota gratuita).
      scale: {
        minReplicas: 0
        maxReplicas: 3
        rules: [{ name: 'http', http: { metadata: { concurrentRequests: '20' } } }]
      }
    }
  }
}

resource frontend 'Microsoft.App/containerApps@2024-03-01' = if (deployApps) {
  name: frontendName
  location: location
  identity: { type: 'UserAssigned', userAssignedIdentities: { '${identity.id}': {} } }
  dependsOn: [acrPull, backend]
  properties: {
    managedEnvironmentId: environment.id
    configuration: {
      ingress: { external: true, targetPort: 80, allowInsecure: false, transport: 'http' }
      registries: [{ server: acr.properties.loginServer, identity: identity.id }]
    }
    template: {
      containers: [
        {
          name: 'frontend'
          image: '${acr.properties.loginServer}/frontend:${imageTag}'
          resources: { cpu: json('0.25'), memory: '0.5Gi' }
        }
      ]
      scale: { minReplicas: 0, maxReplicas: 1 }
    }
  }
}

output acrName string = acr.name
output acrServer string = acr.properties.loginServer
output sqlServerName string = sqlServer.name
output sqlFqdn string = sqlServer.properties.fullyQualifiedDomainName
output frontendHost string = frontendHost
output publicUrl string = publicUrl
output domainVerificationId string = environment.properties.customDomainConfiguration.customDomainVerificationId
