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
    # Check if Az.Accounts module is available
    if (-not (Get-Module -ListAvailable -Name Az.Accounts)) {
        $output = New-OutputObj -Succeeded $false -Message "Az.Accounts module not installed. Please install with: Install-Module -Name Az.Accounts"
        return ($output | ConvertTo-Json -Depth 10 -Compress)
    }
    
    # Import module if not already imported
    if (-not (Get-Module -Name Az.Accounts)) {
        Import-Module Az.Accounts -ErrorAction Stop
    }

    # $tenantId = Get-PSUVariable -Name "tenantId"
    # $clientId = Get-PSUVariable -Name "psuClientId"
    # $clientSecret = Get-PSUVariable -Name "psuClientSecret"

    # TODO: use secret store somehow
    $tenantId = "af3de6f8-2457-4c67-aeb7-4832f1fc83e5"
    $clientId = "bd351aed-6bfb-4ef5-96e0-64d8659da6aa"
    $clientSecret = "9Zk8Q~t2Od-0zGVVIg5Ok1RJ_BzxEyXj5N6.1bjO"
    
    if (-not $tenantId -or -not $clientId -or -not $clientSecret) {
        $output = New-OutputObj -Succeeded $false -Message "Azure service principal credentials not configured. Variables tenantId='$tenantId', psuClientId='$clientId', psuClientSecret exists=$(-not [string]::IsNullOrEmpty($clientSecret)). Please set values in PSU Admin Console (Platform -> Variables)."
        return ($output | ConvertTo-Json -Depth 10 -Compress)
    }
    
    # Convert client secret to secure string and create credential
    $securePassword = ConvertTo-SecureString -String $clientSecret -AsPlainText -Force
    $credential = New-Object System.Management.Automation.PSCredential($clientId, $securePassword)
    
    # Check if already connected with the correct service principal
    $context = Get-AzContext
    if (-not $context -or $context.Account.Id -ne $clientId) {
        try {
            # Connect using service principal
            Connect-AzAccount -ServicePrincipal -Credential $credential -TenantId $tenantId -ErrorAction Stop | Out-Null
            $context = Get-AzContext
        }
        catch {
            $output = New-OutputObj -Succeeded $false -Message "Failed to connect to Azure with service principal. Verify the app registration has proper permissions. Error: $($_.Exception.Message)"
            return ($output | ConvertTo-Json -Depth 10 -Compress)
        }
    }
    
    # Get all subscriptions the service principal has access to
    $subscriptions = Get-AzSubscription -ErrorAction Stop
    
    if (-not $subscriptions) {
        $output = New-OutputObj -Succeeded $false -Message "No Azure subscriptions found. Ensure the service principal has Reader role on subscriptions."
        return ($output | ConvertTo-Json -Depth 10 -Compress)
    }
    
    # Format subscription data
    $subData = @($subscriptions | ForEach-Object {
        @{
            Id = $_.Id
            Name = $_.Name
            TenantId = $_.TenantId
        }
    })
    
    $output = New-OutputObj -Succeeded $true -Message "Successfully retrieved $($subData.Count) subscription(s) using service principal" -Data $subData
    return ($output | ConvertTo-Json -Depth 10 -Compress)
}
catch {
    $output = New-OutputObj -Succeeded $false -Message "Error retrieving Azure subscriptions: $($_.Exception.Message)"
    return ($output | ConvertTo-Json -Depth 10 -Compress)
}
