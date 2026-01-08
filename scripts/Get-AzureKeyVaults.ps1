param(
    [Parameter(Mandatory = $true)]
    [string]$SubscriptionId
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
    # Check if Az.KeyVault module is available
    if (-not (Get-Module -ListAvailable -Name Az.KeyVault)) {
        $output = New-OutputObj -Succeeded $false -Message "Az.KeyVault module not installed. Please install with: Install-Module -Name Az.KeyVault"
        return ($output | ConvertTo-Json -Depth 10 -Compress)
    }
    
    # Import modules if not already imported
    if (-not (Get-Module -Name Az.Accounts)) {
        Import-Module Az.Accounts -ErrorAction Stop
    }
    if (-not (Get-Module -Name Az.KeyVault)) {
        Import-Module Az.KeyVault -ErrorAction Stop
    }

    # TODO: use secret store somehow
    $tenantId = "af3de6f8-2457-4c67-aeb7-4832f1fc83e5"
    $clientId = "bd351aed-6bfb-4ef5-96e0-64d8659da6aa"
    $clientSecret = "9Zk8Q~t2Od-0zGVVIg5Ok1RJ_BzxEyXj5N6.1bjO"
    
    if (-not $tenantId -or -not $clientId -or -not $clientSecret) {
        $output = New-OutputObj -Succeeded $false -Message "Azure service principal credentials not configured."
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
        }
        catch {
            $output = New-OutputObj -Succeeded $false -Message "Failed to connect to Azure with service principal. Error: $($_.Exception.Message)"
            return ($output | ConvertTo-Json -Depth 10 -Compress)
        }
    }
    
    # Set subscription context
    Set-AzContext -SubscriptionId $SubscriptionId -ErrorAction Stop | Out-Null
    
    # Get all Key Vaults in the subscription
    $keyVaults = Get-AzKeyVault -ErrorAction Stop
    
    if (-not $keyVaults) {
        $output = New-OutputObj -Succeeded $true -Message "No Key Vaults found in subscription $SubscriptionId" -Data @()
        return ($output | ConvertTo-Json -Depth 10 -Compress)
    }
    
    # Format Key Vault data
    $kvData = @($keyVaults | ForEach-Object {
        @{
            VaultName = $_.VaultName
            ResourceGroupName = $_.ResourceGroupName
            Location = $_.Location
            ResourceId = $_.ResourceId
        }
    })
    
    $output = New-OutputObj -Succeeded $true -Message "Successfully retrieved $($kvData.Count) Key Vault(s) from subscription using service principal" -Data $kvData
    return ($output | ConvertTo-Json -Depth 10 -Compress)
}
catch {
    $output = New-OutputObj -Succeeded $false -Message "Error retrieving Key Vaults: $($_.Exception.Message)"
    return ($output | ConvertTo-Json -Depth 10 -Compress)
}
