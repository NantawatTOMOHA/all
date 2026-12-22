[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$root=Join-Path ([IO.Path]::GetTempPath()) ("ViewpointRootCauseTest-"+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root -Force | Out-Null
try {
 $log=Join-Path $root 'fixture.jsonl'
 $prefix=Join-Path $root 'report'
 $events=@(
  @{time='2026-12-22T00:00:00Z';event='agent_start';details='pid=123'},
  @{time='2026-12-22T00:00:01Z';event='class_instrumented';details='class=viewpoint/models/BakedPoses; methods=skinned() '},
  @{time='2026-12-22T00:00:02Z';event='array_store_failure';details='opcode=IASTORE; capacity=4; index=5; value=17; exception=java.lang.ArrayIndexOutOfBoundsException; thread=main; threadId=1; stack=fixture.BakedPoses.skinned:10'},
  @{time='2026-12-22T00:00:03Z';event='context';details='category=character_model_provenance; entityId=42; modelScript=Base.Male; skin=Default'}
 )
 $events | ForEach-Object { $_ | ConvertTo-Json -Compress } | Set-Content -LiteralPath $log -Encoding UTF8
 $script=Join-Path $PSScriptRoot 'Build-ViewpointRootCauseReport.ps1'
 & $script -RuntimeLog $log -OutputPrefix $prefix -WorkshopRoot $root
 $txt="$prefix.txt";$csv="$prefix.csv"
 if(!(Test-Path -LiteralPath $txt) -or !(Test-Path -LiteralPath $csv)){throw 'TXT/CSV output missing'}
 $body=Get-Content -LiteralPath $txt -Raw
 if($body -notmatch 'ARRAY_STORE_CONFIRMED_OWNER_UNCONFIRMED'){throw 'Incorrect root cause status'}
 $rows=@(Import-Csv -LiteralPath $csv)
 if($rows.Count -ne 4){throw "Expected 4 CSV rows; got $($rows.Count)"}
 if(@($rows|Where-Object{$_.Level -eq 'CONFIRMED' -and $_.Kind -eq 'array_store_failure'}).Count -ne 1){throw 'Confirmed array-store row missing'}
 if(@($rows|Where-Object{$_.Level -eq 'CORRELATED' -and $_.EntityId -eq '42'}).Count -ne 1){throw 'Correlated character context row missing'}
 Write-Host 'PASS: TXT/CSV report generation and evidence-level regression.'
}
finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
