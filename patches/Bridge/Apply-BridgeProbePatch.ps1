[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$ModPath,

    [ValidateSet("Status", "Apply", "Rollback")]
    [string]$Action = "Status"
)

$ErrorActionPreference = "Stop"

$target = Join-Path $ModPath "common\media\lua\client\BridgeMain.lua"
$backup = "$target.pre-stutterpatch.bak"
$temp = "$target.stutterpatch.tmp"
$lf = ([char]10).ToString()
$crlf = ([char]13).ToString() + $lf

if (-not (Test-Path -LiteralPath $target -PathType Leaf)) {
    throw "BridgeMain.lua was not found: $target"
}

function Read-Target {
    $raw = [System.IO.File]::ReadAllText($target)
    $newline = if ($raw.Contains($crlf)) { $crlf } else { $lf }
    return @{
        Text = $raw.Replace($crlf, $lf)
        Newline = $newline
    }
}

function Write-Target([string]$Text, [string]$Newline) {
    $normalized = $Text.Replace($crlf, $lf).Replace($lf, $Newline)
    $encoding = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($temp, $normalized, $encoding)
    Move-Item -LiteralPath $temp -Destination $target -Force
}

$oldDefault = "Bridge.probe = Bridge.probe ~= false"
$newDefault = "Bridge.probe = Bridge.probe == true"

$oldWrapper = @'
local function timedZombieUpdate(z)
    local t0 = probeT()
    Bridge.onZombieUpdate(z)
    probeAdd("zupd", t0, probeT())
    if Bridge.probe and Bridge.every(300) then pcall(Bridge.probeFlush) end
end
'@

$newWrapper = @'
local function timedZombieUpdate(z)
    -- The probe is diagnostic only. Keep the normal zombie-update path free of clock calls.
    if not Bridge.probe then
        Bridge.onZombieUpdate(z)
        return
    end
    local t0 = probeT()
    Bridge.onZombieUpdate(z)
    probeAdd("zupd", t0, probeT())
    if Bridge.every(300) then pcall(Bridge.probeFlush) end
end
'@

$oldWrapper = $oldWrapper.Replace($crlf, $lf).Trim()
$newWrapper = $newWrapper.Replace($crlf, $lf).Trim()

$state = Read-Target
$text = $state.Text
$patched = $text.Contains($newDefault) -and $text.Contains($newWrapper)
$unpatched = $text.Contains($oldDefault) -and $text.Contains($oldWrapper)

switch ($Action) {
    "Status" {
        if ($patched) {
            Write-Host "PATCHED: Bridge per-zombie probe is opt-in." -ForegroundColor Green
        }
        elseif ($unpatched) {
            Write-Host "NOT PATCHED: Bridge per-zombie probe defaults to enabled." -ForegroundColor Yellow
        }
        else {
            Write-Host "UNKNOWN SOURCE: expected Bridge source markers were not found. No changes made." -ForegroundColor Red
            exit 2
        }
        Write-Host "Target: $target"
        if (Test-Path -LiteralPath $backup) { Write-Host "Backup: $backup" }
        exit 0
    }

    "Apply" {
        if ($patched) {
            Write-Host "Already patched; no changes made."
            exit 0
        }
        if (-not $unpatched) {
            throw "Bridge source does not match the expected patch target. No changes made."
        }
        if (Test-Path -LiteralPath $backup) {
            throw "Backup already exists: $backup. Roll back first or move the backup before applying again."
        }

        Copy-Item -LiteralPath $target -Destination $backup
        try {
            $countDefault = ([regex]::Matches($text, [regex]::Escape($oldDefault))).Count
            $countWrapper = ([regex]::Matches($text, [regex]::Escape($oldWrapper))).Count
            if ($countDefault -ne 1 -or $countWrapper -ne 1) {
                throw "Expected exactly one default assignment and one timedZombieUpdate wrapper."
            }

            $text = $text.Replace($oldDefault, $newDefault)
            $text = $text.Replace($oldWrapper, $newWrapper)

            if (-not $text.Contains($newDefault) -or -not $text.Contains($newWrapper)) {
                throw "Post-edit verification failed."
            }

            Write-Target -Text $text -Newline $state.Newline

            $verify = [System.IO.File]::ReadAllText($target).Replace($crlf, $lf)
            if (-not $verify.Contains($newDefault) -or -not $verify.Contains($newWrapper)) {
                throw "Written file verification failed."
            }

            Write-Host "PATCH APPLIED: Bridge probe now defaults OFF; gameplay logic is unchanged." -ForegroundColor Green
            Write-Host "Backup: $backup"
            Write-Host "Target: $target"
        }
        catch {
            Copy-Item -LiteralPath $backup -Destination $target -Force
            if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force }
            throw
        }
        exit 0
    }

    "Rollback" {
        if (-not (Test-Path -LiteralPath $backup -PathType Leaf)) {
            throw "No backup exists to restore: $backup"
        }
        Copy-Item -LiteralPath $backup -Destination $target -Force
        Write-Host "ROLLBACK COMPLETE: original BridgeMain.lua restored." -ForegroundColor Green
        Write-Host "Backup retained at: $backup"
        exit 0
    }
}
