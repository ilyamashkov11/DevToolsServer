Param(
    [Parameter(Mandatory = $true)]
    [string] $projectName
)

$baseProjectsPath = "C:\ppdo\projects"
$projectWorkDir = Join-Path $baseProjectsPath $projectName

if (-not (Test-Path $projectWorkDir)) {
    return @{
        Succeeded = $false
        Message = "Error in evaluating project working directory for project $projectName"
    }
}

$projectConfigJson = Get-Content -Path "$($projectWorkDir)\$($projectName).json" -Raw | ConvertFrom-Json

return @{
    Succeeded = $true
    Message = "Successful loaded project $projectName"
    OrgName = $projectConfigJson.OrgName
    ProjectAdded = $projectConfigJson.ProjectAdded
    SourceControlConfigured = $projectConfigJson.SourceControlConfigured
    AdoProject = $projectConfigJson.Project
    AzureSubscriptionId = $projectConfigJson.selectedSubscription
    AzureSubscriptionName = $projectConfigJson.selectedSubscriptionName
    ConnectedAkv = $projectConfigJson.AzureKeyVaultName
    TenantId = $projectConfigJson.TenantID
    ClientID = $projectConfigJson.ClientID
    ClientSecret = $projectConfigJson.ClientSecret
    ClientSecretNameInAkv = $projectConfigJson.ClientSecretAKVName
    SourcePowerPlatformEnvName = $projectConfigJson.CICDEnvironmentName
    SourcePowerPlatformEnvUrl = $projectConfigJson.CICDEnvironmentURL
    TargetPowerPlatformEnvName = $projectConfigJson.TargetPowerPlatformEnvName
    TargetPowerPlatformEnvUrl = $projectConfigJson.TargetPowerPlatformEnvUrl
    AdoEnvName = $projectConfigJson.CICDFriendlyName
    RepositoryName = $projectConfigJson.gitRepo
    RepositoryId = $projectConfigJson.RepositoryId
    AdoPipelineId = $projectConfigJson.CIPipeLineId
    AdoVarGroupId = $projectConfigJson.CICDVarGroupID
    OverrideSPCheck = $projectConfigJson.OverrideSPCheck
    DataverseSolutions = $projectConfigJson.DataverseSolutions
}


