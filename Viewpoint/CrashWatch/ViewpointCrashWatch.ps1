[CmdletBinding()]
param(
    [string]$ConsolePath = (Join-Path $env:USERPROFILE 'Zomboid\console.txt'),
    [string]$OutputPath = (Join-Path $env:USERPROFILE 'Zomboid\ViewpointCrashReport.txt'),
    [int]$ProcessId = 0,
    [int]$PollMilliseconds = 1000,
    [int]$ContextLines = 40,
    [int]$PostExitFlushMilliseconds = 2500
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Write-Status([string]$Message) { Write-Host "[ViewpointCrashWatch] $Message" }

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
    $pathPattern = '(?i)(?<root>[A-Z]:[\\/].*?steamapps[\\/]workshop[\\/]content[\\/]108600)[\\/](?<id>\d+)'
    foreach ($line in $Lines) {
        foreach ($match in [regex]::Matches($line, $pathPattern)) {
            $id = $match.Groups['id'].Value
            $root = $match.Groups['root'].Value -replace '/', '\'
            $modRoot = Join-Path $root $id
            if (-not $owners.ContainsKey($id)) {
                $names = @()
                if (Test-Path -LiteralPath $modRoot) {
                    $infoFiles = Get-ChildItem -LiteralPath $modRoot -Filter 'mod.info' -File -Recurse -ErrorAction SilentlyContinue |
                        Select-Object -First 12
                    foreach ($info in $infoFiles) {
                        $nameLine = Select-String -LiteralPath $info.FullName -Pattern '^\s*name\s*=' | Select-Object -First 1
                        $idLine = Select-String -LiteralPath $info.FullName -Pattern '^\s*id\s*=' | Select-Object -First 1
                        $modName = if ($nameLine) { ($nameLine.Line -split '=', 2)[1].Trim() } else { $info.Directory.Name }
                        $modId = if ($idLine) { ($idLine.Line -split '=', 2)[1].Trim() } else { '(no mod id)' }
                        $names += "$modName [$modId]"
                    }
                }
                $owners[$id] = [pscustomobject]@{
                    WorkshopId = $id
                    ModInfo = if ($names.Count) { $names -join '; ' } else { '(mod.info not resolved on this PC)' }
                    WorkshopPath = $modRoot
                }
            }
        }
    }
    return @($owners.Values | Sort-Object WorkshopId)
}

Write-Status 'Waiting for Project Zomboid process...'
$game = Get-GameProcess
while ($null -eq $game) {
    Start-Sleep -Milliseconds $PollMilliseconds
    $game = Get-GameProcess
}
$watchedId = $game.Id
Write-Status "Attached to $($game.ProcessName) PID $watchedId. Waiting for process exit."
Wait-Process -Id $watchedId -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds $PostExitFlushMilliseconds

if (-not (Test-Path -LiteralPath $ConsolePath -PathType Leaf)) { throw "console.txt not found: $ConsolePath" }
$allLines = @(Get-Content -LiteralPath $ConsolePath -ErrorAction Stop)
$markerPattern = '(?i)BakedPoses|CharacterRate|ModelCapture|viewpoint\.models'
$exceptionPattern = '(?i)Exception|Error|Caused by:|attempted index|ArrayIndexOutOfBoundsException|IndexOutOfBoundsException'
$markerIndexes = @()
for ($i = 0; $i -lt $allLines.Count; $i++) {
    if ($allLines[$i] -match $markerPattern) { $markerIndexes += $i }
}

$report = New-Object System.Collections.Generic.List[string]
$report.Add('=== Viewpoint Crash Watch Report ===')
$report.Add("Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz')")
$report.Add("Game process: PID $watchedId")
$report.Add("Console: $ConsolePath")
$report.Add("Console lines scanned: $($allLines.Count)")
$report.Add('')

if ($markerIndexes.Count -eq 0) {
    $report.Add('RESULT: No Viewpoint Java/Lua stack marker found in console.txt.')
    $report.Add('This does not prove that no crash occurred; the log may have been rotated or written elsewhere.')
} else {
    $report.Add("Viewpoint stack markers found: $($markerIndexes.Count)")
    $windows = @()
    foreach ($index in $markerIndexes) {
        $start = [Math]::Max(0, $index - $ContextLines)
        $end = [Math]::Min($allLines.Count - 1, $index + $ContextLines)
        $hasException = $false
        for ($j = $start; $j -le $end; $j++) {
            if ($allLines[$j] -match $exceptionPattern) { $hasException = $true; break }
        }
        if ($hasException) { $windows += [pscustomobject]@{ Start = $start; End = $end } }
    }

    if ($windows.Count -eq 0) {
        $report.Add('RESULT: Viewpoint stack text found, but no nearby exception marker was found.')
        $report.Add('Review raw context below; no mod attribution is made.')
        $windows = @($markerIndexes | ForEach-Object {
            [pscustomobject]@{
                Start = [Math]::Max(0, $_ - $ContextLines)
                End = [Math]::Min($allLines.Count - 1, $_ + $ContextLines)
            }
        })
    } else {
        $report.Add("RESULT: $($windows.Count) Viewpoint exception context window(s) found.")
    }

    $evidence = New-Object System.Collections.Generic.List[string]
    $lastEnd = -1
    foreach ($window in ($windows | Sort-Object Start)) {
        if ($window.Start -le $lastEnd) { continue }
        $report.Add('')
        $report.Add("--- console.txt lines $($window.Start + 1)-$($window.End + 1) ---")
        for ($j = $window.Start; $j -le $window.End; $j++) {
            $line = $allLines[$j]
            $report.Add($line)
            $evidence.Add($line)
        }
        $lastEnd = $window.End
    }

    $owners = @(Get-WorkshopOwners -Lines $evidence.ToArray())
    $report.Add('')
    $report.Add('=== Workshop ownership evidence in crash context ===')
    if ($owners.Count -eq 0) {
        $report.Add('NO WORKSHOP PATH FOUND in the captured stack/context.')
        $report.Add('Attribution: UNCONFIRMED. Active mods cannot be blamed from a class name or stack frame alone.')
    } else {
        foreach ($owner in $owners) {
            $report.Add("Workshop ID: $($owner.WorkshopId)")
            $report.Add("Mod info: $($owner.ModInfo)")
            $report.Add("Resolved folder: $($owner.WorkshopPath)")
            $report.Add('Evidence: a Workshop content path was explicitly present in captured crash context.')
            $report.Add('')
        }
        $report.Add('Review each path against the exact failing asset before treating it as the cause.')
    }
}
$report.Add('')
$report.Add('=== Attribution rules ===')
$report.Add('- A Viewpoint stack frame identifies where the exception surfaced, not which mod caused it.')
$report.Add('- A Workshop ID is reported only when its path occurs in the captured crash context.')
$report.Add('- This watcher reads the log after the game process exits; it does not intercept or prevent the crash.')
$report.Add('- No game files, saves, mods, zombie counts, NPCs, ZombieBuddy, or A-Life systems are modified.')

$parent = Split-Path -Parent $OutputPath
if ($parent -and -not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
$report | Out-File -LiteralPath $OutputPath -Encoding UTF8 -Force
Write-Status "Report written: $OutputPath"
