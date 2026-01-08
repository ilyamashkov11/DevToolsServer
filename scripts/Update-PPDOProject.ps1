Param(
    [Parameter(Mandatory = $true)]
    [string] $ProjectName,
    
    [Parameter(Mandatory = $true)]
    [string] $Updates
)

function New-OutputObj {
    Param (
        [Parameter(Mandatory = $true)]
        [bool] $successStatus,
        
        [Parameter(Mandatory = $true)]
        [string] $message
    )
    
    return @{
        Succeeded = $successStatus
        Message = $message
    }
}

$projectPath = "C:\ppdo\projects\$ProjectName"
$configFilePath = Join-Path $projectPath "$ProjectName.json"

# Check if project exists
if (-not (Test-Path $projectPath)) {
    return (New-OutputObj -successStatus $false -message "Project '$ProjectName' does not exist")
}

# Check if config file exists
if (-not (Test-Path $configFilePath)) {
    return (New-OutputObj -successStatus $false -message "Configuration file not found for project '$ProjectName'")
}

try {
    # Parse the updates JSON
    $updatesObj = $Updates | ConvertFrom-Json
    
    # Read the JSON file
    $projectConfig = Get-Content -Path $configFilePath -Raw -ErrorAction Stop | ConvertFrom-Json
    
    # Update all properties
    foreach ($property in $updatesObj.PSObject.Properties) {
        $propertyName = $property.Name
        $propertyValue = $property.Value
        
        Write-Host "Updating $propertyName to '$propertyValue'"
        $projectConfig.$propertyName = $propertyValue
    }
    
    # Write back to file
    $projectConfig | ConvertTo-Json -Depth 10 | Set-Content -Path $configFilePath -ErrorAction Stop
    
    Write-Host "Successfully updated all properties for project '$ProjectName'"
    
    return (New-OutputObj -successStatus $true -message "Successfully updated all settings")
    
} catch {
    Write-Error "Failed to update project configuration: $($_.Exception.Message)"
    return (New-OutputObj -successStatus $false -message "Error: $($_.Exception.Message)")
}
