param(
    [Parameter(Mandatory = $true)]
    [string] $OrganizationName,

    [Parameter(Mandatory = $true)]
    [string] $PAT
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
    
    # Get list of projects in the organization
    $uri = "https://dev.azure.com/$OrganizationName/_apis/projects?api-version=7.1"
    
    $headers = @{
        Authorization = "Basic $base64AuthInfo"
        "Content-Type" = "application/json"
    }
    
    $response = Invoke-RestMethod -Uri $uri -Method Get -Headers $headers -ErrorAction Stop
    
    if (-not $response.value -or $response.value.Count -eq 0) {
        $output = New-OutputObj -Succeeded $true -Message "No projects found in organization '$OrganizationName'." -Data @()
        return ($output | ConvertTo-Json -Depth 10 -Compress)
    }
    
    # Format project data
    $projectData = @($response.value | ForEach-Object {
        @{
            Id = $_.id
            Name = $_.name
            Description = $_.description
            State = $_.state
            Visibility = $_.visibility
            Url = $_.url
        }
    })
    
    $output = New-OutputObj -Succeeded $true -Message "Successfully retrieved $($projectData.Count) project(s) from organization '$OrganizationName'" -Data $projectData
    return ($output | ConvertTo-Json -Depth 10 -Compress)
}
catch {
    $output = New-OutputObj -Succeeded $false -Message "Error retrieving Azure DevOps projects: $($_.Exception.Message)"
    return ($output | ConvertTo-Json -Depth 10 -Compress)
}
