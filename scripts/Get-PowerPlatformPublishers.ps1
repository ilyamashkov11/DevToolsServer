Param(
    [Parameter(Mandatory = $false)]
    [string]$EnvironmentUrl = "https://ilya-target-env.crm6.dynamics.com/",
    
    [Parameter(Mandatory = $false)]
    [string]$TenantId = "af3de6f8-2457-4c67-aeb7-4832f1fc83e5"
)

# Suppress all verbose output to avoid corrupting JSON
$VerbosePreference = 'SilentlyContinue'
$WarningPreference = 'SilentlyContinue'

try {
    # Import the Microsoft.Xrm.Data.PowerShell module
    # try {
    #     $moduleName = 'Microsoft.Xrm.Data.Powershell'
    #     $moduleVersion = '2.8.21'
        
    #     $existingModule = Get-Module -Name $moduleName -ListAvailable | Where-Object { $_.Version -ge $moduleVersion }
    #     if (-not $existingModule) {
    #         Install-Module -Name $moduleName -MinimumVersion $moduleVersion -Scope AllUsers -Force | Out-Null
    #     }
    #     Import-Module Microsoft.Xrm.Data.PowerShell -Force -ErrorAction Stop | Out-Null
    # } catch {
    #     # Return empty array on error
    #     return @()
    # }
    
    # Get service principal credentials
    $appId = "bd351aed-6bfb-4ef5-96e0-64d8659da6aa"
    $clientSecret = "9Zk8Q~t2Od-0zGVVIg5Ok1RJ_BzxEyXj5N6.1bjO"
    
    if ([string]::IsNullOrEmpty($clientSecret)) {
        return @()
    }
    
    # Connect to Dataverse
    try {
        $connectionString = "AuthType=ClientSecret;Url=$EnvironmentUrl;ClientId=$appId;ClientSecret='$clientSecret'"
        $conn = Connect-CrmOnline -ConnectionString $connectionString -ConnectionTimeoutInSeconds 600
        
        if (-not $conn.IsReady) {
            return @()
        }
    } catch {
        return @()
    }
    
    # Fetch all publishers (excluding Microsoft publishers)
    $publisherFetch = @"
<fetch>
  <entity name='publisher'>
    <attribute name='publisherid'/>
    <attribute name='uniquename'/>
    <attribute name='friendlyname'/>
    <attribute name='customizationprefix'/>
    <filter type='and'>
      <condition attribute='customizationprefix' operator='not-like' value='msdyn%'/>
      <condition attribute='customizationprefix' operator='not-like' value='mscrm%'/>
      <condition attribute='customizationprefix' operator='not-like' value='ms%'/>
    </filter>
    <order attribute='friendlyname' descending='false'/>
  </entity>
</fetch>
"@
    
    $publisherResult = Get-CrmRecordsByFetch -conn $conn -Fetch $publisherFetch
    
    if ($publisherResult.CrmRecords.Count -eq 0) {
        return @()
    }
    
    # Convert to a simple array of objects
    $publishers = @()
    foreach ($record in $publisherResult.CrmRecords) {
        $publishers += [PSCustomObject]@{
            PublisherId = $record.publisherid
            UniqueName = $record.uniquename
            FriendlyName = $record.friendlyname
            Prefix = $record.customizationprefix
        }
    }
    
    return $publishers
    
} catch {
    return @()
}
