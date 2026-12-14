#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess=$true)]
param([ValidateSet("Install","Verify","Rollback")][string]$Action="Install",[string]$WorkshopRoot="D:\steam\steamapps\workshop\content\108600",[string]$BackupPath)
$ErrorActionPreference="Stop"
function Find-Target([string]$FileName,[string]$PathPattern) {
 if(-not(Test-Path -LiteralPath $WorkshopRoot -PathType Container)){throw "ไม่พบ WorkshopRoot: $WorkshopRoot"}
 $hits=@(Get-ChildItem -LiteralPath $WorkshopRoot -Filter $FileName -File -Recurse | Where-Object {$_.FullName -match $PathPattern})
 if($hits.Count -ne 1){throw "หา $FileName ไม่ได้แบบไม่กำกวม (พบ $($hits.Count) ไฟล์); ไม่มีการแก้ไฟล์ใด ๆ"}
 return $hits[0].FullName
}
function Replace-Exact([string]$Text,[string]$Old,[string]$New,[int]$Expected,[string]$Label) {
 $count=([regex]::Matches($Text,[regex]::Escape($Old))).Count
 if($count -ne $Expected){throw "$Label : คาดว่าเจอ $Expected จุด แต่พบ $count จุด; ยกเลิก"}
 return $Text.Replace($Old,$New)
}
function Write-Text([string]$Path,[string]$Content,[bool]$Bom){[IO.File]::WriteAllText($Path,$Content,(New-Object System.Text.UTF8Encoding($Bom)))}
$targets=@(
 [pscustomobject]@{Key="BGD";File="BGD_Main.lua";Pattern="BuildableGarageDoors";Verify="if Events.OnDoTileBuilding2 then"},
 [pscustomobject]@{Key="Viewpoint";File="Viewpoint_Build.lua";Pattern="Viewpoint";Verify="if DoTileBuilding and Events.OnDoTileBuilding2 then"},
 [pscustomobject]@{Key="VisibleConstruction";File="VC_Construction.lua";Pattern="ProjectViewpointVisibleConstruction|VisibleConstruction";Verify="if original or not DoTileBuilding or not Events.OnDoTileBuilding2 then"},
 [pscustomobject]@{Key="StayWithMe";File="BridgeMain.lua";Pattern="StayWithMe";Verify="z:setInvisible(hide == true)"}
)
if($Action -eq "Rollback"){
 if(-not $BackupPath){throw "ระบุ -BackupPath ที่ได้จาก Install"}
 $mf=Join-Path $BackupPath "manifest.json";if(-not(Test-Path -LiteralPath $mf)){throw "ไม่พบ manifest: $mf"}
 $manifest=Get-Content -LiteralPath $mf -Raw | ConvertFrom-Json
 foreach($i in $manifest.files){if(-not(Test-Path -LiteralPath $i.backup)){throw "ไม่พบไฟล์สำรอง: $($i.backup)"};if($PSCmdlet.ShouldProcess($i.target,"Restore original")){Copy-Item -LiteralPath $i.backup -Destination $i.target -Force;Write-Host "RESTORED $($i.target)" -ForegroundColor Green}}
 return
}
$paths=@{};foreach($t in $targets){$paths[$t.Key]=Find-Target $t.File $t.Pattern}
if($Action -eq "Verify"){
 foreach($t in $targets){$s=[IO.File]::ReadAllText($paths[$t.Key]);if($s.Contains($t.Verify)){Write-Host "PASS $($t.Key)" -ForegroundColor Green}else{Write-Host "FAIL $($t.Key)" -ForegroundColor Red}}
 $b=[IO.File]::ReadAllText($paths.StayWithMe)
 $bad=([regex]::Matches($b,'setGodMod\((?:true|false),\s*true\)')).Count+([regex]::Matches($b,'setInvisible\([^)]*,\s*true\)')).Count
 if($bad -eq 0){Write-Host "PASS Bridge API argument counts" -ForegroundColor Green}else{Write-Host "FAIL Bridge still has $bad two-argument calls" -ForegroundColor Red}
 return
}
$changed=@()
foreach($t in $targets){
 $path=$paths[$t.Key];$bytes=[IO.File]::ReadAllBytes($path);$bom=$bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191
 $content=[IO.File]::ReadAllText($path,[Text.Encoding]::UTF8)
 $hadCRLF=$content.Contains(([char]13)+([char]10))
 $content=$content.Replace(([char]13)+([char]10),([char]10))
 switch($t.Key){
  "BGD" {
   $old=@'
  Events.OnDoTileBuilding2.Add(function(cursor, bRender, x, y, z, square)
    if not bRender or not BGDHelpers.IsGarageDoorCursor(cursor) then return end

    if not cursor then return end
    cursor:setGarageSize(BuildableGarageDoor.size)
  end)
'@
   $new=@'
  if Events.OnDoTileBuilding2 then
    Events.OnDoTileBuilding2.Add(function(cursor, bRender, x, y, z, square)
      if not bRender or not BGDHelpers.IsGarageDoorCursor(cursor) then return end

      if not cursor then return end
      cursor:setGarageSize(BuildableGarageDoor.size)
    end)
  end
'@
   $content=Replace-Exact $content $old $new 1 "BGD event guard"
  }
  "Viewpoint" {
   $old="    if DoTileBuilding then"+([char]13)+([char]10);$new="    if DoTileBuilding and Events.OnDoTileBuilding2 then"+([char]13)+([char]10)
   if($content.Contains($old)){$content=Replace-Exact $content $old $new 1 "Viewpoint event guard"}
   else{$old="    if DoTileBuilding then"+([char]10);$new="    if DoTileBuilding and Events.OnDoTileBuilding2 then"+([char]10);$content=Replace-Exact $content $old $new 1 "Viewpoint event guard"}
  }
  "VisibleConstruction" {$content=Replace-Exact $content "    if original or not DoTileBuilding then return end" "    if original or not DoTileBuilding or not Events.OnDoTileBuilding2 then return end" 1 "Visible Construction event guard"}
  "StayWithMe" {
   $content=Replace-Exact $content "z:setInvisible(hide == true, true)" "z:setInvisible(hide == true)" 1 "setInvisible signature"
   $content=Replace-Exact $content "setGodMod(true, true)" "setGodMod(true)" 3 "setGodMod(true) signature"
   $content=Replace-Exact $content "setGodMod(false, true)" "setGodMod(false)" 2 "setGodMod(false) signature"
  }
 }
 if($hadCRLF){$content=$content.Replace(([char]10),(([char]13)+([char]10)))}
 $changed += [pscustomobject]@{key=$t.Key;target=$path;content=$content;bom=$bom}
}
$stamp=Get-Date -Format "yyyyMMdd_HHmmss";$BackupPath=Join-Path $env:USERPROFILE "Zomboid\B42_23_Compatibility_Backups\$stamp"
New-Item -ItemType Directory -Path $BackupPath -Force | Out-Null
$manifestItems=@()
foreach($i in $changed){$backup=Join-Path $BackupPath ($i.key+"_"+[IO.Path]::GetFileName($i.target)+".bak");Copy-Item -LiteralPath $i.target -Destination $backup;$manifestItems += [pscustomobject]@{key=$i.key;target=$i.target;backup=$backup}}
[pscustomobject]@{created=(Get-Date).ToString("o");workshopRoot=$WorkshopRoot;files=$manifestItems} | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $BackupPath "manifest.json") -Encoding UTF8
try{foreach($i in $changed){if($PSCmdlet.ShouldProcess($i.target,"Apply B42.23.0 edits")){Write-Text $i.target $i.content $i.bom;Write-Host "PATCHED $($i.key): $($i.target)" -ForegroundColor Green}}}
catch{foreach($m in $manifestItems){Copy-Item -LiteralPath $m.backup -Destination $m.target -Force};throw "ติดตั้งไม่สำเร็จ; คืนไฟล์ต้นฉบับแล้ว: $_"}
Write-Host "";Write-Host "Backup: $BackupPath" -ForegroundColor Cyan
Write-Host "Verify: .\Install-PZ-B42.23-Compatibility.ps1 -Action Verify" -ForegroundColor Cyan
Write-Host ('Rollback: .\Install-PZ-B42.23-Compatibility.ps1 -Action Rollback -BackupPath "'+$BackupPath+'"') -ForegroundColor Cyan
