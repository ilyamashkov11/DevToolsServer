$folderPath = "C:\ppdo\projects"
    
# Check if path exists and get items (files and directories)
if (-not (Test-Path $folderPath)) {
    Write-Error "PPDO projects path does not exist: $folderPath"
    return
}

$items = Get-ChildItem -Path $folderPath -ErrorAction SilentlyContinue

if (-not $items) {
    return @()
}

# Convert to simple hashtables for better serialization
$result = @($items | ForEach-Object {
    @{
        Name = $_.Name
        FullName = $_.FullName
        LastWriteTime = $_.LastWriteTime.ToString("yyyy-MM-dd HH:mm:ss")
        Length = if ($_.PSIsContainer) { 0 } else { $_.Length }
        IsFolder = $_.PSIsContainer
    }
})

# Return as JSON to ensure proper serialization
$result | ConvertTo-Json -Depth 10 -Compress