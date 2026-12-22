[CmdletBinding()]
param(
 [Parameter(Mandatory=$true)][ValidateScript({Test-Path -LiteralPath $_ -PathType Leaf})][string]$RuntimeLog,
 [string]$WorkshopRoot = (Join-Path $env:ProgramFiles 'Steam\steamapps\workshop\content\108600'),
 [string]$ActiveModsFile = '',
 [string]$OutputPrefix = (Join-Path $env:USERPROFILE 'Zomboid\ViewpointRootCauseReport')
)
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
function Field([string]$s,[string]$n) {
 $m=[regex]::Match($s,'(?:^|;\s*)'+[regex]::Escape($n)+'=([^;]*)')
 if($m.Success){return $m.Groups[1].Value.Trim()}; return ''
}
$script:WorkshopInfoCache=@{}
function WorkshopInfo([string]$id) {
 if(!$id){return ''}
 if($script:WorkshopInfoCache.ContainsKey($id)){return $script:WorkshopInfoCache[$id]}
 $folder=Join-Path $WorkshopRoot $id
 $labels=New-Object System.Collections.Generic.List[string]
 if(Test-Path -LiteralPath $folder -PathType Container){
  $infos=Get-ChildItem -LiteralPath $folder -Filter 'mod.info' -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 20
  foreach($info in $infos){
   $name='';$modId=''
   $n=Select-String -LiteralPath $info.FullName -Pattern '^\s*name\s*=' | Select-Object -First 1
   $m=Select-String -LiteralPath $info.FullName -Pattern '^\s*id\s*=' | Select-Object -First 1
   if($n){$name=($n.Line -split '=',2)[1].Trim()}
   if($m){$modId=($m.Line -split '=',2)[1].Trim()}
   if($name -or $modId){$labels.Add("$name [$modId]")|Out-Null}
  }
 }
 $value=$labels -join '; '
 $script:WorkshopInfoCache[$id]=$value
 return $value
}
$records=New-Object System.Collections.Generic.List[object]
$bad=New-Object System.Collections.Generic.List[string]
$i=0
foreach($line in [IO.File]::ReadLines((Resolve-Path -LiteralPath $RuntimeLog).Path)){
 $i++; if([string]::IsNullOrWhiteSpace($line)){continue}
 try{$records.Add(($line|ConvertFrom-Json -ErrorAction Stop))|Out-Null}catch{$bad.Add("line $i : $line")|Out-Null}
}
$rows=New-Object System.Collections.Generic.List[object]
foreach($r in $records){
 $d=[string]$r.details; $kind=[string]$r.event; $level='TRACE'; $meaning='Runtime trace only.'
 if($kind -eq 'array_store_failure'){$level='CONFIRMED';$meaning='Exact instrumented array-store failure; asset owner is not proven.'}
 elseif($kind -eq 'class_instrumented'){$level='CONFIRMED';$meaning='Target bytecode transformed; capture activation only.'}
 elseif($kind -eq 'context'){$level='CORRELATED';$kind=Field $d 'category';$meaning='Caller-supplied context; requires exact entity/model correlation to the failing store.'}
 elseif($kind -eq 'method_context'){$level='CORRELATED';$meaning='Automatic method-entry snapshot from the Viewpoint capture chain; same-thread context, not by itself proof of the failing entity.'}
 elseif($kind -eq 'class_source'){$meaning='Resolved Java class code source; identifies the JAR providing the class, not the mod supplying the model asset.'}
 elseif($kind -eq 'instrumentation_error'){$meaning='Instrumentation failed open; this run is not proven instrumented.'}
 $asset=Field $d 'assetPath'; if(!$asset){$asset=Field $d 'pathValue'}; $wid=Field $d 'workshopId'; $source=Field $d 'source'; $sourceWid=''
 if($source -match '(?i)steamapps[\\/]workshop[\\/]content[\\/]108600[\\/](\d+)'){$sourceWid=$Matches[1]}
 if($asset -match '(?i)steamapps[\\/]workshop[\\/]content[\\/]108600[\\/](\d+)'){$pathWid=$Matches[1];if(!$wid){$wid=$pathWid};if(Test-Path -LiteralPath $asset -PathType Leaf){$level='CONFIRMED';$meaning="Recorded asset path exists under Workshop $pathWid; this does not prove it was selected by the game."}}
 $rows.Add([pscustomobject]@{Time=[string]$r.time;Level=$level;Kind=$kind;Owner=(Field $d 'owner');Method=(Field $d 'method');Descriptor=(Field $d 'descriptor');CodeSource=$source;SourceWorkshopId=$sourceWid;SourceModInfo=(WorkshopInfo $sourceWid);AssetModInfo=(WorkshopInfo $wid);EntityId=(Field $d 'entityId');CharacterClass=(Field $d 'characterClass');Role=(Field $d 'role');NPCId=(Field $d 'npcId');CompanionId=(Field $d 'companionId');Index=(Field $d 'index');ArrayCapacity=(Field $d 'capacity');SkinsCapacity=(Field $d 'skinsCapacity');ModelDataSize=(Field $d 'modelDataSize');CacheState=(Field $d 'cacheState');Operation=(Field $d 'operation');ModelScript=(Field $d 'modelScript');ModelScriptClass=(Field $d 'modelScriptClass');Skin=(Field $d 'skin');SkinningDataClass=(Field $d 'skinningDataClass');AssetPath=$asset;FBXPath=(Field $d 'fbxPath');TexturePath=(Field $d 'texturePath');ModId=(Field $d 'modId');WorkshopId=$wid;Details=$d;Interpretation=$meaning})|Out-Null
}
# Enumerate duplicate relative-path candidates only when a caller supplied a relative asset path.
$duplicates=New-Object System.Collections.Generic.List[object]
foreach($row in $rows){
 $p=$row.AssetPath
 if(!$p -or [IO.Path]::IsPathRooted($p) -or !(Test-Path -LiteralPath $WorkshopRoot -PathType Container)){continue}
 $rel=$p.TrimStart('\','/')
 foreach($folder in Get-ChildItem -LiteralPath $WorkshopRoot -Directory -ErrorAction SilentlyContinue){
  $candidate=Join-Path $folder.FullName $rel
  if(Test-Path -LiteralPath $candidate -PathType Leaf){$duplicates.Add([pscustomobject]@{RelativeAsset=$rel;WorkshopId=$folder.Name;CandidatePath=$candidate;Resolution='CANDIDATE_ONLY'})|Out-Null}
 }
}
$active=@()
if($ActiveModsFile -and (Test-Path -LiteralPath $ActiveModsFile -PathType Leaf)){$active=@(Get-Content $ActiveModsFile|ForEach-Object{$_.Trim()}|Where-Object{$_ -and -not $_.StartsWith('#')})}
$hasBakedPosesHook=@($rows|Where-Object{$_.Kind -eq 'class_instrumented' -and $_.Details -match 'class=viewpoint/models/BakedPoses' -and $_.Details -match 'skinned'}).Count -gt 0
$hasArrayFailure=@($rows|Where-Object{$_.Kind -eq 'array_store_failure'}).Count -gt 0
$status=if($hasBakedPosesHook -and $hasArrayFailure){'ARRAY_STORE_CONFIRMED_OWNER_UNCONFIRMED'}elseif($hasArrayFailure){'ARRAY_STORE_EVENT_WITHOUT_VERIFIED_BAKEDPOSES_HOOK'}elseif($hasBakedPosesHook){'BAKEDPOSES_INSTRUMENTED_NO_FAILURE_CAPTURED'}else{'NO_VERIFIED_BAKEDPOSES_INSTRUMENTATION'}
$txt="$OutputPrefix.txt";$csv="$OutputPrefix.csv"
$out=New-Object System.Collections.Generic.List[string]
$out.Add('=== Viewpoint Root Cause Diagnostic 2.0 ===')
$out.Add("Generated: $([DateTimeOffset]::Now.ToString('o'))")
$out.Add("Runtime log: $RuntimeLog")
$out.Add("Records: $($records.Count); malformed lines: $($bad.Count)")
$out.Add("ROOT_CAUSE_STATUS: $status");$out.Add('')
$out.Add('=== Evidence ===')
foreach($r in $rows){$out.Add("[$($r.Level)] $($r.Kind) | $($r.Time)");$out.Add("  $($r.Details)");$out.Add("  Meaning: $($r.Interpretation)")}
$out.Add('');$out.Add('=== Duplicate asset candidates (not proof of winner) ===')
if(!$duplicates.Count){$out.Add('None found or no relative asset path supplied.')}
foreach($d in $duplicates){$out.Add("[$($d.Resolution)] $($d.RelativeAsset) => Workshop $($d.WorkshopId)")}
$out.Add('');$out.Add('=== Active mod order input ===')
if(!$active.Count){$out.Add('No explicit active-mod order file supplied.')}else{for($j=0;$j -lt $active.Count;$j++){$out.Add("$($j+1). $($active[$j])")}}
$out.Add('');$out.Add('=== Evidence rules ===')
$out.Add('CONFIRMED array-store = exact failing store; does not prove the source mod.')
$out.Add('CONFIRMED Workshop path = physical file location only; not proof the game selected it.')
$out.Add('CORRELATED context = caller supplied identity/model data; must match the failing entity.')
$out.Add('Duplicate paths are candidates. The winning override requires the actual game asset resolver result.')
if($bad.Count){$out.Add('');$out.Add('=== Malformed JSONL ===');foreach($b in $bad){$out.Add($b)}}
$out|Out-File -LiteralPath $txt -Encoding UTF8 -Force
$rows|Export-Csv -LiteralPath $csv -NoTypeInformation -Encoding UTF8
Write-Host "[ViewpointRootCause] TXT: $txt"
Write-Host "[ViewpointRootCause] CSV: $csv"
Write-Host "[ViewpointRootCause] $status"
