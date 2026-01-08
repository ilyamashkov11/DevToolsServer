param(
    [Parameter(Mandatory = $true)]
    [string]$Organization,
    
    [Parameter(Mandatory = $true)]
    [string]$ProjectName,

    [Parameter(Mandatory = $true)]
    [string]$PAT
)

# Function to create standardized output
function New-OutputObj {
    param(
        [bool]$Succeeded,
        [string]$Message,
        [object]$Data = $null
    )
    
    return @{
        Succeeded = $Succeeded
        Message = $Message
        Data = $Data
    }
}

try {
    if ([string]::IsNullOrEmpty($PAT)) {
        $output = New-OutputObj -Succeeded $false -Message "Azure DevOps PAT not configured. Please set ADO PAT in PSU secrets."
        return ($output | ConvertTo-Json -Depth 10 -Compress)
    }
    
    # Encode PAT for basic auth
    $base64AuthInfo = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes(":$PAT"))
    
    # Get list of repositories in the project
    $uri = "https://dev.azure.com/$Organization/$ProjectName/_apis/git/repositories?api-version=7.1"
    
    $headers = @{
        Authorization = "Basic $base64AuthInfo"
        "Content-Type" = "application/json"
    }
    
    $response = Invoke-RestMethod -Uri $uri -Method Get -Headers $headers -ErrorAction Stop
    
    if (-not $response.value -or $response.value.Count -eq 0) {
        $output = New-OutputObj -Succeeded $true -Message "No repositories found in project '$ProjectName'." -Data @()
        return ($output | ConvertTo-Json -Depth 10 -Compress)
    }
    
    # Format repository data
    $repoData = @($response.value | ForEach-Object {
        @{
            Id = $_.id
            Name = $_.name
            Url = $_.url
            RemoteUrl = $_.remoteUrl
            WebUrl = $_.webUrl
            DefaultBranch = $_.defaultBranch
            Size = $_.size
            Project = @{
                Id = $_.project.id
                Name = $_.project.name
            }
        }
    })
    
    $output = New-OutputObj -Succeeded $true -Message "Successfully retrieved $($repoData.Count) repositor(ies) from project '$ProjectName'" -Data $repoData
    return ($output | ConvertTo-Json -Depth 10 -Compress)
}
catch {
    $output = New-OutputObj -Succeeded $false -Message "Error retrieving Azure DevOps repositories: $($_.Exception.Message)"
    return ($output | ConvertTo-Json -Depth 10 -Compress)
}
