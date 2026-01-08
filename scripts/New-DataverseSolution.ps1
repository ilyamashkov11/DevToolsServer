Param(
    [Parameter(Mandatory = $true)]
    [string]$SolutionName,
    
    [Parameter(Mandatory = $true)]
    [string]$PublisherName,
    
    [Parameter(Mandatory = $true)]
    [string]$EnvironmentUrl,
    
    [Parameter(Mandatory = $false)]
    [string]$Description = "",
    
    [Parameter(Mandatory = $true)]
    [string]$TenantId,

    [Parameter(Mandatory = $true)]
    [string]$AppId,

    [Parameter(Mandatory = $true)]
    [string]$ClientSecret,

    [Parameter(Mandatory = $false)]
    [string]$ProjectName = ""
)

function New-OutputObj {
    Param (
        [Parameter(Mandatory = $true)]
        [bool]$successStatus,

        [Parameter(Mandatory = $true)]
        [string]$message,

        [Parameter(Mandatory = $false)]
        $data = $null
    )

    return @{
        Succeeded = $successStatus
        Message = $message
        Data = $data
    }
}

try {
    Write-Output "Creating Dataverse solution '$SolutionName' ($SolutionName)..."
    
    # Check if pac CLI is available
    $pacCheck = Get-Command pac -ErrorAction SilentlyContinue
    if (-not $pacCheck) {
        return New-OutputObj -successStatus $false -message "Power Platform CLI (pac) is not installed or not in PATH"
    }
    
    # Check if authenticated
    $authList = pac auth list 2>&1 | Out-String
    $hasProfile = $authList -match "\[\d+\]"
    
    if (-not $hasProfile) {
        return New-OutputObj -successStatus $false -message "No PAC auth profile found. Please authenticate first."
    }
    
    # Select the environment
    Write-Output "Selecting environment: $EnvironmentUrl"
    $selectResult = pac env select --url $EnvironmentUrl 2>&1 | Out-String
    
    if ($LASTEXITCODE -ne 0) {
        return New-OutputObj -successStatus $false -message "Failed to select environment: $selectResult"
    }
    
    Write-Output "Environment selected successfully"
    
    # Import the Microsoft.Xrm.Data.PowerShell module to create solution in environment
    Write-Output "Importing Microsoft.Xrm.Data.PowerShell module..."
    $xrmModule = Get-Module -ListAvailable -Name Microsoft.Xrm.Data.PowerShell
    if (-not $xrmModule) {
        Write-Output "Microsoft.Xrm.Data.PowerShell module not found. Cannot create solution in environment."
    }
    
    try {
        $moduleName = 'Microsoft.Xrm.Data.Powershell'
        $moduleVersion = '2.8.21'
        Install-Module -Name $moduleName -MinimumVersion $moduleVersion -Scope AllUsers -Force
        Import-Module Microsoft.Xrm.Data.PowerShell -Force -ErrorAction SilentlyContinue
    } catch {
        return New-OutputObj -successStatus $false -message "Failed to load Microsoft.Xrm.Data.PowerShell module: $($_.Exception.Message)"
    }
    
    Write-Output "Module loaded successfully"
    
    if ([string]::IsNullOrEmpty($clientSecret)) {
        return New-OutputObj -successStatus $false -message "AZURE_CLIENT_SECRET environment variable not set. Required for Dataverse connection."
    }
    
    # Connect to Dataverse using service principal (matching PPDO pattern)
    Write-Output "Connecting to Dataverse environment..."
    try {
        # Use ClientSecret auth type matching Microsoft.PowerPlatform.DevOps pattern
        $connectionString = "AuthType=ClientSecret;Url=$EnvironmentUrl;ClientId=$AppId;ClientSecret='$ClientSecret'"
        $conn = Connect-CrmOnline -ConnectionString $connectionString -ConnectionTimeoutInSeconds 600
        
        if (-not $conn.IsReady) {
            return New-OutputObj -successStatus $false -message "Failed to connect to Dataverse: $($conn.LastCrmError)"
        }
    } catch {
        return New-OutputObj -successStatus $false -message "Failed to connect to Dataverse: $($_.Exception.Message)"
    }
    
    Write-Output "Connected to Dataverse"
    
    # Check if publisher already exists (using PPDO pattern)
    Write-Output "Checking for publisher with unique name '$PublisherName'..."
    $publisherUniqueName = ($PublisherName -replace ' ', '')
    
    $publisherFetch = @"
<fetch>
  <entity name='publisher'>
    <attribute name='publisherid'/>
    <attribute name='uniquename'/>
    <attribute name='friendlyname'/>
    <attribute name='customizationprefix'/>
    <filter>
      <condition attribute='uniquename' operator='eq' value='$PublisherName'/>
    </filter>
  </entity>
</fetch>
"@
    
    $publisherResult = Get-CrmRecordsByFetch -conn $conn -Fetch $publisherFetch
    
    if ($publisherResult.CrmRecords.Count -gt 0) {
        $publisher = $publisherResult.CrmRecords[0]
        $publisherId = $publisher.publisherid
        $publisherPrefix = $publisher.customizationprefix
        $publisherFriendlyName = $publisher.friendlyname
        Write-Output "Publisher found: $publisherFriendlyName (prefix: $publisherPrefix)"
        $PubLookup = New-CrmEntityReference -EntityLogicalName publisher -Id $publisherId
    } else {
        # Publisher does not exist - return error instead of creating
        return New-OutputObj -successStatus $false -message "Publisher with prefix '$PublisherPrefix' does not exist in the environment. Please create the publisher first or use an existing publisher prefix."
    }
    
    # Check if solution already exists (using PPDO pattern)
    Write-Output "Checking if solution '$SolutionName' already exists..."
    $solutionUniqueName = ($SolutionName -replace ' ', '')
    
    $solutionFetch = @"
<fetch>
  <entity name='solution'>
    <attribute name='solutionid'/>
    <attribute name='uniquename'/>
    <filter>
      <condition attribute='uniquename' operator='eq' value='$solutionUniqueName'/>
    </filter>
  </entity>
</fetch>
"@
    
    $existingSolution = Get-CrmRecordsByFetch -conn $conn -Fetch $solutionFetch
    
    if ($existingSolution.CrmRecords.Count -gt 0) {
        return New-OutputObj -successStatus $false -message "Solution with unique name '$solutionUniqueName' already exists in this environment"
    }
    
    # Create solution using PPDO pattern
    Write-Output "Creating solution '$SolutionName'..."
    $solutionFields = @{
        "uniquename" = $solutionUniqueName
        "friendlyname" = $SolutionName
        "version" = "1.0.0.0"
        "publisherid" = $PubLookup
    }
    
    if ($Description) {
        $solutionFields["description"] = $Description
    }
    
    try {
        $solutionId = New-CrmRecord -conn $conn -EntityLogicalName "solution" -Fields $solutionFields -ErrorAction Stop
        Write-Output "Solution created with ID: $solutionId"
        
        # Update project JSON with new solution if ProjectName is provided
        if ($ProjectName) {
            try {
                Write-Host "Updating project JSON..." -ForegroundColor Yellow
                $projectJsonPath = "C:\ppdo\projects\$ProjectName\$ProjectName.json"
                
                if (Test-Path $projectJsonPath) {
                    # Read existing project JSON
                    $projectData = Get-Content -Path $projectJsonPath -Raw | ConvertFrom-Json
                    
                    # Initialize DataverseSolutions array if it doesn't exist or is null
                    if ($null -eq $projectData.DataverseSolutions) {
                        $projectData.DataverseSolutions = @()
                    }
                    
                    # Get publisher friendly name from the query result
                    $publisherFriendlyName = $publisherResult.CrmRecords[0].friendlyname
                    
                    # Create solution object with all available data (matching Export-DataverseSolution structure)
                    $solutionObject = [ordered]@{
                        ID = $projectData.DataverseSolutions.Count
                        SolutionId = $solutionId
                        SolutionName = $SolutionName
                        DisplayName = $SolutionName
                        Description = $Description
                        Version = "1.0.0.0"
                        PublisherId = $publisherId
                        PublisherName = $PublisherName
                        PublisherDisplayName = $publisherFriendlyName
                        PublisherPrefix = $publisherPrefix
                        CreatedOn = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ss")
                        ModifiedOn = $null
                        LastExportDate = $null
                    }
                    
                    # Convert to ArrayList for easier manipulation
                    $solutionsList = [System.Collections.ArrayList]@($projectData.DataverseSolutions)
                    $solutionsList.Add($solutionObject) | Out-Null
                    $projectData.DataverseSolutions = $solutionsList.ToArray()
                    
                    # Write back to file
                    $projectData | ConvertTo-Json -Depth 10 | Set-Content -Path $projectJsonPath
                    Write-Host "✓ Solution added to project JSON!" -ForegroundColor Green
                } else {
                    Write-Host "⚠ Project JSON not found at: $projectJsonPath" -ForegroundColor Yellow
                }
            } catch {
                Write-Host "⚠ Failed to update project JSON: $_" -ForegroundColor Yellow
                Write-Host "Solution was created successfully but not added to project file." -ForegroundColor Yellow
            }
            
            # Copy SolutionTemplate folder to project directory and rename
            try {
                Write-Host "Copying SolutionTemplate to project folder..." -ForegroundColor Yellow
                $templatePath = "c:\ppdo-template\SolutionTemplate"
                $projectFolderPath = "C:\ppdo\projects\$ProjectName"
                $targetSolutionPath = Join-Path $projectFolderPath $SolutionName
                
                if (-not (Test-Path $templatePath)) {
                    Write-Host "⚠ SolutionTemplate not found at: $templatePath" -ForegroundColor Yellow
                } elseif (Test-Path $targetSolutionPath) {
                    Write-Host "⚠ Solution folder already exists at: $targetSolutionPath" -ForegroundColor Yellow
                } else {
                    # Copy the template folder
                    Copy-Item -Path $templatePath -Destination $targetSolutionPath -Recurse -Force
                    Write-Host "✓ SolutionTemplate copied to $targetSolutionPath" -ForegroundColor Green
                    
                    # Rename .csproj file
                    $oldCsprojPath = Join-Path $targetSolutionPath "SolutionTemplate.csproj"
                    $newCsprojPath = Join-Path $targetSolutionPath "$SolutionName.csproj"
                    if (Test-Path $oldCsprojPath) {
                        Rename-Item -Path $oldCsprojPath -NewName "$SolutionName.csproj"
                        Write-Host "✓ Renamed .csproj file to $SolutionName.csproj" -ForegroundColor Green
                    }
                    
                    # Rename .snk file
                    $oldSnkPath = Join-Path $targetSolutionPath "SolutionTemplate.snk"
                    $newSnkPath = Join-Path $targetSolutionPath "$SolutionName.snk"
                    if (Test-Path $oldSnkPath) {
                        Rename-Item -Path $oldSnkPath -NewName "$SolutionName.snk"
                        Write-Host "✓ Renamed .snk file to $SolutionName.snk" -ForegroundColor Green
                    }
                    
                    # Rename dot files (like file.gitignore to .gitignore)
                    Get-ChildItem -Path $targetSolutionPath -Filter "file.*" | ForEach-Object {
                        $newName = $_.Name -replace '^file\.', '.'
                        Rename-Item -Path $_.FullName -NewName $newName -ErrorAction SilentlyContinue
                    }

                    # Rename .snk file
                    $oldCsProjUserPath = Join-Path $targetSolutionPath "SolutionTemplate.csproj.user"
                    $newCsProjUserPath = Join-Path $targetSolutionPath "$SolutionName.csproj.user"
                    if (Test-Path $oldCsProjUserPath) {
                        Rename-Item -Path $oldCsProjUserPath -NewName "$SolutionName.csproj.user"
                        Write-Host "✓ Renamed .csproj.user file to $SolutionName.csproj.user" -ForegroundColor Green
                    }
                    
                    Write-Host "✓ Solution template setup complete!" -ForegroundColor Green
                }
            } catch {
                Write-Host "⚠ Failed to copy SolutionTemplate: $_" -ForegroundColor Yellow
                Write-Host "Solution was created successfully but template copy failed." -ForegroundColor Yellow
            }
        }
        
        return New-OutputObj -successStatus $true -message "Solution created successfully in Dataverse environment" -data @{
            SolutionId = $solutionId
            SolutionName = $SolutionName
            DisplayName = $SolutionName
            PublisherId = $publisherId
            PublisherName = $PublisherName
        }
    } catch {
        return New-OutputObj -successStatus $false -message "Failed to create solution: $($_.Exception.Message)"
    }
    
} catch {
    $errorMessage = $_.Exception.Message
    $innerException = $_.Exception.InnerException
    
    if ($innerException) {
        $errorMessage += " | Inner: $($innerException.Message)"
    }
    
    return New-OutputObj -successStatus $false -message "Error creating solution: $errorMessage"
}
