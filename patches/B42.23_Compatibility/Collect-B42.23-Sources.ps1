[CmdletBinding()]
param(
 [string]$WorkshopRoot = (Join-Path $env:ProgramFiles 'Steam\steamapps\workshop\content\108600'),
 [string]$UserModsRoot = (Join-Path $env:USERPROFILE 'Zomboid\mods'),
 [string]$OutputRoot = (Join-Path $env:USERPROFILE 'Downloads')
)
$ErrorActionPreference = 'Stop'
$targets = @('BGD_Main.lua','Viewpoint_Build.lua','VC_Construction.lua','BridgeMain.lua','WolfCompanion_Recruitment.lua','zz_WolfCompanion_IntegratedRuntime.lua')
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$outDir = Join-Path $OutputRoot ('B42.23_SourceAudit_' + $stamp)
New-Item -ItemType Directory -Path $outDir -Force | Out-Null
$roots = @($WorkshopRoot,$UserModsRoot) | Where-Object { Test-Path -LiteralPath $_ }
if (-not $roots) { throw 'ไม่พบโฟลเดอร์ Workshop หรือ Zomboid mods ที่ระบุ' }
$found = @()
foreach ($root in $roots) {
 foreach ($target in $targets) {
  Get-ChildItem -LiteralPath $root -Filter $target -File -Recurse -ErrorAction SilentlyContinue | ForEach-Object {
   $file = $_
   $hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
   $bucket = if ($root -eq $WorkshopRoot) { 'Workshop' } else { 'UserMods' }
   $relative = $file.FullName.Substring($root.TrimEnd('\').Length).TrimStart('\')
   $dest = Join-Path (Join-Path $outDir $bucket) $relative
   New-Item -ItemType Directory -Path (Split-Path -Parent $dest) -Force | Out-Null
   Copy-Item -LiteralPath $file.FullName -Destination $dest -Force
   $script:found += [pscustomobject]@{ Target=$target; Source=$file.FullName; Copy=$dest; SHA256=$hash; Bytes=$file.Length }
  }
 }
}
$found | Sort-Object Target,Source | Export-Csv -LiteralPath (Join-Path $outDir 'SourceManifest.csv') -NoTypeInformation -Encoding UTF8
$found | Sort-Object Target,Source | Format-Table Target,Source,SHA256 -AutoSize
Write-Host ('Copied {0} source file(s) to: {1}' -f $found.Count,$outDir) -ForegroundColor Green
if ($found.Count -eq 0) { Write-Warning 'ไม่พบไฟล์เป้าหมาย ตรวจสอบ WorkshopRoot/UserModsRoot' }
Write-Host 'สคริปต์นี้ไม่แก้ไฟล์ม็อดต้นฉบับและไม่แตะเซฟเกม'
