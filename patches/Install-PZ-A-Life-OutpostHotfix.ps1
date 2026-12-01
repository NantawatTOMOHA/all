[CmdletBinding()]
param(
    [string]$WorkshopRoot = "",
    [switch]$DryRun,
    [switch]$Rollback,
    [string]$RollbackPath = ""
)
$ErrorActionPreference = "Stop"

function Assert-GameClosed {
    $running = @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $_.ProcessName -match '^(ProjectZomboid64|ProjectZomboid)$'
    })
    if ($running.Count -gt 0) { throw "Close Project Zomboid before running this script." }
}

function Find-OneFile([string]$Root, [string]$Name, [string]$Suffix) {
    $found = @(Get-ChildItem -LiteralPath $Root -Recurse -File -Filter $Name -ErrorAction Stop |
        Where-Object { $_.FullName.EndsWith($Suffix, [System.StringComparison]::OrdinalIgnoreCase) })
    if ($found.Count -ne 1) {
        throw "Expected exactly one $Name ending in '$Suffix' under '$Root'; found $($found.Count). No files changed."
    }
    return $found[0].FullName
}

function Download-Verified([string]$Url, [string]$Name, [string[]]$Markers, [string]$TempRoot) {
    $dest = Join-Path $TempRoot $Name
    Invoke-WebRequest -Uri $Url -OutFile $dest -UseBasicParsing
    $source = [System.IO.File]::ReadAllText($dest)
    foreach ($marker in $Markers) {
        if (-not $source.Contains($marker)) { throw "Verification marker '$marker' missing in $Name. No installed files changed." }
    }
    return $dest
}

if ($Rollback) {
    Assert-GameClosed
    if ([string]::IsNullOrWhiteSpace($RollbackPath)) { throw "Supply -RollbackPath with the backup folder." }
    $manifestPath = Join-Path $RollbackPath "manifest.json"
    if (-not (Test-Path -LiteralPath $manifestPath)) { throw "No manifest.json found in $RollbackPath" }
    $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    foreach ($item in $manifest.files) {
        if (-not (Test-Path -LiteralPath $item.backup)) { throw "Backup missing: $($item.backup)" }
        if (-not (Test-Path -LiteralPath (Split-Path -Parent $item.target))) { throw "Target folder missing: $($item.target)" }
    }
    foreach ($item in $manifest.files) {
        Copy-Item -LiteralPath $item.backup -Destination $item.target -Force
        Write-Host "RESTORED $($item.name)" -ForegroundColor Green
    }
    Write-Host "Rollback complete." -ForegroundColor Green
    exit 0
}

Assert-GameClosed
if ([string]::IsNullOrWhiteSpace($WorkshopRoot)) {
    $candidates = @(
        "D:\steam\steamapps\workshop\content\108600",
        (([Environment]::GetEnvironmentVariable('ProgramFiles(x86)')) + "\Steam\steamapps\workshop\content\108600"),
        "$env:ProgramFiles\Steam\steamapps\workshop\content\108600"
    )
    $WorkshopRoot = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
}
if ([string]::IsNullOrWhiteSpace($WorkshopRoot) -or -not (Test-Path -LiteralPath $WorkshopRoot)) {
    throw "Workshop folder not found. Pass -WorkshopRoot '...\steamapps\workshop\content\108600'."
}

$patchCommit = "9482a79b5d2d621ea6241db59e0dc66d7a5175db"
$raw = "https://raw.githubusercontent.com/NantawatTOMOHA/all/$patchCommit"
$director = Find-OneFile $WorkshopRoot "ALifeOutpostDirector.lua" '\42.20\media\lua\server\ProjectALife\Outposts\ALifeOutpostDirector.lua'
$diag = Find-OneFile $WorkshopRoot "ALifeOutpostHolderDiag.lua" '\42.20\media\lua\server\ProjectALife\Outposts\ALifeOutpostHolderDiag.lua'

$tempRoot = Join-Path $env:TEMP ("PZ_ALifeOutpostHotfix_" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null
$stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$backupRoot = Join-Path ([Environment]::GetFolderPath("Desktop")) "PZ_ALifeOutpostHotfix_Backup_$stamp"

try {
    $plan = @(
        @{ name = "ALifeOutpostDirector.lua"; target = $director; url = "$raw/ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Outposts/ALifeOutpostDirector.lua"; markers = @("function Director.hasHolder(preset, context)", "local eligibleByDay", "rules.anyPick") },
        @{ name = "ALifeOutpostHolderDiag.lua"; target = $diag; url = "$raw/ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Outposts/ALifeOutpostHolderDiag.lua"; markers = @("local counts = type(director.factionCounts)", "if type(rules.anyPick) == \"function\" then") }
    )
    $staged = @()
    foreach ($item in $plan) {
        $staged += [pscustomobject]@{
            name = $item.name
            target = $item.target
            staged = Download-Verified $item.url $item.name $item.markers $tempRoot
        }
    }
    if ($DryRun) {
        Write-Host "DRY RUN PASSED: both A-Life Outpost files and target paths verified. No installed files changed." -ForegroundColor Green
        $staged | ForEach-Object { Write-Host "CHECKED $($_.name) -> $($_.target)" }
        exit 0
    }

    New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
    $manifestFiles = @()
    $i = 0
    foreach ($item in $staged) {
        $i++
        $backup = Join-Path $backupRoot ("{0:D2}_{1}" -f $i, $item.name)
        Copy-Item -LiteralPath $item.target -Destination $backup
        $manifestFiles += [pscustomobject]@{ name = $item.name; target = $item.target; backup = $backup }
    }
    [pscustomobject]@{ created = (Get-Date).ToString("o"); patch = "A-Life Outpost proposal hot-path"; files = $manifestFiles } |
        ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $backupRoot "manifest.json") -Encoding UTF8

    try {
        foreach ($item in $staged) {
            Copy-Item -LiteralPath $item.staged -Destination $item.target -Force
            Write-Host "PATCHED $($item.name)" -ForegroundColor Green
        }
    } catch {
        foreach ($item in $manifestFiles) { Copy-Item -LiteralPath $item.backup -Destination $item.target -Force }
        throw "Patch failed; originals restored. $($_.Exception.Message)"
    }
    Write-Host "PATCH INSTALLED: two files updated." -ForegroundColor Green
    Write-Host "BACKUP: $backupRoot" -ForegroundColor Cyan
    Write-Host ('.\Install-PZ-A-Life-OutpostHotfix.ps1 -Rollback -RollbackPath "' + $backupRoot + '"')
}
finally {
    if (Test-Path -LiteralPath $tempRoot) { Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue }
}
