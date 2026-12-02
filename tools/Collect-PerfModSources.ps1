[CmdletBinding()]
param(
    [string]$SteamWorkshopRoot = "D:\steam\steamapps\workshop\content\108600",
    [string]$Destination = (Join-Path ([Environment]::GetFolderPath("Desktop")) "pz-perf-source-2026-12-02")
)

$ErrorActionPreference = "Stop"

$targets = @(
    @{ WorkshopId = "3818894167"; ModId = "WaterRestoration" },
    @{ WorkshopId = "3831085225"; ModId = "TilterWreck" },
    @{ WorkshopId = "3800989007"; ModId = "Bridge" },
    @{ WorkshopId = "AUTO"; ModId = "LifestyleHobbies" }
)

if (-not (Test-Path -LiteralPath $SteamWorkshopRoot -PathType Container)) {
    throw "Workshop root not found: $SteamWorkshopRoot"
}

New-Item -ItemType Directory -Path $Destination -Force | Out-Null
$manifest = New-Object System.Collections.Generic.List[string]
$manifest.Add("Project Zomboid performance source collection")
$manifest.Add("Collected: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
$manifest.Add("Workshop root: $SteamWorkshopRoot")
$manifest.Add("")

foreach ($item in $targets) {
    $itemRoot = if ($item.WorkshopId -eq "AUTO") { $SteamWorkshopRoot } else { Join-Path $SteamWorkshopRoot $item.WorkshopId }
    if (-not (Test-Path -LiteralPath $itemRoot -PathType Container)) {
        $manifest.Add("MISSING WORKSHOP ITEM: $($item.ModId) ($($item.WorkshopId))")
        continue
    }

    if ($item.WorkshopId -eq "AUTO") {
        $manifest.Add("AUTO DISCOVERY: searching all Workshop items for $($item.ModId)")
    }
    $modRoot = Get-ChildItem -LiteralPath $itemRoot -Directory -Recurse -ErrorAction SilentlyContinue |
        Where-Object {
            $_.Name -eq $item.ModId -and (
                (Test-Path -LiteralPath (Join-Path $_.FullName "common")) -or
                (Test-Path -LiteralPath (Join-Path $_.FullName "42")) -or
                (Test-Path -LiteralPath (Join-Path $_.FullName "media"))
            )
        } |
        Select-Object -First 1

    if ($null -eq $modRoot) {
        $manifest.Add("MOD FOLDER NOT FOUND: $($item.ModId) ($($item.WorkshopId))")
        continue
    }

    $outRoot = Join-Path $Destination $item.ModId
    New-Item -ItemType Directory -Path $outRoot -Force | Out-Null

    $files = Get-ChildItem -LiteralPath $modRoot.FullName -File -Recurse -ErrorAction SilentlyContinue |
        Where-Object {
            $_.Extension -eq ".lua" -or
            $_.Name -eq "mod.info" -or
            $_.Name -eq "workshop.txt"
        }

    $copied = 0
    foreach ($file in $files) {
        $relative = $file.FullName.Substring($modRoot.FullName.Length).TrimStart([char[]]@([char]92, [char]47))
        $outFile = Join-Path $outRoot $relative
        $outDir = Split-Path -Parent $outFile
        New-Item -ItemType Directory -Path $outDir -Force | Out-Null
        Copy-Item -LiteralPath $file.FullName -Destination $outFile -Force
        $hash = (Get-FileHash -LiteralPath $outFile -Algorithm SHA256).Hash
        $manifest.Add("$($item.ModId) | $relative | $hash")
        $copied++
    }

    $manifest.Add("COPIED: $($item.ModId) ($copied source/metadata files)")
    $manifest.Add("FROM: $($modRoot.FullName)")
    $manifest.Add("")
}

$manifestPath = Join-Path $Destination "MANIFEST.txt"
[System.IO.File]::WriteAllLines($manifestPath, [string[]]$manifest, (New-Object System.Text.UTF8Encoding($false)))

Write-Host "Source collection complete: $Destination" -ForegroundColor Green
Write-Host "The Workshop folders were only read; no mod or save files were changed."
Start-Process -FilePath explorer.exe -ArgumentList ('"' + $Destination + '"')
