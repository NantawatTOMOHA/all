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

function Find-OneFile([string]$Root, [string]$Name, [string]$Pattern = "") {
    $found = @(Get-ChildItem -LiteralPath $Root -Recurse -File -Filter $Name -ErrorAction Stop |
        Where-Object {
            if ([string]::IsNullOrWhiteSpace($Pattern)) { return $true }
            $normalized = $_.FullName.Replace('/', '\\')
            return $normalized.EndsWith($Pattern, [System.StringComparison]::OrdinalIgnoreCase)
        })
    if ($found.Count -ne 1) {
        throw "Expected exactly one $Name under '$Root', found $($found.Count). No files were changed."
    }
    return $found[0].FullName
}

function Download-And-Check([string]$Url, [string]$Name, [string]$RequiredText, [string]$TempRoot) {
    $dest = Join-Path $TempRoot $Name
    Invoke-WebRequest -Uri $Url -OutFile $dest -UseBasicParsing
    $text = [System.IO.File]::ReadAllText($dest)
    if (-not $text.Contains($RequiredText)) {
        throw "Downloaded $Name failed content verification. No installed files have been changed."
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
        if (-not (Test-Path -LiteralPath (Split-Path -Parent $item.target))) {
            throw "Target folder missing: $($item.target)"
        }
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

$alifeCommit = "74af000bb043bd4055908c5207aa098517b8221c"
$chatCommit = "35b96867ef65278ee5ca8f7071aa12ecb0fc686f"
$alifeRaw = "https://raw.githubusercontent.com/NantawatTOMOHA/all/$alifeCommit"
$chatRaw = "https://raw.githubusercontent.com/NantawatTOMOHA/ALifeChatPlus/$chatCommit"

$animal = Find-OneFile $WorkshopRoot "ALifeCorpseAnimal.lua" '\\42\.20\\media\\lua\\server\\ProjectALife\\Senses\\ALifeCorpseAnimal\.lua$'
$experiments = Find-OneFile $WorkshopRoot "ALifeExperiments.lua" '\\42\.20\\media\\lua\\shared\\ProjectALife\\Core\\ALifeExperiments\.lua$'

$fx = Find-OneFile $WorkshopRoot "ALifeFx.lua"
$fxDir = Split-Path -Parent $fx
$glyphs = Join-Path $fxDir "ALifeFxGlyphs.lua"
$arrows = Join-Path $fxDir "ALifeFxArrows.lua"
$fight = Join-Path $fxDir "ALifeFxFight.lua"
foreach ($p in @($glyphs, $arrows, $fight)) {
    if (-not (Test-Path -LiteralPath $p)) { throw "ALifeChatPlus sibling file missing: $p. No files were changed." }
}

$tempRoot = Join-Path $env:TEMP ("PZ_StutterPatch_" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null
$stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$backupRoot = Join-Path ([Environment]::GetFolderPath("Desktop")) "PZ_StutterPatch_Backup_$stamp"

$plan = @(
    @{ name = "ALifeCorpseAnimal.lua"; target = $animal; url = "$alifeRaw/ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Senses/ALifeCorpseAnimal.lua"; check = "animalTickSliced" },
    @{ name = "ALifeExperiments.lua"; target = $experiments; url = "$alifeRaw/ProjectALifeNPCs/42.20/media/lua/shared/ProjectALife/Core/ALifeExperiments.lua"; check = "corpseanimal_slice" },
    @{ name = "ALifeFx.lua"; target = $fx; url = "$chatRaw/common/media/lua/client/ALifeNPCOverhaul/ALifeFx.lua"; check = "screenCheckAt" },
    @{ name = "ALifeFxGlyphs.lua"; target = $glyphs; url = "$chatRaw/common/media/lua/client/ALifeNPCOverhaul/ALifeFxGlyphs.lua"; check = "frameItems" },
    @{ name = "ALifeFxArrows.lua"; target = $arrows; url = "$chatRaw/common/media/lua/client/ALifeNPCOverhaul/ALifeFxArrows.lua"; check = "screenCache" },
    @{ name = "ALifeFxFight.lua"; target = $fight; url = "$chatRaw/common/media/lua/client/ALifeNPCOverhaul/ALifeFxFight.lua"; check = "partyAt" }
)

try {
    $staged = @()
    foreach ($item in $plan) {
        $staged += [pscustomobject]@{
            name = $item.name
            target = $item.target
            staged = Download-And-Check $item.url $item.name $item.check $tempRoot
        }
    }

    if ($DryRun) {
        Write-Host "DRY RUN PASSED: all six targets and patch files verified. No installed files changed." -ForegroundColor Green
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
    [pscustomobject]@{
        created = (Get-Date).ToString("o")
        patch = "PZ Stutter Patch bundle"
        files = $manifestFiles
    } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $backupRoot "manifest.json") -Encoding UTF8

    try {
        foreach ($item in $staged) {
            Copy-Item -LiteralPath $item.staged -Destination $item.target -Force
            Write-Host "PATCHED $($item.name)" -ForegroundColor Green
        }
    }
    catch {
        foreach ($item in $manifestFiles) { Copy-Item -LiteralPath $item.backup -Destination $item.target -Force }
        throw "Patch failed; originals restored. $($_.Exception.Message)"
    }

    Write-Host ""
    Write-Host "PATCH INSTALLED: six files updated." -ForegroundColor Green
    Write-Host "BACKUP: $backupRoot" -ForegroundColor Cyan
    Write-Host "ROLLBACK:"
    Write-Host ('.\Install-PZ-StutterPatch.ps1 -Rollback -RollbackPath "' + $backupRoot + '"')
}
finally {
    if (Test-Path -LiteralPath $tempRoot) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
