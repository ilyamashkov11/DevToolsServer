Param(
    [Parameter(Mandatory = $true)]
    [string] $ProjectName,

    [Parameter(Mandatory = $true)]
    [string] $SubscriptionId,

    [Parameter(Mandatory = $true)]
    [string] $SubscriptionName,

    [Parameter(Mandatory = $true)]
    [string] $TenantId,

    [Parameter(Mandatory = $true)]
    [string] $KeyVaultName,

    [Parameter(Mandatory = $true)]
    [string] $AdoProjectName,

    [Parameter(Mandatory = $true)]
    [string] $AdoOrg,

    [Parameter(Mandatory = $true)]
    [string] $RepositoryName,

    [Parameter(Mandatory = $true)]
    [string] $SourcePowerPlatformEnvName,

    [Parameter(Mandatory = $true)]
    [string] $SourcePowerPlatformEnvUrl,

    [Parameter(Mandatory = $true)]
    [string] $TargetPowerPlatformEnvName,

    [Parameter(Mandatory = $true)]
    [string] $TargetPowerPlatformEnvUrl,

    [Parameter(Mandatory = $true)]
    [string] $PAT,

    [Parameter(Mandatory = $true)]
    [string] $AppId,

    [Parameter(Mandatory = $true)]
    [string] $ClientSecret,

    [Parameter(Mandatory = $false)]
    [string] $GitUserName = "PSU App Registration",

    [Parameter(Mandatory = $false)]
    [string] $GitUserEmail = "psu-app@automation.service"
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
$ppdoTemplatePath = "C:\ppdo-template\*"
$newProjectPath = Join-Path $projectsFolderPath $ProjectName

# Set initial progress
Set-PSUCache -Key "CreateProgress_$ProjectName" -Value 5
Set-PSUCache -Key "CreateStatus_$ProjectName" -Value "Starting project creation..."

$projAlreadyExists = Test-Path -Path $newProjectPath

if ($projAlreadyExists) {
    $outputObj = New-OutputObj -projName $ProjectName -successStatus $false -message "A project with the name '$($ProjectName)' already exists. Please enter a different name."
    return $outputObj
}

Set-PSUCache -Key "CreateProgress_$ProjectName" -Value 10
Set-PSUCache -Key "CreateStatus_$ProjectName" -Value "Creating project folder structure..."

New-Item -ItemType Directory -Path $newProjectPath | Out-Null

Copy-Item -Path $ppdoTemplatePath -Destination $newProjectPath -Recurse

Remove-Item -Path "$newProjectPath\SolutionTemplate" -Recurse -Force

Rename-Item -Path "$newProjectPath\PowerPlatformDevOps.sln" -NewName "$ProjectName.sln"
Rename-Item -Path "$newProjectPath\emptyProject.json" -NewName "$ProjectName.json"
Rename-Item -Path "$newProjectPath\file.gitignore" -NewName ".gitignore"
Rename-Item -Path "$newProjectPath\file.artifactignore" -NewName ".artifactignore"
Rename-Item -Path "$newProjectPath\file.gitattributes" -NewName ".gitattributes"

# Setting base settings
$projectConfigPath = "$newProjectPath\$ProjectName.json"
$projectConfigJson = Get-Content -Path $projectConfigPath -Raw | ConvertFrom-Json

Set-PSUCache -Key "CreateProgress_$ProjectName" -Value 20
Set-PSUCache -Key "CreateStatus_$ProjectName" -Value "Configuring project settings..."

$projectConfigJson.OrgName = $AdoOrg
$projectConfigJson.Project = $AdoProjectName
$projectConfigJson.gitRepo = $RepositoryName
$projectConfigJson.selectedSubscription = $SubscriptionId
$projectConfigJson.selectedSubscriptionName = $SubscriptionName
$projectConfigJson.TenantId = $TenantId
$projectConfigJson.ClientId = $AppId
$projectConfigJson.ClientSecret = $ClientSecret
$projectConfigJson.AzureKeyVaultName = $KeyVaultName
$projectConfigJson.ProjectAdded = $true
$projectConfigJson.SourceControlConfigured = $false
$projectConfigJson.CICDEnvironmentName = $SourcePowerPlatformEnvName
$projectConfigJson.CICDEnvironmentURL = $SourcePowerPlatformEnvUrl
$projectConfigJson.TargetPowerPlatformEnvName = $TargetPowerPlatformEnvName
$projectConfigJson.TargetPowerPlatformEnvUrl = $TargetPowerPlatformEnvUrl

# Initialize git repository and create remote
try {
    Set-PSUCache -Key "CreateProgress_$ProjectName" -Value 30
    Set-PSUCache -Key "CreateStatus_$ProjectName" -Value "Initializing git repository..."
    
    Push-Location $newProjectPath
    
    # Initialize git with main as default branch (suppress output)
    git init -b main 2>&1 | Out-Null
    
    # Configure git user for this repository
    git config user.name $GitUserName 2>&1 | Out-Null
    git config user.email $GitUserEmail 2>&1 | Out-Null
    
    # Add all files
    git add . 2>&1 | Out-Null
    
    Set-PSUCache -Key "CreateProgress_$ProjectName" -Value 40
    Set-PSUCache -Key "CreateStatus_$ProjectName" -Value "Committing files to local repository..."
    
    # Initial commit
    git commit -m "Initial commit - Project created by PSU" 2>&1 | Out-Null
    
    Pop-Location
    
    Set-PSUCache -Key "CreateProgress_$ProjectName" -Value 50
    Set-PSUCache -Key "CreateStatus_$ProjectName" -Value "Creating remote repository in Azure DevOps..."
    
    # Create remote repository in Azure DevOps
    $base64AuthInfo = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes(":$PAT"))
    
    try {
        # Get the project details 
        $projectUri = "https://dev.azure.com/$AdoOrg/_apis/projects/$AdoProjectName`?api-version=7.1"
        $projectInfo = Invoke-RestMethod -Uri $projectUri -Method Get -Headers @{
            Authorization = "Basic $base64AuthInfo"
        }
    } catch {
        throw "Failed to get project details: $($_.Exception.Message)"
    }
    
    try {
        Set-PSUCache -Key "CreateProgress_$ProjectName" -Value 55
        # Create repository
        $body = @{
            name = $RepositoryName
            project = @{
                id = $projectInfo.id
            }
        } | ConvertTo-Json
        
        # Use project ID in the URI instead of name
        $repoUri = "https://dev.azure.com/$AdoOrg/_apis/git/repositories?api-version=7.1"
        $repoResponse = Invoke-RestMethod -Uri $repoUri -Method Post -Headers @{
            Authorization = "Basic $base64AuthInfo"
            "Content-Type" = "application/json"
        } -Body $body
    } catch {
        throw "Failed to create repository: $($_.Exception.Message)"
    }
    
    try {
        Set-PSUCache -Key "CreateProgress_$ProjectName" -Value 65
        Set-PSUCache -Key "CreateStatus_$ProjectName" -Value "Pushing code to remote repository..."
        
        # Push to remote
        Push-Location $newProjectPath
        
        # URL-encode the project name for git remote URL (replace + with %20)
        $encodedProjectName = [System.Uri]::EscapeDataString($AdoProjectName)
        
        # Add remote origin with PAT authentication (use URL-encoded project name)
        $remoteUrl = "https://$PAT@dev.azure.com/$AdoOrg/$encodedProjectName/_git/$RepositoryName"
        git remote add origin $remoteUrl 2>&1 | Out-Null
        
        # Push to remote (suppress progress output)
        git push -u origin --all 2>&1 | Out-Null
        
        Pop-Location
    } catch {
        Pop-Location
        throw "Failed to push to remote: $($_.Exception.Message)"
    }
    
    try {
        Set-PSUCache -Key "CreateProgress_$ProjectName" -Value 75
        Set-PSUCache -Key "CreateStatus_$ProjectName" -Value "Creating Azure DevOps pipeline..."
        
        # Create Azure DevOps pipeline linked to build.yml
        $pipelineBody = @{
            name = $ProjectName
            folder = "\"
            configuration = @{
                type = "yaml"
                path = "/build.yaml"
                repository = @{
                    id = $repoResponse.id
                    type = "azureReposGit"
                }
            }
        } | ConvertTo-Json -Depth 10
        
        $pipelineUri = "https://dev.azure.com/$AdoOrg/$encodedProjectName/_apis/pipelines?api-version=7.1"
        $pipelineResponse = Invoke-RestMethod -Uri $pipelineUri -Method Post -Headers @{
            Authorization = "Basic $base64AuthInfo"
            "Content-Type" = "application/json"
        } -Body $pipelineBody
    } catch {
        throw "Failed to create pipeline: $($_.Exception.Message)"
    }
    
    try {
        Set-PSUCache -Key "CreateProgress_$ProjectName" -Value 85
        Set-PSUCache -Key "CreateStatus_$ProjectName" -Value "Creating variable group..."
        
        # Create Azure DevOps Variable Group (Library)
        $variableGroupBody = @{
            name = "$ProjectName-Variables"
            description = "Variable group for $ProjectName project"
            type = "Vsts"
            variables = @{
                "ProjectName" = @{
                    value = $ProjectName
                }
            }
        } | ConvertTo-Json -Depth 10
        
        $varGroupUri = "https://dev.azure.com/$AdoOrg/$encodedProjectName/_apis/distributedtask/variablegroups?api-version=7.1-preview.1"
        $varGroupResponse = Invoke-RestMethod -Uri $varGroupUri -Method Post -Headers @{
            Authorization = "Basic $base64AuthInfo"
            "Content-Type" = "application/json"
        } -Body $variableGroupBody
    } catch {
        throw "Failed to create variable group: $($_.Exception.Message)"
    }
    
    Set-PSUCache -Key "CreateProgress_$ProjectName" -Value 95
    Set-PSUCache -Key "CreateStatus_$ProjectName" -Value "Finalizing project configuration..."
    
    # Update project configuration with repository ID, pipeline ID, variable group ID, and SourceControlConfigured flag
    $projectConfigJson.SourceControlConfigured = $true
    
    Write-Output "DEBUG: About to set RepositoryId to: $($repoResponse.id)"
    Write-Output "DEBUG: Current RepositoryId value: $($projectConfigJson.RepositoryId)"
    
    $projectConfigJson.RepositoryId = $repoResponse.id
    
    Write-Output "DEBUG: After assignment, RepositoryId value: $($projectConfigJson.RepositoryId)"
    
    $projectConfigJson.CIPipeLineId = $pipelineResponse.id
    $projectConfigJson.CICDVarGroupID = $varGroupResponse.id
    
    Write-Output "DEBUG: Before writing JSON, RepositoryId = $($projectConfigJson.RepositoryId), PipelineId = $($projectConfigJson.CIPipeLineId), VarGroupId = $($projectConfigJson.CICDVarGroupID)"
    
    $projectConfigJson | ConvertTo-Json -Depth 10 | Set-Content -Path $projectConfigPath
}
catch {
    Pop-Location
    # Return partial success - project created but remote setup failed
    return New-OutputObj -projName $ProjectName -successStatus $false -message "Project '$($ProjectName)' was created but failed: $($_.Exception.Message)"
}

Set-PSUCache -Key "CreateProgress_$ProjectName" -Value 100
Set-PSUCache -Key "CreateStatus_$ProjectName" -Value "Project created successfully!"

return New-OutputObj -projName $ProjectName -successStatus $true -message "Project '$($ProjectName)' was successfuly created and pushed to Azure DevOps"