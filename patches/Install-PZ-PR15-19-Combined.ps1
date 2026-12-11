[CmdletBinding()]
param(
    [string]$WorkshopRoot = "",
    [switch]$DryRun,
    [switch]$Rollback,
    [string]$RollbackPath = "",
    [string]$BackupRoot = "",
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

function Find-OneFile([string]$Root, [string]$Name, [string]$Suffix) {
    $found = @(Get-ChildItem -LiteralPath $Root -Recurse -File -Filter $Name -ErrorAction Stop |
        Where-Object {
            $_.FullName.Replace('/', '\').EndsWith($Suffix, [System.StringComparison]::OrdinalIgnoreCase)
        })
    if ($found.Count -ne 1) {
        throw "Expected exactly one $Name ending in '$Suffix' under '$Root'; found $($found.Count). No files changed."
    }
    return $found[0].FullName
}

function Download-Verified([hashtable]$Item, [string]$TempRoot) {
    $dest = Join-Path $TempRoot $Item.Name
    Invoke-WebRequest -Uri $Item.Url -OutFile $dest -UseBasicParsing
    $actual = Get-GitBlobSha1 $dest
    if ($actual -ne $Item.PatchSha) {
        throw "Downloaded $($Item.Name) has Git blob SHA $actual; expected $($Item.PatchSha). No installed files changed."
    }
    $source = [System.IO.File]::ReadAllText($dest)
    foreach ($marker in $Item.Markers) {
        if (-not $source.Contains($marker)) {
            throw "Verification marker '$marker' missing in $($Item.Name). No installed files changed."
        }
    }
    return $dest
}

if ($SelfTest) {
    $testPath = Join-Path ([System.IO.Path]::GetTempPath()) ("PZ_CombinedPatchSHA_" + [guid]::NewGuid().ToString("N"))
    try {
        [System.IO.File]::WriteAllBytes($testPath, [System.Text.Encoding]::UTF8.GetBytes("hello" + [char]10))
        $actual = Get-GitBlobSha1 $testPath
        if ($actual -ne "ce013625030ba8dba906f756967f9e9ca394464a") {
            throw "Git blob SHA self-test failed: $actual"
        }
        Write-Host "PASS: Git blob SHA-1 self-test." -ForegroundColor Green
    } finally {
        if (Test-Path -LiteralPath $testPath) { Remove-Item -LiteralPath $testPath -Force }
    }
    exit 0
}

$plan = @(
    @{
        Name = "ALifeTickSlice.lua"
        Suffix = '\42.20\media\lua\server\ProjectALife\Core\ALifeTickSlice.lua'
        BaselineSha = "a57d878f1f4e3938429638ec4f4eefa301e0c223"
        PatchSha = "4a4fd76c29da48408b94b96fd61f39761e693dd9"
        Url = "https://raw.githubusercontent.com/NantawatTOMOHA/all/fix/alife-overbudget-background-deferral/ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Core/ALifeTickSlice.lua"
        Markers = @("maxDefer = 30", "maxForcedPerTick = 1", "forceQueue = {}")
    },
    @{
        Name = "ALifeCorpseAnimal.lua"
        Suffix = '\42.20\media\lua\server\ProjectALife\Senses\ALifeCorpseAnimal.lua'
        BaselineSha = "abaa5815386a2a14a1baf8a739320f62ec2fd98d"
        PatchSha = "a7f7cff142ffc9ad8138fc28a93595e670ede7e3"
        Url = "https://raw.githubusercontent.com/NantawatTOMOHA/all/perf/corpseanimal-nearby-spatial-query/ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Senses/ALifeCorpseAnimal.lua"
        Markers = @("function CA.nearAnyIndexed(", "perception.cellOrder")
    },
    @{
        Name = "Server.lua"
        Suffix = '\42\media\lua\server\ProjectALifeJimmy\Features\Residents\Server.lua'
        BaselineSha = "175f3a3bbdc428b50923c0174f929b5bf24b169e"
        PatchSha = "07629553052ed2ed3d22dc4bbfafdd14e7b19f59"
        Url = "https://raw.githubusercontent.com/NantawatTOMOHA/all/perf/residents-server-shared-registry-pass/ProjectALifeJimmy/42/media/lua/server/ProjectALifeJimmy/Features/Residents/Server.lua"
        Markers = @("ResidentLists.byBase(bases, reg, R.residentOf, R.residents, false)", "local residentsByBase =")
    },
    @{
        Name = "ALifePerception.lua"
        Suffix = '\42.20\media\lua\server\ProjectALife\Senses\ALifePerception.lua'
        BaselineSha = "b1e4bfb59c732dfad92025903196d5b864f2f266"
        PatchSha = "2bc27da3a72ae73ffda5cbaa616c73b609ec8de4"
        Url = "https://raw.githubusercontent.com/NantawatTOMOHA/all/fix/perception-shortlist-ignored-target-fallback/ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Senses/ALifePerception.lua"
        Markers = @("function Perception.shouldExpandZombieCandidates(", "candidateLimit = totalZombieRows")
    },
    @{
        Name = "ALifeActorRegistry.lua"
        Suffix = '\42.20\media\lua\server\ProjectALife\Core\ALifeActorRegistry.lua'
        BaselineSha = "6616bca0436c413084862f12e7d136be89f16228"
        PatchSha = "e23edaf855b3982e59747d4a608c047f185b1e0a"
        Url = "https://raw.githubusercontent.com/NantawatTOMOHA/all/fix/outpost-actor-index-epoch-cache/ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Core/ALifeActorRegistry.lua"
        Markers = @("outpostEpoch = 0", "local function noteOutpostMembershipChange")
    },
    @{
        Name = "ALifeOutpostDirector.lua"
        Suffix = '\42.20\media\lua\server\ProjectALife\Outposts\ALifeOutpostDirector.lua'
        BaselineSha = "60aaac0b87c360b6741fb369ad9de39801b63c3d"
        PatchSha = "9a43e54e2c87b65f6ac9d2aad3871bda88375a5d"
        Url = "https://raw.githubusercontent.com/NantawatTOMOHA/all/fix/outpost-actor-index-epoch-cache/ProjectALifeNPCs/42.20/media/lua/server/ProjectALife/Outposts/ALifeOutpostDirector.lua"
        Markers = @("local function actorIndex()", "index.outpostEpoch == epoch", "memberIds = cacheable")
    }
)

if ($Rollback) {
    Assert-GameClosed
    if ([string]::IsNullOrWhiteSpace($RollbackPath)) { throw "Supply -RollbackPath with the backup folder." }
    $manifestPath = Join-Path $RollbackPath "manifest.json"
    if (-not (Test-Path -LiteralPath $manifestPath)) { throw "No manifest.json found in $RollbackPath" }
    $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    foreach ($item in $manifest.files) {
        if (-not (Test-Path -LiteralPath $item.backup)) { throw "Backup missing: $($item.backup)" }
        if (-not (Test-Path -LiteralPath $item.target)) { throw "Target missing: $($item.target)" }
        if ((Get-GitBlobSha1 $item.backup) -ne $item.baselineSha) { throw "Backup hash mismatch for $($item.name); refusing rollback." }
        if ((Get-GitBlobSha1 $item.target) -ne $item.patchSha) { throw "Target $($item.name) changed after patching; refusing to overwrite newer edits." }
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

$tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("PZ_CombinedStutterPatch_" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null
try {
    $staged = @()
    foreach ($item in $plan) {
        $target = Find-OneFile $WorkshopRoot $item.Name $item.Suffix
        $currentSha = Get-GitBlobSha1 $target
        if ($currentSha -eq $item.PatchSha) {
            Write-Host "ALREADY PATCHED $($item.Name)" -ForegroundColor DarkGreen
            continue
        }
        if ($currentSha -ne $item.BaselineSha) {
            throw "$($item.Name) baseline mismatch: found $currentSha; expected $($item.BaselineSha) or the exact patch SHA $($item.PatchSha). No installed files changed."
        }
        $download = Download-Verified $item $tempRoot
        $staged += [pscustomobject]@{
            name = $item.Name
            target = $target
            staged = $download
            baselineSha = $item.BaselineSha
            patchSha = $item.PatchSha
        }
    }

    if ($DryRun) {
        Write-Host "DRY RUN PASSED: $($staged.Count) files ready; no installed files changed." -ForegroundColor Green
        $staged | ForEach-Object { Write-Host "CHECKED $($_.name) -> $($_.target)" }
        exit 0
    }
    if ($staged.Count -eq 0) {
        Write-Host "PATCH ALREADY CURRENT: all six source files match the verified patch hashes." -ForegroundColor Green
        exit 0
    }

    if ([string]::IsNullOrWhiteSpace($BackupRoot)) {
        $backupParent = [Environment]::GetFolderPath("Desktop")
        if ([string]::IsNullOrWhiteSpace($backupParent) -or -not (Test-Path -LiteralPath $backupParent)) {
            $backupParent = [Environment]::GetFolderPath("UserProfile")
        }
        if ([string]::IsNullOrWhiteSpace($backupParent) -or -not (Test-Path -LiteralPath $backupParent)) {
            $backupParent = [System.IO.Path]::GetTempPath()
        }
        $BackupRoot = Join-Path $backupParent ("PZ_CombinedStutterPatch_Backup_" + (Get-Date -Format "yyyyMMdd_HHmmss"))
    }
    New-Item -ItemType Directory -Path $BackupRoot -Force | Out-Null

    $manifestFiles = @()
    $index = 0
    foreach ($item in $staged) {
        $index++
        $backup = Join-Path $BackupRoot ("{0:D2}_{1}" -f $index, $item.name)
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
        patch = "ProjectALife PR15-PR19 combined runtime hitch fixes"
        files = $manifestFiles
    } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $BackupRoot "manifest.json") -Encoding UTF8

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

    Write-Host "PATCH INSTALLED: $($staged.Count) files updated. Save files were not touched." -ForegroundColor Green
    Write-Host "BACKUP: $BackupRoot" -ForegroundColor Cyan
    Write-Host ('.\Install-PZ-PR15-19-Combined.ps1 -Rollback -RollbackPath "' + $BackupRoot + '"')
}
finally {
    if (Test-Path -LiteralPath $tempRoot) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
