Param(
    [Parameter(Mandatory = $true)]
    [string] $projectName,

    [Parameter(Mandatory = $true)]
    [string] $PAT
)

function New-OutputObj {
    Param (
        [Parameter(Mandatory = $true)]
        [bool] $successStatus,

        [Parameter(Mandatory = $true)]
        [string] $projName,

        [Parameter(Mandatory = $true)]
        [string] $message
    )

    return @{
        Succeeded = $successStatus
        Name = $projName
        Message = $message
    }
}

$projectsFolderPath = "C:\ppdo\projects"
$projectPath = Join-Path $projectsFolderPath $projectName
$configPath = Join-Path $projectPath "$projectName.json"

# Read the project config to get ADO resource IDs and credentials
$projectConfig = $null
$repoId = $null
$pipelineId = $null
$varGroupId = $null
$adoProject = $null
$adoOrg = $null

if (Test-Path $configPath) {
    try {
        $projectConfig = Get-Content -Path $configPath -Raw | ConvertFrom-Json
        $repoId = $projectConfig.RepositoryId
        $pipelineId = $projectConfig.CIPipeLineId
        $varGroupId = $projectConfig.CICDVarGroupID
        $adoProject = $projectConfig.Project
        $adoOrg = $projectConfig.OrgName
        
        Write-Output "Config loaded: Org=$adoOrg, Project=$adoProject, RepoId=$repoId, PipelineId=$pipelineId, VarGroupId=$varGroupId"
    } catch {
        Write-Warning "Could not read project config: $($_.Exception.Message)"
    }
} else {
    Write-Output "Config file not found at: $configPath"
}

# Delete Azure DevOps resources if we have the necessary information
$adoErrors = @()
if ($PAT -and $adoOrg -and $adoProject) {
    Write-Output "Attempting to delete ADO resources..."
    $headers = @{
        Authorization = "Basic " + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes(":$PAT"))
        "Content-Type" = "application/json"
    }

    $encodedProject = [System.Uri]::EscapeDataString($adoProject)

    # Delete Pipeline using REST API
    if ($pipelineId) {
        try {
            $pipelineUri = "https://dev.azure.com/$adoOrg/$encodedProject/_apis/build/definitions/$pipelineId`?api-version=7.1"
            Write-Output "Deleting pipeline: $pipelineUri"
            Invoke-RestMethod -Uri $pipelineUri -Method Delete -Headers $headers -ErrorAction Stop
            Write-Output "Deleted pipeline with ID: $pipelineId"
        } catch {
            $adoErrors += "Failed to delete pipeline: $($_.Exception.Message)"
            Write-Warning $adoErrors[-1]
        }
    }

    # Delete Variable Group
    if ($varGroupId) {
        try {
            $varGroupUri = "https://dev.azure.com/$adoOrg/$encodedProject/_apis/distributedtask/variablegroups/$varGroupId`?api-version=7.1-preview.1"
            Write-Output "Deleting variable group: $varGroupUri"
            Invoke-RestMethod -Uri $varGroupUri -Method Delete -Headers $headers -ErrorAction Stop
            Write-Output "Deleted variable group with ID: $varGroupId"
        } catch {
            $adoErrors += "Failed to delete variable group: $($_.Exception.Message)"
            Write-Warning $adoErrors[-1]
        }
    }

    # Delete Repository
    if ($repoId) {
        try {
            $repoUri = "https://dev.azure.com/$adoOrg/$encodedProject/_apis/git/repositories/$repoId`?api-version=7.1"
            Write-Output "Deleting repository: $repoUri"
            Invoke-RestMethod -Uri $repoUri -Method Delete -Headers $headers -ErrorAction Stop
            Write-Output "Deleted repository with ID: $repoId"
        } catch {
            $adoErrors += "Failed to delete repository: $($_.Exception.Message)"
            Write-Warning $adoErrors[-1]
        }
    }
} else {
    Write-Output "Skipping ADO deletion - missing required info: PAT=$($PAT -ne $null), Org=$($adoOrg -ne $null), Project=$($adoProject -ne $null)"
}

# Delete local project folder
try {
    Remove-Item -Path $projectPath -Force -Recurse
} catch {
    return New-OutputObj -projName $projectName -successStatus $false -message "Failed to delete project folder: $($_.Exception.Message)"
}

# Build success message
$message = "Project '$projectName' was successfully deleted"
if ($adoErrors.Count -gt 0) {
    $message += ", but some Azure DevOps resources could not be deleted: " + ($adoErrors -join "; ")
}

return New-OutputObj -projName $projectName -successStatus $true -message $message