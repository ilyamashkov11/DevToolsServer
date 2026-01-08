Param(
    [Parameter(Mandatory = $true)]
    [string]$ProjectName
)

$projectsPath = "C:\ppdo\projects"
$projectPath = Join-Path $projectsPath $ProjectName
$projectConfigPath = Join-Path $projectPath "$ProjectName.json"

try {
    # Check if project exists
    if (-not (Test-Path $projectConfigPath)) {
        Write-Output "Project configuration not found at $projectConfigPath"
        return @()
    }
    
    # Read project JSON
    $projectConfig = Get-Content $projectConfigPath -Raw | ConvertFrom-Json
    
    # Check if DataverseSolutions exists and has entries
    if ($null -eq $projectConfig.DataverseSolutions -or $projectConfig.DataverseSolutions.Count -eq 0) {
        Write-Output "No solutions found in project"
        return @()
    }
    
    # Return the solutions array with all available data
    $solutions = @()
    foreach ($sol in $projectConfig.DataverseSolutions) {
        $solutions += [PSCustomObject]@{
            ID = $sol.ID
            SolutionId = $sol.SolutionId
            SolutionName = $sol.SolutionName
            DisplayName = $sol.DisplayName
            Description = $sol.Description
            Version = $sol.Version
            PublisherId = $sol.PublisherId
            PublisherName = $sol.PublisherName
            PublisherDisplayName = $sol.PublisherDisplayName
            PublisherPrefix = $sol.PublisherPrefix
            CreatedOn = $sol.CreatedOn
            ModifiedOn = $sol.ModifiedOn
            LastExportDate = $sol.LastExportDate
        }
    }
    
    return $solutions
    
} catch {
    Write-Output "Error reading project configuration: $($_.Exception.Message)"
    return @()
} 