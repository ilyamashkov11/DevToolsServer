Param(
    [Parameter(Mandatory = $true)]
    [string]$SolutionName,
    
    [Parameter(Mandatory = $true)]
    [string]$EnvironmentUrl,
    
    [Parameter(Mandatory = $true)]
    [string]$TenantId,

    [Parameter(Mandatory = $true)]
    [string]$AppId,

    [Parameter(Mandatory = $true)]
    [string]$ClientSecret,

    [Parameter(Mandatory = $true)]
    [string]$ProjectName,

    [Parameter(Mandatory = $false)]
    [ValidateSet("Both", "Managed", "Unmanaged")]
    [string]$PackageType = "Both",

    [Parameter(Mandatory = $false)]
    [bool]$ProcessCanvasApps = $true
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

$projectsPath = "C:\ppdo\projects"
$projectPath = Join-Path $projectsPath $ProjectName
$solutionPath = Join-Path $projectPath $SolutionName

# Set progress tracking
Set-PSUCache -Key "ExportProgress_$SolutionName" -Value 5
Set-PSUCache -Key "ExportStatus_$SolutionName" -Value "Starting solution export..."

try {
    Write-Output "Exporting Dataverse solution '$SolutionName' from $EnvironmentUrl..."
    
    # Validate project exists
    if (-not (Test-Path $projectPath)) {
        return New-OutputObj -successStatus $false -message "Project '$ProjectName' not found at $projectPath"
    }
    
    Set-PSUCache -Key "ExportProgress_$SolutionName" -Value 10
    Set-PSUCache -Key "ExportStatus_$SolutionName" -Value "Checking PAC CLI..."
    
    # Check if pac CLI is available
    $pacCheck = Get-Command pac -ErrorAction SilentlyContinue
    if (-not $pacCheck) {
        return New-OutputObj -successStatus $false -message "Power Platform CLI (pac) is not installed or not in PATH"
    }
    
    Set-PSUCache -Key "ExportProgress_$SolutionName" -Value 15
    Set-PSUCache -Key "ExportStatus_$SolutionName" -Value "Authenticating with PAC CLI..."
    
    # Delete existing auth profile and create new one for this export
    $null = pac auth delete --name psu-export 2>&1
    
    # Create PAC auth with service principal
    $authResult = pac auth create `
        --applicationId $AppId `
        --clientSecret "$ClientSecret" `
        --environment $EnvironmentUrl `
        --tenant $TenantId `
        --name psu-export 2>&1 | Out-String
    
    if ($LASTEXITCODE -ne 0) {
        return New-OutputObj -successStatus $false -message "Failed to authenticate with PAC CLI: $authResult"
    }
    
    Write-Output "PAC CLI authenticated successfully"
    
    Set-PSUCache -Key "ExportProgress_$SolutionName" -Value 25
    Set-PSUCache -Key "ExportStatus_$SolutionName" -Value "Connecting to Dataverse..."
    
    # Import Xrm module for solution validation
    try {
        Import-Module Microsoft.Xrm.Data.PowerShell -Force -ErrorAction SilentlyContinue
    } catch {
        Write-Output "Warning: Could not load Microsoft.Xrm.Data.PowerShell module. Skipping solution validation."
    }
    
    # Connect to validate solution exists
    $solutionExists = $true
    try {
        $connectionString = "AuthType=ClientSecret;Url=$EnvironmentUrl;ClientId=$AppId;ClientSecret='$ClientSecret'"
        $conn = Connect-CrmOnline -ConnectionString $connectionString -ConnectionTimeoutInSeconds 600
        
        if ($conn.IsReady) {
            Write-Output "Connected to Dataverse for validation"
            
            # Check solution exists and get publisher prefix
            $solutionFetch = @"
<fetch>
  <entity name='solution'>
    <attribute name='solutionid'/>
    <attribute name='uniquename'/>
    <attribute name='friendlyname'/>
    <attribute name='version'/>
    <attribute name='description'/>
    <attribute name='publisherid'/>
    <attribute name='createdon'/>
    <attribute name='modifiedon'/>
    <link-entity name='publisher' from='publisherid' to='publisherid' alias='pub'>
      <attribute name='publisherid'/>
      <attribute name='customizationprefix'/>
      <attribute name='uniquename'/>
      <attribute name='friendlyname'/>
    </link-entity>
    <filter>
      <condition attribute='uniquename' operator='eq' value='$SolutionName'/>
    </filter>
  </entity>
</fetch>
"@
            $solutionResult = Get-CrmRecordsByFetch -conn $conn -Fetch $solutionFetch
            
            if ($solutionResult.CrmRecords.Count -eq 0) {
                return New-OutputObj -successStatus $false -message "Solution '$SolutionName' not found in environment $EnvironmentUrl"
            }
            
            $solution = $solutionResult.CrmRecords[0]
            $solutionId = $solution.solutionid
            $solutionVersion = $solution.version
            $solutionFriendlyName = $solution.friendlyname
            $solutionDescription = $solution.description
            $solutionCreatedOn = $solution.createdon
            $solutionModifiedOn = $solution.modifiedon
            $publisherPrefix = $solution.'pub.customizationprefix'
            $publisherId = $solution.'pub.publisherid'
            $publisherUniqueName = $solution.'pub.uniquename'
            $publisherFriendlyName = $solution.'pub.friendlyname'
            Write-Output "Found solution: $solutionFriendlyName (v$solutionVersion) - Publisher: $publisherFriendlyName ($publisherPrefix)"
        }
    } catch {
        Write-Output "Warning: Could not validate solution exists. Proceeding with export anyway."
    }
    
    Set-PSUCache -Key "ExportProgress_$SolutionName" -Value 35
    Set-PSUCache -Key "ExportStatus_$SolutionName" -Value "Preparing export directories..."
    
    # Determine if this is a sync or clone operation
    $cdsProjPath = Join-Path $solutionPath "$SolutionName.cdsproj"
    $isSync = Test-Path $cdsProjPath
    
    # Temp folder for clone operation
    $tempPath = Join-Path $env:TEMP "psu-export-$SolutionName"
    
    # Clean up any previous temp folder
    if (Test-Path $tempPath) {
        Remove-Item $tempPath -Recurse -Force -ErrorAction SilentlyContinue
    }
    
    Set-PSUCache -Key "ExportProgress_$SolutionName" -Value 45
    
    if ($isSync) {
        # Solution already cloned - perform sync
        Set-PSUCache -Key "ExportStatus_$SolutionName" -Value "Syncing existing solution..."
        Write-Output "Solution project found. Performing sync..."
        
        Push-Location $solutionPath
        try {
            $processCanvasArg = if ($ProcessCanvasApps) { "--processCanvasApps true" } else { "" }
            $syncResult = pac solution sync $processCanvasArg --packagetype $PackageType --async 2>&1 | Out-String
            
            if ($LASTEXITCODE -ne 0) {
                Pop-Location
                return New-OutputObj -successStatus $false -message "Failed to sync solution: $syncResult"
            }
            
            Write-Output "Solution synced successfully"
        }
        finally {
            Pop-Location
        }
    }
    else {
        # First time - set up project structure from SolutionTemplate, then clone
        Set-PSUCache -Key "ExportStatus_$SolutionName" -Value "Setting up solution project structure..."
        Write-Output "First time export - setting up project structure from SolutionTemplate..."
        
        # Path to SolutionTemplate
        $templatePath = "C:\ppdo-template\SolutionTemplate"
        
        if (-not (Test-Path $templatePath)) {
            return New-OutputObj -successStatus $false -message "SolutionTemplate not found at $templatePath"
        }
        
        # Create solution folder first if it doesn't exist
        if (-not (Test-Path $solutionPath)) {
            New-Item -ItemType Directory -Path $solutionPath -Force | Out-Null
            Write-Output "Created solution folder: $solutionPath"
        }
        
        # Copy SolutionTemplate to solution folder (excluding node_modules, etc.)
        Write-Output "Copying Solution Template to $SolutionName project..."
        
        # Clean up any build artifacts in template before copying
        $excludeFolders = @("node_modules", ".awcache", "bin", "dist", "obj")
        foreach ($folder in $excludeFolders) {
            $excludePath = Join-Path $templatePath $folder
            if (Test-Path $excludePath) {
                Remove-Item $excludePath -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
        
        # Copy template to solution path using robocopy for better handling (or Copy-Item with Container)
        Copy-Item -Path "$templatePath\*" -Destination $solutionPath -Recurse -Force -ErrorAction SilentlyContinue
        
        Set-PSUCache -Key "ExportProgress_$SolutionName" -Value 40
        Set-PSUCache -Key "ExportStatus_$SolutionName" -Value "Configuring solution files..."
        
        # Update config files with solution-specific values
        Write-Output "Setting Configurations in Source Code..."
        
        # Update Scripts/config.json
        $configJsonPath = Join-Path $solutionPath "Scripts\config.json"
        if (Test-Path $configJsonPath) {
            Write-Output "Updating config.json..."
            $configContent = Get-Content -Path $configJsonPath -Raw
            $configContent = $configContent -replace "https://AddServer.crm6.dynamics.com", $EnvironmentUrl
            $configContent = $configContent -replace "AddName", $SolutionName
            Set-Content -Path $configJsonPath -Value $configContent
        }
        
        # Update package.json
        $packageJsonPath = Join-Path $solutionPath "package.json"
        if (Test-Path $packageJsonPath) {
            Write-Output "Updating package.json..."
            $packageContent = Get-Content -Path $packageJsonPath -Raw
            $packageContent = $packageContent -replace "solutiontemplate", $SolutionName.ToLower()
            Set-Content -Path $packageJsonPath -Value $packageContent
        }
        
        # Update spkl/spkl.json
        $spklJsonPath = Join-Path $solutionPath "spkl\spkl.json"
        if (Test-Path $spklJsonPath) {
            Write-Output "Updating spkl.json..."
            $spklContent = Get-Content -Path $spklJsonPath -Raw
            $spklContent = $spklContent -replace "AddName", $SolutionName
            if ($publisherPrefix) {
                $spklContent = $spklContent -replace '"prefix"', "`"$($publisherPrefix.ToLower())`""
            }
            Set-Content -Path $spklJsonPath -Value $spklContent
        }
        
        # Update webpack.common.js
        $webpackPath = Join-Path $solutionPath "webpack.common.js"
        if (Test-Path $webpackPath) {
            Write-Output "Updating webpack.common.js..."
            $webpackContent = Get-Content -Path $webpackPath -Raw
            $webpackContent = $webpackContent -replace "AddName", $SolutionName.ToLower()
            Set-Content -Path $webpackPath -Value $webpackContent
        }
        
        # Update XrmContext.exe.config
        $xrmContextConfigPath = Join-Path $solutionPath "XrmContext\XrmContext.exe.config"
        if (Test-Path $xrmContextConfigPath) {
            Write-Output "Updating XrmContext.exe.config..."
            $xrmContextContent = Get-Content -Path $xrmContextConfigPath -Raw
            $xrmContextContent = $xrmContextContent -replace "AddName", $SolutionName
            Set-Content -Path $xrmContextConfigPath -Value $xrmContextContent
        }
        
        # Update XrmDefinitelyTyped.exe.config
        $xrmTypedConfigPath = Join-Path $solutionPath "XrmDefinitelyTyped\XrmDefinitelyTyped.exe.config"
        if (Test-Path $xrmTypedConfigPath) {
            Write-Output "Updating XrmDefinitelyTyped.exe.config..."
            $xrmTypedContent = Get-Content -Path $xrmTypedConfigPath -Raw
            $xrmTypedContent = $xrmTypedContent -replace "AddName", $SolutionName
            Set-Content -Path $xrmTypedConfigPath -Value $xrmTypedContent
        }
        
        # Rename files
        Write-Output "Renaming SolutionTemplate.csproj to $SolutionName.csproj..."
        $oldCsprojPath = Join-Path $solutionPath "SolutionTemplate.csproj"
        $newCsprojPath = Join-Path $solutionPath "$SolutionName.csproj"
        if (Test-Path $oldCsprojPath) {
            Rename-Item -Path $oldCsprojPath -NewName "$SolutionName.csproj"
        }
        
        Write-Output "Renaming dot files..."
        $dotFiles = @("file.gitignore", "file.eslintrc.json", "file.prettierrc.json")
        foreach ($dotFile in $dotFiles) {
            $oldDotPath = Join-Path $solutionPath $dotFile
            if (Test-Path $oldDotPath) {
                $newDotName = $dotFile -replace "^file\.", "."
                Rename-Item -Path $oldDotPath -NewName $newDotName -ErrorAction SilentlyContinue
            }
        }
        
        Write-Output "Renaming SolutionTemplate.snk to $SolutionName.snk..."
        $oldSnkPath = Join-Path $solutionPath "SolutionTemplate.snk"
        if (Test-Path $oldSnkPath) {
            Rename-Item -Path $oldSnkPath -NewName "$SolutionName.snk"
        }
        
        # Update .csproj content and generate new unique ProjectGuid
        if (Test-Path $newCsprojPath) {
            Write-Output "Updating $SolutionName.csproj content..."
            $csprojContent = Get-Content -Path $newCsprojPath -Raw
            $csprojContent = $csprojContent -replace "FeatureTemplate", $SolutionName
            $csprojContent = $csprojContent -replace "SolutionTemplate", $SolutionName
            
            # Generate a new unique ProjectGuid to avoid duplicates in .sln
            $newGuid = [guid]::NewGuid().ToString().ToUpper()
            $csprojContent = $csprojContent -replace '<ProjectGuid>\{[a-fA-F0-9\-]+\}</ProjectGuid>', "<ProjectGuid>{$newGuid}</ProjectGuid>"
            
            Set-Content -Path $newCsprojPath -Value $csprojContent
            Write-Output "Generated new ProjectGuid: {$newGuid}"
        }
        
        # Update sample plugin namespace
        $samplePluginPath = Join-Path $solutionPath "Plugins\Users\SamplePlugin.cs"
        if (Test-Path $samplePluginPath) {
            Write-Output "Updating Sample Plugin namespace..."
            $pluginContent = Get-Content -Path $samplePluginPath -Raw
            $pluginContent = $pluginContent -replace "AddName", $SolutionName
            Set-Content -Path $samplePluginPath -Value $pluginContent
        }
        
        # Add solution to deployPackages.json
        $deployPackagesPath = Join-Path $projectPath "deployPackages.json"
        if (Test-Path $deployPackagesPath) {
            Write-Output "Adding solution to deployPackages.json..."
            try {
                $packagesToDeploy = Get-Content $deployPackagesPath -Raw | ConvertFrom-Json
                $flowJSON = @{ ActivateFlows = "true"; OverrideFile = ""; FailonError = "false" }
                $deployTo = @()
                
                $newPackage = [ordered]@{
                    SolutionName = $SolutionName
                    DeploymentSteps = ""
                    DeployTo = $deployTo
                }
                
                if ($packagesToDeploy -is [array]) {
                    $packagesToDeploy = @($packagesToDeploy) + @($newPackage)
                } else {
                    $packagesToDeploy = @($newPackage)
                }
                
                $packagesToDeploy | ConvertTo-Json -Depth 4 | Set-Content $deployPackagesPath
            } catch {
                Write-Output "Warning: Could not update deployPackages.json: $($_.Exception.Message)"
            }
        }
        
        # Add to .sln file (only if not already present)
        $slnFiles = Get-ChildItem -Path $projectPath -Filter "*.sln" -ErrorAction SilentlyContinue
        if ($slnFiles) {
            $slnPath = $slnFiles[0].FullName
            $slnContent = Get-Content $slnPath -Raw
            
            # Check if project is already in the solution
            if ($slnContent -notmatch [regex]::Escape("$SolutionName.csproj")) {
                Write-Output "Adding $SolutionName project to solution file..."
                Push-Location $projectPath
                try {
                    $dotnetResult = & dotnet sln $slnPath add "$SolutionName\$SolutionName.csproj" 2>&1 | Out-String
                    Write-Output $dotnetResult
                } catch {
                    Write-Output "Warning: Could not add project to solution: $($_.Exception.Message)"
                }
                Pop-Location
            } else {
                Write-Output "Project $SolutionName already exists in solution file, skipping..."
            }
        }
        
        Set-PSUCache -Key "ExportProgress_$SolutionName" -Value 50
        Set-PSUCache -Key "ExportStatus_$SolutionName" -Value "Cloning solution from Dataverse..."
        Write-Output "Cloning solution from Dataverse..."
        
        Write-Output "Running: pac solution clone -n $SolutionName --processCanvasApps --outputDirectory `"$tempPath`" --packagetype $PackageType --async"
        
        # Run pac solution clone with proper argument handling
        if ($ProcessCanvasApps) {
            $cloneResult = & pac solution clone -n $SolutionName --processCanvasApps --outputDirectory "$tempPath" --packagetype $PackageType --async 2>&1 | Out-String
        } else {
            $cloneResult = & pac solution clone -n $SolutionName --outputDirectory "$tempPath" --packagetype $PackageType --async 2>&1 | Out-String
        }
        
        Write-Output "Clone result: $cloneResult"
        Write-Output "Exit code: $LASTEXITCODE"
        
        # Check for error in output since exit code may not be reliable
        if ($cloneResult -match "Error:" -or $cloneResult -match "failed") {
            return New-OutputObj -successStatus $false -message "Failed to clone solution: $cloneResult"
        }
        
        Write-Output "Solution cloned to temp folder"
        
        Set-PSUCache -Key "ExportProgress_$SolutionName" -Value 70
        Set-PSUCache -Key "ExportStatus_$SolutionName" -Value "Copying solution to project folder..."
        
        # Debug: List what was actually created in the temp folder
        Write-Output "Contents of temp folder ($tempPath):"
        if (Test-Path $tempPath) {
            Get-ChildItem -Path $tempPath -Recurse -Depth 2 | ForEach-Object {
                Write-Output "  $($_.FullName)"
            }
        } else {
            Write-Output "  Temp folder does not exist!"
        }
        
        # PAC clone creates the solution folder inside outputDirectory
        # Could be: $tempPath/$SolutionName or just $tempPath with contents directly
        $clonedSolutionPath = Join-Path $tempPath $SolutionName
        
        # Check if solution is in subfolder or directly in temp path
        if (-not (Test-Path $clonedSolutionPath)) {
            # Check if the .cdsproj is directly in temp folder (no subfolder)
            $directCdsproj = Join-Path $tempPath "$SolutionName.cdsproj"
            if (Test-Path $directCdsproj) {
                Write-Output "Solution files are directly in temp folder (no subfolder)"
                $clonedSolutionPath = $tempPath
            } else {
                # List what's actually there for debugging
                Write-Output "Expected folder not found. Looking for alternatives..."
                $folders = Get-ChildItem -Path $tempPath -Directory -ErrorAction SilentlyContinue
                if ($folders) {
                    Write-Output "Found folders: $($folders.Name -join ', ')"
                    # Use the first folder found (likely the solution)
                    $clonedSolutionPath = $folders[0].FullName
                    Write-Output "Using: $clonedSolutionPath"
                }
            }
        }
        
        # Remove any generated .gitignore from clone (we already have our own from template)
        $clonedGitIgnore = Join-Path $clonedSolutionPath ".gitignore"
        if (Test-Path $clonedGitIgnore) {
            Remove-Item $clonedGitIgnore -Force -ErrorAction SilentlyContinue
        }
        
        # Copy cloned solution files to project folder (merge with template structure)
        if (Test-Path $clonedSolutionPath) {
            # Copy contents (not the folder itself, to merge with existing template)
            Copy-Item -Path "$clonedSolutionPath\*" -Destination $solutionPath -Recurse -Force
            Write-Output "Solution files merged into $solutionPath"
        }
        else {
            return New-OutputObj -successStatus $false -message "Clone succeeded but solution folder not found at expected location. Temp path: $tempPath"
        }
        
        # Clean up temp folder
        Remove-Item $tempPath -Recurse -Force -ErrorAction SilentlyContinue
    }
    
    Set-PSUCache -Key "ExportProgress_$SolutionName" -Value 85
    Set-PSUCache -Key "ExportStatus_$SolutionName" -Value "Updating project configuration..."
    
    # Update project JSON with solution entry and export info
    $projectConfigPath = Join-Path $projectPath "$ProjectName.json"
    if (Test-Path $projectConfigPath) {
        try {
            $projectConfig = Get-Content $projectConfigPath -Raw | ConvertFrom-Json
            
            # Initialize DataverseSolutions array if it doesn't exist or is null
            if ($null -eq $projectConfig.DataverseSolutions) {
                $projectConfig | Add-Member -NotePropertyName "DataverseSolutions" -NotePropertyValue @() -Force
            }
            
            # Find existing solution entry
            $solutionEntry = $projectConfig.DataverseSolutions | Where-Object { $_.SolutionName -eq $SolutionName }
            
            if ($solutionEntry) {
                # Update existing entry with all available data
                $solutionEntry | Add-Member -NotePropertyName "SolutionId" -NotePropertyValue $solutionId -Force
                $solutionEntry | Add-Member -NotePropertyName "DisplayName" -NotePropertyValue $solutionFriendlyName -Force
                $solutionEntry | Add-Member -NotePropertyName "Version" -NotePropertyValue $solutionVersion -Force
                $solutionEntry | Add-Member -NotePropertyName "Description" -NotePropertyValue $solutionDescription -Force
                $solutionEntry | Add-Member -NotePropertyName "PublisherId" -NotePropertyValue $publisherId -Force
                $solutionEntry | Add-Member -NotePropertyName "PublisherName" -NotePropertyValue $publisherUniqueName -Force
                $solutionEntry | Add-Member -NotePropertyName "PublisherDisplayName" -NotePropertyValue $publisherFriendlyName -Force
                $solutionEntry | Add-Member -NotePropertyName "PublisherPrefix" -NotePropertyValue $publisherPrefix -Force
                $solutionEntry | Add-Member -NotePropertyName "CreatedOn" -NotePropertyValue $solutionCreatedOn -Force
                $solutionEntry | Add-Member -NotePropertyName "ModifiedOn" -NotePropertyValue $solutionModifiedOn -Force
                $solutionEntry | Add-Member -NotePropertyName "LastExportDate" -NotePropertyValue (Get-Date -Format "yyyy-MM-dd HH:mm:ss") -Force
                Write-Output "Updated existing solution entry in project configuration"
            } else {
                # Add new solution entry with all available data
                $newSolutionEntry = [ordered]@{
                    ID = $projectConfig.DataverseSolutions.Count
                    SolutionId = $solutionId
                    SolutionName = $SolutionName
                    DisplayName = $solutionFriendlyName
                    Description = $solutionDescription
                    Version = $solutionVersion
                    PublisherId = $publisherId
                    PublisherName = $publisherUniqueName
                    PublisherDisplayName = $publisherFriendlyName
                    PublisherPrefix = $publisherPrefix
                    CreatedOn = $solutionCreatedOn
                    ModifiedOn = $solutionModifiedOn
                    LastExportDate = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
                }
                
                # Convert to ArrayList for easier manipulation
                $solutionsList = [System.Collections.ArrayList]@($projectConfig.DataverseSolutions)
                $solutionsList.Add($newSolutionEntry) | Out-Null
                $projectConfig.DataverseSolutions = $solutionsList.ToArray()
                
                Write-Output "Added new solution entry to project configuration"
            }
            
            $projectConfig | ConvertTo-Json -Depth 10 | Set-Content $projectConfigPath
            Write-Output "Project configuration saved"
        }
        catch {
            Write-Output "Warning: Could not update project configuration: $($_.Exception.Message)"
        }
    }
    
    Set-PSUCache -Key "ExportProgress_$SolutionName" -Value 95
    Set-PSUCache -Key "ExportStatus_$SolutionName" -Value "Cleaning up..."
    
    # Clean up PAC auth
    $null = pac auth delete --name psu-export 2>&1
    
    Set-PSUCache -Key "ExportProgress_$SolutionName" -Value 100
    Set-PSUCache -Key "ExportStatus_$SolutionName" -Value "Export completed successfully!"
    
    $exportType = if ($isSync) { "synced" } else { "cloned" }
    
    return New-OutputObj -successStatus $true -message "Solution '$SolutionName' $exportType successfully to $solutionPath" -data @{
        SolutionName = $SolutionName
        SolutionPath = $solutionPath
        ExportType = $exportType
        Version = $solutionVersion
        ExportDate = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
    }
    
}
catch {
    # Clean up PAC auth on error
    $null = pac auth delete --name psu-export 2>&1
    
    Set-PSUCache -Key "ExportProgress_$SolutionName" -Value 0
    Set-PSUCache -Key "ExportStatus_$SolutionName" -Value "Export failed: $($_.Exception.Message)"
    
    return New-OutputObj -successStatus $false -message "Failed to export solution: $($_.Exception.Message)"
}
