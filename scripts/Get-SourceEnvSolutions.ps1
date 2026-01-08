Param(
    [Parameter(Mandatory = $true)]
    [string]$EnvironmentUrl,
    
    [Parameter(Mandatory = $true)]
    [string]$TenantId,

    [Parameter(Mandatory = $true)]
    [string]$AppId,

    [Parameter(Mandatory = $true)]
    [string]$ClientSecret
)

try {
    Write-Host "Fetching solutions from environment: $EnvironmentUrl" -ForegroundColor Cyan
    
    # Import the Microsoft.Xrm.Data.PowerShell module
    try {
        $moduleName = 'Microsoft.Xrm.Data.Powershell'
        $moduleVersion = '2.8.21'
        Import-Module Microsoft.Xrm.Data.PowerShell -Force -ErrorAction SilentlyContinue
    } catch {
        Write-Host "Failed to load Microsoft.Xrm.Data.PowerShell module: $($_.Exception.Message)" -ForegroundColor Red
        return @()
    }
    
    # Connect to Dataverse
    Write-Host "Connecting to Dataverse..." -ForegroundColor Yellow
    try {
        $connectionString = "AuthType=ClientSecret;Url=$EnvironmentUrl;ClientId=$AppId;ClientSecret='$ClientSecret'"
        $conn = Connect-CrmOnline -ConnectionString $connectionString -ConnectionTimeoutInSeconds 600
        
        if (-not $conn.IsReady) {
            Write-Host "Failed to connect to Dataverse: $($conn.LastCrmError)" -ForegroundColor Red
            return @()
        }
    } catch {
        Write-Host "Failed to connect to Dataverse: $($_.Exception.Message)" -ForegroundColor Red
        return @()
    }
    
    Write-Host "Connected successfully" -ForegroundColor Green
    
    # Fetch all custom solutions (excluding Microsoft default/system solutions)
    Write-Host "Fetching custom solutions..." -ForegroundColor Yellow
    
    $solutionFetch = @"
<fetch>
  <entity name='solution'>
    <attribute name='solutionid'/>
    <attribute name='uniquename'/>
    <attribute name='friendlyname'/>
    <attribute name='version'/>
    <attribute name='description'/>
    <attribute name='publisherid'/>
    <attribute name='ismanaged'/>
    <attribute name='createdon'/>
    <attribute name='modifiedon'/>
    <link-entity name='publisher' from='publisherid' to='publisherid' alias='pub'>
      <attribute name='uniquename'/>
      <attribute name='friendlyname'/>
      <attribute name='customizationprefix'/>
      <filter type='and'>
        <condition attribute='uniquename' operator='not-like' value='Microsoft%'/>
        <condition attribute='uniquename' operator='not-like' value='%msdyn%'/>
        <condition attribute='uniquename' operator='ne' value='MicrosoftCorporation'/>
        <condition attribute='uniquename' operator='ne' value='Cds'/>
        <condition attribute='uniquename' operator='ne' value='CdsDefault'/>
      </filter>
    </link-entity>
    <filter type='and'>
      <condition attribute='isvisible' operator='eq' value='1'/>
      <condition attribute='uniquename' operator='not-in'>
        <value>Default</value>
        <value>Active</value>
        <value>Basic</value>
        <value>System</value>
      </condition>
    </filter>
    <order attribute='friendlyname' descending='false'/>
  </entity>
</fetch>
"@
    
    $solutionResults = Get-CrmRecordsByFetch -conn $conn -Fetch $solutionFetch
    
    if ($solutionResults.CrmRecords.Count -eq 0) {
        Write-Host "No solutions found in environment" -ForegroundColor Yellow
        return @()
    }
    
    Write-Host "Found $($solutionResults.CrmRecords.Count) solutions" -ForegroundColor Green
    
    # Convert to array of objects for easy consumption
    $solutions = @()
    foreach ($solution in $solutionResults.CrmRecords) {
        $solutions += [PSCustomObject]@{
            SolutionId = $solution.solutionid
            SolutionName = $solution.uniquename
            DisplayName = $solution.friendlyname
            Version = $solution.version
            Description = $solution.description
            IsManaged = $solution.ismanaged
            PublisherId = $solution.publisherid
            PublisherName = $solution.'pub.uniquename'
            PublisherFriendlyName = $solution.'pub.friendlyname'
            PublisherPrefix = $solution.'pub.customizationprefix'
            CreatedOn = $solution.createdon
            ModifiedOn = $solution.modifiedon
        }
    }
    
    return $solutions
    
} catch {
    Write-Host "Error fetching solutions: $_" -ForegroundColor Red
    return @()
}
