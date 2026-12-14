[CmdletBinding()]
param(
    [ValidateSet('Install','Rollback')]
    [string]$Action = 'Install',
    [string]$BackupPath
)
$ErrorActionPreference = 'Stop'
$Workshop = 'D:\steam\steamapps\workshop\content\108600'
if (-not (Test-Path -LiteralPath $Workshop)) { throw "Workshop folder not found: $Workshop" }

$targets = @(
    @{ Path='3727753275\mods\buildable-garage-doors\common\media\lua\client\BGD_Main.lua'; Kind='BGD' },
    @{ Path='3809306528\mods\Viewpoint\42\media\lua\client\Viewpoint_Build.lua'; Kind='Viewpoint' },
    @{ Path='3815631078\mods\ViewpointConstruction\42\media\lua\client\VC_Construction.lua'; Kind='Construction' }
)

function Replace-ExactOnce([string]$Text, [string]$Old, [string]$New, [string]$Label) {
    $Old = $Old -replace "`r`n", "`n"
    $New = $New -replace "`r`n", "`n"
    $count = ([regex]::Matches($Text, [regex]::Escape($Old))).Count
    if ($count -ne 1) { throw "$Label: expected one source match, found $count. No file was changed." }
    return $Text.Replace($Old, $New)
}

function Get-PatchedText([string]$Text, [string]$Kind) {
    $nl = "`n"
    $Text = $Text -replace "`r`n", "`n"
    $helper = @'
local function getDoTileBuildingEvent()
    if Events and Events.OnDoTileBuilding2 then
        return Events.OnDoTileBuilding2
    end
    if Events and LuaEventManager and LuaEventManager.AddEvent then
        local ok, event = pcall(function()
            return LuaEventManager.AddEvent("OnDoTileBuilding2")
        end)
        if ok and event then
            Events.OnDoTileBuilding2 = event
            return event
        end
    end
    return nil
end

'@
    if ($Kind -eq 'BGD') {
        $marker = 'local BGDHelpers = require "BGD_Helpers"' + $nl
        $Text = Replace-ExactOnce $Text $marker ($marker + $helper) 'BGD helper insertion'
        $old = @'
  Events.OnDoTileBuilding2.Add(function(cursor, bRender, x, y, z, square)
    if not bRender or not BGDHelpers.IsGarageDoorCursor(cursor) then return end

    if not cursor then return end
    cursor:setGarageSize(BuildableGarageDoor.size)
  end)
'@
        $new = @'
  local buildEvent = getDoTileBuildingEvent()
  if buildEvent and buildEvent.Add then
    buildEvent.Add(function(cursor, bRender, x, y, z, square)
      if not cursor or not bRender then return end
      if not BGDHelpers.IsGarageDoorCursor(cursor) then return end
      cursor:setGarageSize(BuildableGarageDoor.size)
    end)
  else
    print("[Buildable Garage Doors] ERROR: OnDoTileBuilding2 event unavailable; build-size hook not registered")
  end
'@
        $Text = Replace-ExactOnce $Text $old $new 'BGD event registration'
    }
    elseif ($Kind -eq 'Viewpoint') {
        $marker = 'local function driveOnly(cursor, isRender, x, y, z, square)' + $nl
        $Text = Replace-ExactOnce $Text $marker ($helper + $marker) 'Viewpoint helper insertion'
        $old = @'
        Events.OnDoTileBuilding2.Remove(DoTileBuilding)
        Events.OnDoTileBuilding2.Remove(driveOnly)
        Events.OnDoTileBuilding2.Add(driveOnly)
'@
        $new = @'
        local buildEvent = getDoTileBuildingEvent()
        if buildEvent and buildEvent.Remove and buildEvent.Add then
            buildEvent.Remove(DoTileBuilding)
            buildEvent.Remove(driveOnly)
            buildEvent.Add(driveOnly)
        else
            print("[Viewpoint] ERROR: OnDoTileBuilding2 event unavailable; build cursor hook not installed")
        end
'@
        $Text = Replace-ExactOnce $Text $old $new 'Viewpoint event replacement'
    }
    elseif ($Kind -eq 'Construction') {
        $marker = 'local function install()' + $nl
        $Text = Replace-ExactOnce $Text $marker ($helper + $marker) 'Visible Construction helper insertion'
        $old = @'
    original = DoTileBuilding
    Events.OnDoTileBuilding2.Remove(original)
    Events.OnDoTileBuilding2.Add(gameDoTileBuilding)
'@
        $new = @'
    local buildEvent = getDoTileBuildingEvent()
    if not (buildEvent and buildEvent.Remove and buildEvent.Add) then
        print("[Visible Construction] ERROR: OnDoTileBuilding2 event unavailable; construction hook not installed")
        return
    end
    original = DoTileBuilding
    buildEvent.Remove(original)
    buildEvent.Add(gameDoTileBuilding)
'@
        $Text = Replace-ExactOnce $Text $old $new 'Visible Construction event replacement'
    }
    return $Text
}

if ($Action -eq 'Rollback') {
    if (-not $BackupPath -or -not (Test-Path -LiteralPath $BackupPath)) { throw 'Supply a valid -BackupPath.' }
    foreach ($item in $targets) {
        $backup = Join-Path $BackupPath $item.Path
        $target = Join-Path $Workshop $item.Path
        if (Test-Path -LiteralPath $backup) {
            Copy-Item -LiteralPath $backup -Destination $target -Force
            Write-Host "RESTORED $($item.Path)" -ForegroundColor Green
        }
    }
    exit 0
}

$prepared = @()
foreach ($item in $targets) {
    $target = Join-Path $Workshop $item.Path
    if (-not (Test-Path -LiteralPath $target)) { throw "Workshop source missing: $target" }
    $original = [IO.File]::ReadAllText($target)
    $patched = Get-PatchedText $original $item.Kind
    if ($patched -eq $original) { throw "Patch produced no change: $($item.Path)" }
    $prepared += [pscustomobject]@{ Path=$item.Path; Target=$target; Original=$original; Patched=$patched }
}
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$BackupPath = Join-Path $env:USERPROFILE "Zomboid\B42.23_Compatibility_Backup_$stamp"
foreach ($item in $prepared) {
    $backup = Join-Path $BackupPath $item.Path
    New-Item -ItemType Directory -Path (Split-Path -Parent $backup) -Force | Out-Null
    [IO.File]::WriteAllText($backup, $item.Original, (New-Object System.Text.UTF8Encoding($false)))
}
foreach ($item in $prepared) {
    [IO.File]::WriteAllText($item.Target, $item.Patched, (New-Object System.Text.UTF8Encoding($false)))
    $written = [IO.File]::ReadAllText($item.Target)
    if ($written -ne $item.Patched) { throw "Post-write verification failed: $($item.Path)" }
    Write-Host "PATCHED $($item.Path)" -ForegroundColor Green
}
Write-Host "INSTALL COMPLETE. Backup: $BackupPath" -ForegroundColor Green
Write-Host 'No save files were changed.'
