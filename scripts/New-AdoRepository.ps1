param(
    [Parameter(Mandatory = $true)]
    [string]$Organization,
    
    [Parameter(Mandatory = $true)]
    [string]$Project,
    
    [Parameter(Mandatory = $true)]
    [string]$RepositoryName,
    
    [Parameter(Mandatory = $true)]
    [string]$PAT,
    
    [Parameter(Mandatory = $true)]
    [string]$ProjectName,
    
    [Parameter(Mandatory = $false)]
    [string]$GitUserName = "PSU App Service",
    
    [Parameter(Mandatory = $false)]
    [string]$GitUserEmail = "psu-app@automation.service"
)

try {
    # Create base64 encoded auth header
    $base64AuthInfo = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes(":$PAT"))
    
    # Get the project ID
    $projectUri = "https://dev.azure.com/$Organization/_apis/projects/$Project`?api-version=7.1"
    $projectInfo = Invoke-RestMethod -Uri $projectUri -Method Get -Headers @{
        Authorization = "Basic $base64AuthInfo"
    }
    
    # Prepare the request body with project ID
    $body = @{
        name = $RepositoryName
        project = @{
            id = $projectInfo.id
        }
    } | ConvertTo-Json
    
    # API endpoint for creating a repository
    $uri = "https://dev.azure.com/$Organization/$Project/_apis/git/repositories?api-version=7.1"
    
    # Create the repository
    $response = Invoke-RestMethod -Uri $uri -Method Post -Headers @{
        Authorization = "Basic $base64AuthInfo"
        "Content-Type" = "application/json"
    } -Body $body
    
    # Define the local project path
    $localProjectPath = "C:\ppdo\projects\$ProjectName"
    
    # Check if local project exists
    if (-not (Test-Path $localProjectPath)) {
        return @{
            Succeeded = $false
            Message = "Local project path not found: $localProjectPath"
            Data = $null
        }
    }
    
    # Initialize git repository if not already initialized
    Push-Location $localProjectPath
    try {
        # Check if git is initialized
        $gitExists = Test-Path (Join-Path $localProjectPath ".git")
        
        if (-not $gitExists) {
            # Initialize git repo
            git init
            git config user.name $GitUserName
            git config user.email $GitUserEmail
        }
        else {
            # Update git config even if repo exists
            git config user.name $GitUserName
            git config user.email $GitUserEmail
        }
        
        # Add all files
        git add .
        
        # Check if there are changes to commit
        $status = git status --porcelain
        if ($status) {
            # Commit files
            git commit -m "Initial commit from PSU"
        }
        
        # Add remote origin with PAT authentication
        $remoteUrl = "https://$PAT@dev.azure.com/$Organization/$Project/_git/$RepositoryName"
        
        # Remove existing origin if it exists
        git remote remove origin 2>$null
        
        # Add new origin
        git remote add origin $remoteUrl
        
        # Push to remote
        git push -u origin --all
        
        Pop-Location
    }
    catch {
        Pop-Location
        return @{
            Succeeded = $false
            Message = "Failed to push files to repository: $($_.Exception.Message)"
            Data = $null
        }
    }
    
    # Return success result
    return @{
        Succeeded = $true
        Message = "Repository '$RepositoryName' created successfully and files pushed to project '$Project'"
        Data = @{
            Id = $response.id
            Name = $response.name
            Url = $response.url
            WebUrl = $response.webUrl
            RemoteUrl = $response.remoteUrl
            DefaultBranch = $response.defaultBranch
            ProjectId = $response.project.id
            ProjectName = $response.project.name
            LocalPath = $localProjectPath
        }
    }
}
catch {
    # Return failure result
    return @{
        Succeeded = $false
        Message = "Failed to create repository: $($_.Exception.Message)"
        Data = $null
    }
}
