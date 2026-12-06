[CmdletBinding()]
param(
    [string]$WorkshopRoot = "",
    [switch]$DryRun,
    [switch]$Rollback,
    [string]$RollbackPath = "",
    [switch]$SelfTest
)
$ErrorActionPreference = "Stop"

function Assert-GameClosed {
    $running = @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $_.ProcessName -match '^(ProjectZomboid64|ProjectZomboid)$'
    })
    if ($running.Count -gt 0) { throw "Close Project Zomboid before running this script." }
}

function Get-GitBlobSha1([string]$Path) {
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    $headerText = "blob " + $bytes.Length.ToString([System.Globalization.CultureInfo]::InvariantCulture) + "`0"
    $header = [System.Text.Encoding]::ASCII.GetBytes($headerText)
    $combined = [System.Array]::CreateInstance([byte], $header.Length + $bytes.Length)
    [Array]::Copy($header, 0, $combined, 0, $header.Length)
    [Array]::Copy($bytes, 0, $combined, $header.Length, $bytes.Length)
    $sha1 = [System.Security.Cryptography.SHA1]::Create()
    try {
        return [BitConverter]::ToString($sha1.ComputeHash($combined)).Replace("-", "").ToLowerInvariant()
    } finally {
        $sha1.Dispose()
    }
}

