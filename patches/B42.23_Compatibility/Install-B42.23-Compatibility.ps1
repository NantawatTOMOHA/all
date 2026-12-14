[CmdletBinding()]
param([ValidateSet('Install','Rollback')][string]$Action='Install',[string]$BackupPath)
$ErrorActionPreference='Stop'
$Workshop='D:\steam\steamapps\workshop\content\108600'
if(-not(Test-Path -LiteralPath $Workshop)){throw "Workshop folder not found: $Workshop"}
$Files=@(
'3727753275\mods\buildable-garage-doors\common\media\lua\client\BGD_Main.lua',
'3809306528\mods\Viewpoint\42\media\lua\client\Viewpoint_Build.lua',
'3815631078\mods\ViewpointConstruction\42\media\lua\client\VC_Construction.lua'
)
if($Action -eq 'Rollback'){
 if(-not $BackupPath -or -not(Test-Path -LiteralPath $BackupPath)){throw 'Provide a valid -BackupPath'}
 foreach($r in $Files){$b=Join-Path $BackupPath $r;$t=Join-Path $Workshop $r;if(Test-Path -LiteralPath $b){Copy-Item -LiteralPath $b -Destination $t -Force;Write-Host "RESTORED $r" -ForegroundColor Green}}
 exit
}
$BackupPath=Join-Path $env:USERPROFILE ("Zomboid\B42.23_Compatibility_Backup_"+(Get-Date -Format 'yyyyMMdd_HHmmss'))
New-Item -ItemType Directory -Path $BackupPath -Force|Out-Null
foreach($r in $Files){
 $s=Join-Path $PSScriptRoot (Join-Path 'Workshop' $r);$t=Join-Path $Workshop $r;$b=Join-Path $BackupPath $r
 if(-not(Test-Path -LiteralPath $s)){throw "Patch file missing: $s"};if(-not(Test-Path -LiteralPath $t)){throw "Workshop file missing: $t"}
 New-Item -ItemType Directory -Path (Split-Path -Parent $b) -Force|Out-Null
 Copy-Item -LiteralPath $t -Destination $b -Force;Copy-Item -LiteralPath $s -Destination $t -Force
 if((Get-FileHash $s -Algorithm SHA256).Hash -ne (Get-FileHash $t -Algorithm SHA256).Hash){throw "Verification failed: $r"}
 Write-Host "PATCHED $r" -ForegroundColor Green
}
Write-Host "INSTALL COMPLETE. Backup: $BackupPath" -ForegroundColor Green
