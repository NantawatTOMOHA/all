[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [string]$LogPath,
    [string]$WorkshopRoot = "D:\steam\steamapps\workshop\content\108600",
    [string]$LocalModsRoot = "$env:USERPROFILE\Zomboid\mods",
    [string]$OutputPath = "$env:USERPROFILE\Desktop\PZ_ModFaultFinder_Report.txt",
    [int]$ContextLines = 24
)

$ErrorActionPreference = "Stop"
if (-not (Test-Path -LiteralPath $LogPath)) { throw "Log file not found: $LogPath" }

function Read-ModInfoIndex {
    param([string[]]$Roots)
    $index = @{}
    foreach ($root in $Roots) {
        if (-not (Test-Path -LiteralPath $root)) { continue }
        Get-ChildItem -LiteralPath $root -Filter "mod.info" -File -Recurse -ErrorAction SilentlyContinue | ForEach-Object {
            $raw = Get-Content -LiteralPath $_.FullName -Raw -ErrorAction SilentlyContinue
            if (-not $raw) { return }
            $idMatch = [regex]::Match($raw, '(?im)^\s*id\s*=\s*(.+?)\s*$')
            $nameMatch = [regex]::Match($raw, '(?im)^\s*name\s*=\s*(.+?)\s*$')
            $id = if ($idMatch.Success) { $idMatch.Groups[1].Value.Trim() } else { "" }
            $name = if ($nameMatch.Success) { $nameMatch.Groups[1].Value.Trim() } else { "" }
            if (-not $id -and -not $name) { return }
            $workshopId = ""
            $relative = $_.FullName.Substring($root.TrimEnd('\').Length).TrimStart('\')
            if ($relative -match '^([0-9]{6,})\\') { $workshopId = $Matches[1] }
            $key = if ($id) { $id } elseif ($name) { $name } else { $_.Directory.Name }
            $entry = [pscustomobject]@{ Id=$id; Name=$name; WorkshopId=$workshopId; ModInfo=$_.FullName }
            $index[$key] = $entry
            if ($name -and -not $index.ContainsKey($name)) { $index[$name] = $entry }
        }
    }
    return $index
}

function Get-ModMarkers {
    param([string]$Text)
    $found = [System.Collections.Generic.List[string]]::new()
    foreach ($m in [regex]::Matches($Text, '(?i)\(MOD:\s*([^\)]+)\)')) {
        $value = $m.Groups[1].Value.Trim()
        if ($value -and -not $found.Contains($value)) { $found.Add($value) }
    }
    return @($found)
}

function Get-SourceLocations {
    param([string]$Text)
    $found = [System.Collections.Generic.List[string]]::new()
    foreach ($m in [regex]::Matches($Text, '(?i)([^\s\(\)]+\.lua):(\d+)')) {
        $value = "$($m.Groups[1].Value):$($m.Groups[2].Value)"
        if (-not $found.Contains($value)) { $found.Add($value) }
    }
    return @($found)
}

$lines = Get-Content -LiteralPath $LogPath
$modIndex = Read-ModInfoIndex -Roots @($WorkshopRoot, $LocalModsRoot)
$anchors = [System.Collections.Generic.List[int]]::new()
for ($i=0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match '(?i)\bERROR\s*:|Exception:|Exception in thread|stack traceback:|attempt to (index|call|perform)|Lua.*error') { $anchors.Add($i) }
}

$dispatcherNames = @('ChadOptimizer','LuaDebugger','ModFaultFinder')
$records = @()
$seen = @{}
foreach ($anchor in $anchors) {
    $start = [Math]::Max(0, $anchor - 2)
    $end = [Math]::Min($lines.Count - 1, $anchor + $ContextLines)
    $block = ($lines[$start..$end] -join "`n")
    $markers = @(Get-ModMarkers -Text $block)
    $locations = @(Get-SourceLocations -Text $block)
    $primary = $null
    foreach ($candidate in $markers) {
        $isDispatcher = $false
        foreach ($dispatcher in $dispatcherNames) { if ($candidate -like "*$dispatcher*") { $isDispatcher = $true; break } }
        if (-not $isDispatcher) { $primary = $candidate; break }
    }

    $classification = "UNATTRIBUTED"
    $modId = ""; $workshopId = ""; $modInfoPath = ""
    if ($primary) {
        $classification = "MOD_FRAME_FOUND"
        if ($modIndex.ContainsKey($primary)) {
            $entry = $modIndex[$primary]
            $modId = $entry.Id; $workshopId = $entry.WorkshopId; $modInfoPath = $entry.ModInfo
        } else { $classification = "MOD_FRAME_FOUND_BUT_NOT_IN_INSTALLED_INDEX" }
    } elseif ($markers.Count -gt 0) {
        $classification = "DISPATCHER_ONLY_NO_ORIGIN_FRAME"
    } elseif ($block -match '(?i)MapCollisionData|LotHeader|getZombieIntensityForChunk') {
        $classification = "JAVA_MAP_COLLISION_NO_LUA_OWNER_IN_STACK"
    }

    $messageLine = $lines[$anchor].Trim()
    $signature = "$classification|$primary|$messageLine|$($locations -join ',')"
    if ($seen.ContainsKey($signature)) { $seen[$signature].Count++; continue }

    $dispatchers = @($markers | Where-Object {
        $candidate = $_; $matched = $false
        foreach ($dispatcher in $dispatcherNames) { if ($candidate -like "*$dispatcher*") { $matched = $true } }
        $matched
    }) -join ", "

    $record = [pscustomobject]@{
        Count=1; Classification=$classification
        SuspectedMod=$(if ($primary) { $primary } else { "ไม่สามารถระบุจาก stack trace นี้" })
        ModId=$modId; WorkshopId=$workshopId; ModInfo=$modInfoPath
        SourceLocations=($locations -join "; "); DispatcherFrames=$dispatchers
        FirstErrorLine=($anchor + 1); Evidence=$block
    }
    $seen[$signature] = $record
    $records += $record
}

$report = [System.Collections.Generic.List[string]]::new()
$report.Add("PROJECT ZOMBOID MOD FAULT FINDER")
$report.Add("Log: $LogPath")
$report.Add("Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
$report.Add("Installed mod.info entries indexed: $($modIndex.Count)")
$report.Add("Error anchors found: $($anchors.Count)")
$report.Add("")
$report.Add("A mod is named as the source only when its explicit MOD frame appears in the captured stack. Dispatcher/wrapper frames are listed separately. Missing ownership is reported as UNATTRIBUTED, not guessed.")
$report.Add("")
foreach ($r in ($records | Sort-Object Count -Descending)) {
    $report.Add("============================================================")
    $report.Add("CLASSIFICATION: $($r.Classification)")
    $report.Add("SUSPECT MOD: $($r.SuspectedMod)")
    if ($r.ModId) { $report.Add("MOD ID: $($r.ModId)") }
    if ($r.WorkshopId) { $report.Add("WORKSHOP ID: $($r.WorkshopId)") }
    if ($r.ModInfo) { $report.Add("MOD.INFO: $($r.ModInfo)") }
    $report.Add("REPEATS: $($r.Count)")
    $report.Add("LOG LINE: $($r.FirstErrorLine)")
    if ($r.SourceLocations) { $report.Add("SOURCE: $($r.SourceLocations)") }
    if ($r.DispatcherFrames) { $report.Add("DISPATCHER (not automatically blamed): $($r.DispatcherFrames)") }
    $report.Add("EVIDENCE:")
    $report.Add($r.Evidence)
    $report.Add("")
}
if ($records.Count -eq 0) { $report.Add("No recognizable error anchors were found in this log.") }
$report | Set-Content -LiteralPath $OutputPath -Encoding UTF8
Write-Host "Report written: $OutputPath"
Write-Host "Unique error groups: $($records.Count)"