function Find-OneFile([string]$Root, [string]$Name, [string]$Suffix, [bool]$Optional = $false) {
    $found = @(Get-ChildItem -LiteralPath $Root -Recurse -File -Filter $Name -ErrorAction Stop |
        Where-Object {
            $normalized = $_.FullName.Replace('/', '\')
            $normalized.EndsWith($Suffix, [System.StringComparison]::OrdinalIgnoreCase)
        })
    if ($found.Count -eq 0 -and $Optional) { return $null }
    if ($found.Count -ne 1) {
        throw "Expected exactly one $Name ending in '$Suffix' under '$Root'; found $($found.Count). No files changed."
    }
    return $found[0].FullName
}

function Download-Verified([string]$Url, [string]$Name, [string]$ExpectedSha, [string[]]$Markers, [string]$TempRoot) {
    $dest = Join-Path $TempRoot $Name
    Invoke-WebRequest -Uri $Url -OutFile $dest -UseBasicParsing
    $actual = Get-GitBlobSha1 $dest
    if ($actual -ne $ExpectedSha) {
        throw "Downloaded $Name has Git blob SHA $actual; expected $ExpectedSha. No installed files changed."
    }
    $source = [System.IO.File]::ReadAllText($dest)
    foreach ($marker in $Markers) {
        if (-not $source.Contains($marker)) {
            throw "Verification marker '$marker' missing in $Name. No installed files changed."
        }
    }
    return $dest
}

if ($SelfTest) {
    $selfTestPath = Join-Path ([System.IO.Path]::GetTempPath()) ("PZ_GitBlobSelfTest_" + [guid]::NewGuid().ToString("N"))
    try {
        $sample = [System.Text.Encoding]::UTF8.GetBytes("hello" + [char]10)
        [System.IO.File]::WriteAllBytes($selfTestPath, $sample)
        $actual = Get-GitBlobSha1 $selfTestPath
        $expected = "ce013625030ba8dba906f756967f9e9ca394464a"
        if ($actual -ne $expected) { throw "Git blob SHA self-test failed: $actual" }
        Write-Host "PASS: Git blob SHA-1 matches Git's known hello/LF object." -ForegroundColor Green
    } finally {
        if (Test-Path -LiteralPath $selfTestPath) {
            Remove-Item -LiteralPath $selfTestPath -Force -ErrorAction SilentlyContinue
        }
    }
    exit 0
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
        $backupSha = Get-GitBlobSha1 $item.backup
        if ($backupSha -ne $item.baselineSha) { throw "Backup hash mismatch for $($item.name); refusing rollback." }
        $currentSha = Get-GitBlobSha1 $item.target
        if ($currentSha -ne $item.patchSha) { throw "Target $($item.name) changed after patching; refusing to overwrite newer edits." }
    }
    foreach ($item in $manifest.files) {
        Copy-Item -LiteralPath $item.backup -Destination $item.target -Force
        if ((Get-GitBlobSha1 $item.target) -ne $item.baselineSha) { throw "Rollback verification failed for $($item.name)." }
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

$patchCommit = "b47b7400632835bb3c0ae865cb7944c69963cf59"
$partyHudCommit = "0ad2475e1104251df53b853b61dfb382cdcb122a"
$raw = "https://raw.githubusercontent.com/NantawatTOMOHA/all/$patchCommit"
$plan = @(
    @{
        name = "ALifeModuleIdleLife.lua"
        suffix = '\42.20\media\lua\server\ProjectALife\Behaviours\ALifeModuleIdleLife.lua'
        baselineSha = "edf560e9a00894ea16a19fdffcb45d75d256b8d9"
        patchSha = "82a6866275c4c44ecfd9ea724069649431ede54c"
        path = "ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Behaviours/ALifeModuleIdleLife.lua"
        markers = @('function Life.shelterProbeFor(actor, buildingId, building)', 'intent = "boarding_scan"')
    },
    @{
        name = "ALifeBodyLoot.lua"
        suffix = '\42.20\media\lua\server\ProjectALife\Loot\ALifeBodyLoot.lua'
        baselineSha = "d7c98a5420a68351260f7c3023d68ffdd637b732"
        patchSha = "a546b365cf96692eb0abd1e70a0b1e855fd96f60"
        path = "ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Loot/ALifeBodyLoot.lua"
        markers = @("function Loot.step(actor, shell, context, now)", "if state == nil and now < (Loot.nextAt[actor.uid] or 0) then return nil end")
    },
    @{
        name = "ALifeOutpostDirector.lua"
        suffix = '\42.20\media\lua\server\ProjectALife\Outposts\ALifeOutpostDirector.lua'
        baselineSha = "736b224cd2a4a65051af31e63dd9cdfc975973c8"
        previousPatchSha = "60aaac0b87c360b6741fb369ad9de39801b63c3d"
        patchSha = "9a43e54e2c87b65f6ac9d2aad3871bda88375a5d"
        path = "ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Outposts/ALifeOutpostDirector.lua"
        url = "https://raw.githubusercontent.com/NantawatTOMOHA/all/59e4ad285f7f3314ea9f444682c8de98e9169f8f/ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Outposts/ALifeOutpostDirector.lua"
        markers = @("local function currentMembers(index, siteId)", "index.memberIds == true")
    },
    @{
        name = "ALifeActorRegistry.lua"
        suffix = '\42.20\media\lua\server\ProjectALife\Core\ALifeActorRegistry.lua'
        baselineSha = "6616bca0436c413084862f12e7d136be89f16228"
        patchSha = "e23edaf855b3982e59747d4a608c047f185b1e0a"
        path = "ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Core/ALifeActorRegistry.lua"
        url = "https://raw.githubusercontent.com/NantawatTOMOHA/all/59e4ad285f7f3314ea9f444682c8de98e9169f8f/ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Core/ALifeActorRegistry.lua"
        markers = @("local function outpostMembershipKey(record)", "Registry.outpostEpoch")
    },
    @{
        name = "ALifeOutpostRegistry.lua"
        suffix = '\42.20\media\lua\server\ProjectALife\Outposts\ALifeOutpostRegistry.lua'
        baselineSha = "2af2765e8688870e8d58e73f65dba8378f715d40"
        patchSha = "5eac57c7c59bc64feabc9e0e40c70ce83964d953"
        path = "ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Outposts/ALifeOutpostRegistry.lua"
        markers = @("function Registry.proposalList()")
    },
    @{
        name = "ALifePerception.lua"
        suffix = '\42.20\media\lua\server\ProjectALife\Senses\ALifePerception.lua'
        baselineSha = "c95bcfaf7dd0df43c3832ec9abccf2ea9877e9dd"
        patchSha = "b1e4bfb59c732dfad92025903196d5b864f2f266"
        path = "ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Senses/ALifePerception.lua"
        markers = @("function Perception.shortlistZombieRows(", "local function cellNearerFirst", "Perception.cellSize = 8")
    },
    @{
        name = "ALifePartyHUD.lua"
        suffix = '\common\media\lua\client\ALifeNPCOverhaul\ALifePartyHUD.lua'
        baselineSha = "619006d89557b020de76db326280ef346f5acc1f"
        patchSha = "f3d8933004cec22005b8645ef032f18171d95dd9"
        url = "https://raw.githubusercontent.com/NantawatTOMOHA/ALifeChatPlus/$partyHudCommit/common/media/lua/client/ALifeNPCOverhaul/ALifePartyHUD.lua"
        optional = $true
        markers = @("local PREF_CACHE_MS = 250", "local FONT_HEIGHT_CACHE = {}", "local mouseX, mouseY = self:getMouseX(), self:getMouseY()")
    }
)

$tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("PZ_RuntimeHitchPatch_" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null
$stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$backupParent = [Environment]::GetFolderPath("Desktop")
if ([string]::IsNullOrWhiteSpace($backupParent) -or -not (Test-Path -LiteralPath $backupParent)) {
    $backupParent = [Environment]::GetFolderPath("UserProfile")
}
if ([string]::IsNullOrWhiteSpace($backupParent) -or -not (Test-Path -LiteralPath $backupParent)) {
    $backupParent = [System.IO.Path]::GetTempPath()
}
$backupRoot = Join-Path $backupParent "PZ_RuntimeHitchPatch_Backup_$stamp"

try {
    $staged = @()
    $alreadyPatched = @()
    foreach ($item in $plan) {
        $target = Find-OneFile $WorkshopRoot $item.name $item.suffix ([bool]$item.optional)
        if ($null -eq $target) {
            Write-Host "SKIPPED optional $($item.name): ALifeChatPlus Party HUD file was not found." -ForegroundColor Yellow
            continue
        }
        $baseline = Get-GitBlobSha1 $target
        if ($baseline -eq $item.patchSha) {
            # Safe to rerun after a successful install or when the repo already ships this patch.
            $alreadyPatched += [pscustomobject]@{ name = $item.name; target = $target }
            continue
        }
        $acceptedBaselines = @($item.baselineSha)
        if (-not [string]::IsNullOrWhiteSpace([string]$item.previousPatchSha)) {
            $acceptedBaselines += [string]$item.previousPatchSha
        }
        if ($baseline -notin $acceptedBaselines) {
            throw "$($item.name) baseline mismatch: found $baseline, expected one of $($acceptedBaselines -join ', ') or already-patched $($item.patchSha). No installed files changed."
        }
        $downloadUrl = $item.url
        if ([string]::IsNullOrWhiteSpace($downloadUrl)) { $downloadUrl = "$raw/$($item.path)" }
        $download = Download-Verified $downloadUrl $item.name $item.patchSha $item.markers $tempRoot
        $staged += [pscustomobject]@{
            name = $item.name
            target = $target
            staged = $download
            baselineSha = $baseline
            patchSha = $item.patchSha
        }
    }

    if ($DryRun) {
        $checked = $staged.Count + $alreadyPatched.Count
        Write-Host "DRY RUN PASSED: $checked detected source files verified ($($staged.Count) ready to patch, $($alreadyPatched.Count) already patched). No installed files changed." -ForegroundColor Green
        $alreadyPatched | ForEach-Object { Write-Host "ALREADY PATCHED $($_.name) -> $($_.target)" }
        $staged | ForEach-Object { Write-Host "READY TO PATCH $($_.name) -> $($_.target)" }
        exit 0
    }

    if ($staged.Count -eq 0) {
        Write-Host "PATCH ALREADY PRESENT: all detected source files already match the verified patch hashes. No files changed." -ForegroundColor Green
        exit 0
    }

    New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
    $manifestFiles = @()
    $i = 0
    foreach ($item in $staged) {
        $i++
        $backup = Join-Path $backupRoot ("{0:D2}_{1}" -f $i, $item.name)
        Copy-Item -LiteralPath $item.target -Destination $backup
        if ((Get-GitBlobSha1 $backup) -ne $item.baselineSha) { throw "Backup verification failed for $($item.name)." }
        $manifestFiles += [pscustomobject]@{
            name = $item.name
            target = $item.target
            backup = $backup
            baselineSha = $item.baselineSha
            patchSha = $item.patchSha
        }
    }
    [pscustomobject]@{
        created = (Get-Date).ToString("o")
        patch = "ProjectALifeNPCs runtime hitch + outpost actor-index epoch patch; optional ALifeChatPlus Party HUD"
        commits = [pscustomobject]@{ ProjectALifeNPCs = $patchCommit; OutpostActorIndex = "59e4ad285f7f3314ea9f444682c8de98e9169f8f"; ALifeChatPlus = $partyHudCommit }
        files = $manifestFiles
    } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $backupRoot "manifest.json") -Encoding UTF8

    try {
        foreach ($item in $staged) {
            Copy-Item -LiteralPath $item.staged -Destination $item.target -Force
            $installedSha = Get-GitBlobSha1 $item.target
            if ($installedSha -ne $item.patchSha) { throw "Installed hash mismatch for $($item.name)." }
            Write-Host "PATCHED $($item.name)" -ForegroundColor Green
        }
    } catch {
        foreach ($item in $manifestFiles) {
            Copy-Item -LiteralPath $item.backup -Destination $item.target -Force
        }
        throw "Patch failed; all originals restored. $($_.Exception.Message)"
    }

    Write-Host "PATCH INSTALLED: $($staged.Count) Lua files updated. Save files were not touched." -ForegroundColor Green
    Write-Host "BACKUP: $backupRoot" -ForegroundColor Cyan
    Write-Host ('.\Install-PZ-RuntimeHitchPatch.ps1 -Rollback -RollbackPath "' + $backupRoot + '"')
}
finally {
    if (Test-Path -LiteralPath $tempRoot) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
