Param(
    [Parameter(Mandatory = $false)]
    [string] $TenantId
)

function New-OutputObj {
    Param (
        [Parameter(Mandatory = $true)]
        [bool] $successStatus,

        [Parameter(Mandatory = $true)]
        [string] $message,

        [Parameter(Mandatory = $false)]
        [array] $environments
    )

    return @{
        Succeeded = $successStatus
        Message = $message
        Environments = $environments
    }
}

try {
    # Check if pac CLI is available
    $pacCheck = Get-Command pac -ErrorAction SilentlyContinue
    if (-not $pacCheck) {
        return New-OutputObj -successStatus $false -message "Power Platform CLI (pac) is not installed or not in PATH" -environments @()
    }

    # Check current authentication status
    Write-Output "Checking authentication status..."
    $authList = pac auth list 2>&1 | Out-String
    Write-Output "Auth list output: $authList"

    # Check if any auth profile exists (pac auth list doesn't show tenant IDs, so we can't filter by tenant)
    $hasProfile = $authList -match "\[\d+\]"
    
    if (-not $hasProfile) {
        Write-Output "No PAC auth profile found. Creating new profile..."
        
        # Get credentials from environment variables or PSU secrets
        $appId = "bd351aed-6bfb-4ef5-96e0-64d8659da6aa" #TODO: move this to a secret storage
        $clientSecret = "9Zk8Q~t2Od-0zGVVIg5Ok1RJ_BzxEyXj5N6.1bjO" #TODO: move this to a secret storage
        
        $cloudInstance = "Public"

        if (-not $appId -or -not $clientSecret -or -not $TenantId) {
            return New-OutputObj -successStatus $false -message "Missing authentication credentials. Set PAC_APP_ID, PAC_CLIENT_SECRET, and PAC_TENANT_ID environment variables." -environments @()
        }

        # Create auth profile using service principal
        Write-Output "Creating PAC auth profile for tenant $TenantId..."
        $authResult = pac auth create --applicationId $appId --clientSecret $clientSecret --tenant $TenantId --cloud $cloudInstance 2>&1 | Out-String
        
        if ($LASTEXITCODE -ne 0) {
            return New-OutputObj -successStatus $false -message "Failed to create PAC auth profile: $authResult" -environments @()
        }
        
        Write-Output "Auth profile created successfully"
    } else {
        Write-Output "PAC auth profile found"
    }

    # Get list of environments (assumes already authenticated via service principal or interactive login)
    Write-Output "Retrieving Power Platform environments..."
    
    # Use --json flag for JSON output
    $envListOutput = pac env list --json 2>&1 | Out-String
    
    if ($LASTEXITCODE -ne 0) {
        return New-OutputObj -successStatus $false -message "Failed to retrieve environments. Exit code: $LASTEXITCODE. Output: $envListOutput" -environments @()
    }

    # Parse JSON output
    try {
        $environments = $envListOutput | ConvertFrom-Json
        
        $envList = @()
        foreach ($env in $environments) {
            $envList += @{
                Name = $env.FriendlyName
                EnvironmentId = $env.EnvironmentIdentifier.Id
                EnvironmentUrl = $env.EnvironmentUrl
                UniqueName = $env.UniqueName
                OrganizationId = $env.OrganizationId
                Geo = $env.Geo
                Type = $env.EnvironmentIdentifier.Type
                IsDefault = $env.EnvironmentIdentifier.IsDefault
            }
        }
        
        if ($envList.Count -eq 0) {
            return New-OutputObj -successStatus $false -message "No environments found in output: $envListOutput" -environments @()
        }
    } catch {
        return New-OutputObj -successStatus $false -message "Failed to parse JSON output: $($_.Exception.Message). Output: $envListOutput" -environments @()
    }

    Write-Output "Found $($envList.Count) environments"
    return New-OutputObj -successStatus $true -message "Successfully retrieved $($envList.Count) Power Platform environments" -environments $envList
} catch {
    return New-OutputObj -successStatus $false -message "Error retrieving Power Platform environments: $($_.Exception.Message)" -environments @()
}