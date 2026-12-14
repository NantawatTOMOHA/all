[CmdletBinding()]
param(
    [string]$WorkshopRoot = '',
    [string]$UserModsRoot = (Join-Path $env:USERPROFILE 'Zomboid\mods'),
    [string]$OutputRoot = (Join-Path $env:USERPROFILE 'Downloads')
)
$ErrorActionPreference = 'Stop'

$targets = @(
    'BGD_Main.lua',
    'Viewpoint_Build.lua',
    'VC_Construction.lua',
    'BridgeMain.lua',
    'WolfCompanion_Recruitment.lua',
    'zz_WolfCompanion_IntegratedRuntime.lua'
)

# Discover Steam libraries, including common custom locations such as D:\steam.
$steamRoots = @()
if ($env:ProgramFiles) { $steamRoots += (Join-Path $env:ProgramFiles 'Steam') }
$steamRoots += @('D:\steam', 'C:\Program Files (x86)\Steam', 'C:\Steam')
$steamRoots = $steamRoots | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -Unique

$workshopRoots = @()
if ($WorkshopRoot) {
    if (Test-Path -LiteralPath $WorkshopRoot) { $workshopRoots += (Resolve-Path -LiteralPath $WorkshopRoot).Path }
} else {
    foreach ($steam in $steamRoots) {
        $candidate = Join-Path $steam 'steamapps\workshop\content\108600'
        if (Test-Path -LiteralPath $candidate) { $workshopRoots += (Resolve-Path -LiteralPath $candidate).Path }

        $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
        if (Test-Path -LiteralPath $vdf) {
            $raw = Get-Content -LiteralPath $vdf -Raw
            foreach ($match in [regex]::Matches($raw, '"path"\s+"([^"]+)"')) {
                $library = $match.Groups[1].Value -replace '\\\\','\'
                $candidate = Join-Path $library 'steamapps\workshop\content\108600'
                if (Test-Path -LiteralPath $candidate) { $workshopRoots += (Resolve-Path -LiteralPath $candidate).Path }
            }
        }
    }
}
$workshopRoots = $workshopRoots | Select-Object -Unique

$roots = @()
foreach ($root in $workshopRoots) { $roots += [pscustomobject]@{ Path=$root; Bucket='Workshop' } }
if (Test-Path -LiteralPath $UserModsRoot) {
    $roots += [pscustomobject]@{ Path=(Resolve-Path -LiteralPath $UserModsRoot).Path; Bucket='UserMods' }
}
if ($roots.Count -eq 0) {
    throw 'No Workshop or user-mod folders found. Pass -WorkshopRoot with the full workshop\content\108600 path.'
}

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$outDir = Join-Path $OutputRoot ('B42.23_SourceAudit_' + $stamp)
New-Item -ItemType Directory -Path $outDir -Force | Out-Null

$targetSet = @{}
foreach ($name in $targets) { $targetSet[$name.ToLowerInvariant()] = $true }
$found = New-Object System.Collections.Generic.List[object]

foreach ($rootInfo in $roots) {
    Write-Host ('Scanning: ' + $rootInfo.Path) -ForegroundColor Cyan
    Get-ChildItem -LiteralPath $rootInfo.Path -File -Recurse -ErrorAction SilentlyContinue |
        Where-Object { $targetSet.ContainsKey($_.Name.ToLowerInvariant()) } |
        ForEach-Object {
            $file = $_
            $hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
            $relative = $file.FullName.Substring($rootInfo.Path.TrimEnd('\').Length).TrimStart('\')
            $dest = Join-Path (Join-Path $outDir $rootInfo.Bucket) $relative
            New-Item -ItemType Directory -Path (Split-Path -Parent $dest) -Force | Out-Null
            Copy-Item -LiteralPath $file.FullName -Destination $dest -Force
            $found.Add([pscustomobject]@{
                Target = $file.Name
                Source = $file.FullName
                Copy = $dest
                SHA256 = $hash
                Bytes = $file.Length
            })
        }
}

$manifest = Join-Path $outDir 'SourceManifest.csv'
$found | Sort-Object Target,Source | Export-Csv -LiteralPath $manifest -NoTypeInformation -Encoding UTF8
$found | Sort-Object Target,Source | Format-Table Target,Source,SHA256 -AutoSize
Write-Host ('Copied {0} source file(s) to: {1}' -f $found.Count,$outDir) -ForegroundColor Green
Write-Host ('Manifest: ' + $manifest) -ForegroundColor Green
if ($found.Count -eq 0) {
    Write-Warning 'No target files found. Confirm the mods are installed and the Workshop path is correct.'
}
Write-Host 'Original mod files and save data were not modified.'
