[CmdletBinding()]
param(
    [string]$ConsolePath = (Join-Path $env:USERPROFILE 'Zomboid\console.txt'),
    [string]$OutputPath = (Join-Path $env:USERPROFILE 'Zomboid\ViewpointRootCauseReport.txt'),
    [string]$JsonPath = '',
    [int]$ProcessId = 0,
    [int]$PollMilliseconds = 1000,
    [int]$ContextBefore = 100,
    [int]$ContextAfter = 35,
    [int]$PostExitFlushMilliseconds = 3000
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Write-Status([string]$Message) { Write-Host "[ViewpointRootCause] $Message" }

function Get-GameProcess {
    if ($ProcessId -gt 0) { return Get-Process -Id $ProcessId -ErrorAction SilentlyContinue }
    foreach ($name in @('ProjectZomboid64', 'ProjectZomboid')) {
        $p = Get-Process -Name $name -ErrorAction SilentlyContinue |
            Sort-Object StartTime -Descending | Select-Object -First 1
        if ($null -ne $p) { return $p }
    }
    return $null
}

function Get-WorkshopOwners([string[]]$Lines) {
    $owners = @{}
    $pattern = '(?i)(?<root>[A-Z]:[\\/].*?steamapps[\\/]workshop[\\/]content[\\/]108600)[\\/](?<id>\d+)'
    foreach ($line in $Lines) {
        foreach ($m in [regex]::Matches($line, $pattern)) {
            $id = $m.Groups['id'].Value
            if ($owners.ContainsKey($id)) { continue }
            $root = $m.Groups['root'].Value -replace '/', '\'
            $folder = Join-Path $root $id
            $names = @()
            if (Test-Path -LiteralPath $folder) {
                $infos = Get-ChildItem -LiteralPath $folder -Filter 'mod.info' -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 20
                foreach ($info in $infos) {
                    $nl = Select-String -LiteralPath $info.FullName -Pattern '^\s*name\s*=' | Select-Object -First 1
                    $il = Select-String -LiteralPath $info.FullName -Pattern '^\s*id\s*=' | Select-Object -First 1
                    $n = if ($nl) { ($nl.Line -split '=', 2)[1].Trim() } else { $info.Directory.Name }
                    $mid = if ($il) { ($il.Line -split '=', 2)[1].Trim() } else { '(no mod id)' }
                    $names += "$n [$mid]"
                }
            }
            $owners[$id] = [pscustomobject]@{
                WorkshopId = $id
                ModInfo = if ($names.Count) { $names -join '; ' } else { '(mod.info not resolved locally)' }
                WorkshopPath = $folder
            }
        }
    }
    return @($owners.Values | Sort-Object WorkshopId)
}

function Add-Evidence {
    param([System.Collections.Generic.List[object]]$Target, [string]$Level, [string]$Kind, [string]$Text, [string]$Meaning)
    $Target.Add([pscustomobject]@{
        Level = $Level
        Kind = $Kind
        Evidence = $Text.Trim()
        Interpretation = $Meaning
    }) | Out-Null
}

Write-Status 'Waiting for Project Zomboid...'
$game = Get-GameProcess
while ($null -eq $game) {
    Start-Sleep -Milliseconds $PollMilliseconds
    $game = Get-GameProcess
}
$watchedId = $game.Id
Write-Status "Attached to $($game.ProcessName), PID $watchedId. Keep this window open until the game exits."
Wait-Process -Id $watchedId -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds $PostExitFlushMilliseconds

if (-not (Test-Path -LiteralPath $ConsolePath -PathType Leaf)) { throw "console.txt not found: $ConsolePath" }
$ConsolePath = (Resolve-Path -LiteralPath $ConsolePath).Path
$lines = [System.IO.File]::ReadAllLines($ConsolePath)
$vpPattern = '(?i)BakedPoses|CharacterRate|ModelCapture|viewpoint\.models'
$exPattern = '(?i)Exception|Error|Caused by:|attempted index|ArrayIndexOutOfBoundsException|IndexOutOfBoundsException'
$hits = New-Object System.Collections.Generic.List[int]
for ($i = 0; $i -lt $lines.Length; $i++) {
    if ($lines[$i] -match $vpPattern -and $lines[$i] -match $exPattern) { $hits.Add($i) }
}
if ($hits.Count -eq 0) {
    for ($i = 0; $i -lt $lines.Length; $i++) { if ($lines[$i] -match $vpPattern) { $hits.Add($i) } }
}

$windows = New-Object System.Collections.Generic.List[object]
foreach ($hit in $hits) {
    $start = [Math]::Max(0, $hit - $ContextBefore)
    $end = [Math]::Min($lines.Length - 1, $hit + $ContextAfter)
    $overlap = $false
    foreach ($w in $windows) {
        if ($start -le $w.End -and $end -ge $w.Start) {
            $w.Start = [Math]::Min($w.Start, $start)
            $w.End = [Math]::Max($w.End, $end)
            $overlap = $true
            break
        }
    }
    if (-not $overlap) { $windows.Add([pscustomobject]@{ Start = $start; End = $end }) | Out-Null }
}
$context = New-Object System.Collections.Generic.List[string]
foreach ($w in $windows) { for ($i = $w.Start; $i -le $w.End; $i++) { $context.Add($lines[$i]) } }
$contextText = $context -join [Environment]::NewLine
$evidence = New-Object System.Collections.Generic.List[object]
$exceptionLine = $null
foreach ($line in $context) {
    if ($line -match 'ArrayIndexOutOfBoundsException|IndexOutOfBoundsException|attempted index') { $exceptionLine = $line.Trim(); break }
}
if ($exceptionLine) { Add-Evidence $evidence 'CONFIRMED' 'Exception' $exceptionLine 'Exception text is directly present in the captured log; it does not identify the data owner.' }
if ($contextText -match 'BakedPoses\.skinned') { Add-Evidence $evidence 'CONFIRMED' 'Viewpoint frame' 'BakedPoses.skinned' 'Call-stack location where the failing operation surfaced.' }
if ($contextText -match 'CharacterRate\.skins') { Add-Evidence $evidence 'CONFIRMED' 'Viewpoint frame' 'CharacterRate.skins' 'Skin-processing path immediately above BakedPoses.' }
if ($contextText -match 'ModelCapture\.(live|capture)') { Add-Evidence $evidence 'CONFIRMED' 'Viewpoint frame' 'ModelCapture' 'Character-model capture path.' }
if ($contextText -match 'Index\s+(?<idx>\d+)\s+out of bounds for length\s+(?<len>\d+)') {
    $idx = [int]$Matches.idx; $len = [int]$Matches.len
    Add-Evidence $evidence 'CONFIRMED' 'Array bounds' "index=$idx; length=$len; valid-index-range=0..$($len - 1)" 'Confirms the overflow boundary, not which mod supplied the data.'
}
if ($contextText -match '(?i)model diag mismatch:\s*(?<diag>.+)') { Add-Evidence $evidence 'CORRELATED' 'Model diagnostic mismatch' $Matches.diag 'Nearby model metadata clue; Entity identity must be matched before causal attribution.' }
if ($contextText -match '(?i)companion captured without a morph token') { Add-Evidence $evidence 'CORRELATED' 'Companion bridge' 'companion captured without a morph token' 'Appearance-pipeline clue only; not proof of causation.' }
foreach ($line in $context) {
    if ($line -match '(?i)Spawning new (Female|Male) Zed') { Add-Evidence $evidence 'CORRELATED' 'Spawn event' $line 'Nearby spawn event; it is not proven to be the entity that crashed.' }
    if ($line -match '(?i)overrid(?:e|es|ing).*\.fbx|\.fbx.*overrid') { Add-Evidence $evidence 'CORRELATED' 'Asset override' $line 'FBX override clue; match its path to the failing model before attribution.' }
    if ($line -match '(?i)Lua\(\(MOD:(?<mod>[^)]+)\)\)') { Add-Evidence $evidence 'TRACE' 'Lua mod frame' $Matches.mod 'A mod appears in a Lua stack label; this does not prove ownership of Java model data.' }
}
$owners = @(Get-WorkshopOwners -Lines $context.ToArray())
foreach ($owner in $owners) { Add-Evidence $evidence 'TRACE' 'Workshop path' "Workshop $($owner.WorkshopId): $($owner.ModInfo)" 'Workshop path in captured context is provenance evidence, not causal proof.' }

$hash = (Get-FileHash -LiteralPath $ConsolePath -Algorithm SHA256).Hash
$result = if ($hits.Count -eq 0) { 'NO_VIEWPOINT_STACK_FOUND' } elseif ($exceptionLine) { 'VIEWPOINT_EXCEPTION_FOUND' } else { 'VIEWPOINT_MARKER_FOUND' }
$report = New-Object System.Collections.Generic.List[string]
$report.Add('=== Viewpoint Root Cause Diagnostic 1.1 ===')
$report.Add("Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz')")
$report.Add("Game PID watched: $watchedId")
$report.Add("Console: $ConsolePath")
$report.Add("Lines scanned: $($lines.Length)")
$report.Add("Console SHA256: $hash")
$report.Add('')
$report.Add("RESULT: $result")
$report.Add('ROOT_CAUSE_STATUS: NOT_CONFIRMED')
$report.Add('A Java stack frame identifies where processing failed, not the mod that supplied the model/skin data.')
$report.Add('')
$report.Add('=== EVIDENCE ===')
if ($evidence.Count -eq 0) { $report.Add('No structured evidence extracted; inspect raw context.') }
foreach ($item in $evidence) {
    $report.Add("[$($item.Level)] $($item.Kind): $($item.Evidence)")
    $report.Add("  Meaning: $($item.Interpretation)")
}
$report.Add('')
$report.Add('=== WORKSHOP PATH OWNERS IN CAPTURED CONTEXT ===')
if ($owners.Count -eq 0) { $report.Add('No explicit Workshop path found in captured context.') }
foreach ($owner in $owners) {
    $report.Add("Workshop ID: $($owner.WorkshopId)")
    $report.Add("Mod info: $($owner.ModInfo)")
    $report.Add("Folder: $($owner.WorkshopPath)")
}
$report.Add('')
$report.Add('=== RAW VIEWPOINT CONTEXT ===')
if ($windows.Count -eq 0) { $report.Add('No Viewpoint context window found.') }
foreach ($w in $windows) {
    $report.Add("--- console lines $($w.Start + 1)-$($w.End + 1) ---")
    for ($i = $w.Start; $i -le $w.End; $i++) { $report.Add($lines[$i]) }
}
$report.Add('')
$report.Add('=== LIMITATIONS ===')
$report.Add('- CONFIRMED means directly present in the log; CORRELATED means nearby but not entity-linked; TRACE means a mod/path label is present.')
$report.Add('- This is log-side analysis. It does not hook the JVM or inspect private Viewpoint Java fields.')
$report.Add('- Exact Entity/model/skin provenance requires Viewpoint to log those fields immediately before the failing array write.')
$report.Add('- No saves, settings, mods, zombie counts, NPCs, ZombieBuddy, or A-Life behavior are modified.')

$parent = Split-Path -Parent $OutputPath
if ($parent -and -not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
$report | Out-File -LiteralPath $OutputPath -Encoding UTF8 -Force
if ([string]::IsNullOrWhiteSpace($JsonPath)) { $JsonPath = [System.IO.Path]::ChangeExtension($OutputPath, '.json') }
$parentJson = Split-Path -Parent $JsonPath
if ($parentJson -and -not (Test-Path -LiteralPath $parentJson)) { New-Item -ItemType Directory -Path $parentJson -Force | Out-Null }
$structured = [pscustomobject]@{
    schema = 'viewpoint-root-cause-diagnostic/1.1'
    generatedAt = (Get-Date).ToString('o')
    gameProcessId = $watchedId
    consolePath = $ConsolePath
    consoleSha256 = $hash
    result = $result
    rootCauseStatus = 'NOT_CONFIRMED'
    evidence = @($evidence)
    workshopOwners = @($owners)
    contextWindows = @($windows | ForEach-Object {
        [pscustomobject]@{ startLine = $_.Start + 1; endLine = $_.End + 1; lines = @($lines[$_.Start..$_.End]) }
    })
}
$structured | ConvertTo-Json -Depth 8 | Out-File -LiteralPath $JsonPath -Encoding UTF8 -Force
Write-Status "Text report: $OutputPath"
Write-Status "JSON report: $JsonPath"
