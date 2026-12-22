[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$InputPath,
    [Parameter(Mandatory=$true)][string]$OutputDirectory
)
$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $InputPath -PathType Leaf)) { throw "Input not found: $InputPath" }
New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
$rows = @()
Get-Content -LiteralPath $InputPath | ForEach-Object {
    if ([string]::IsNullOrWhiteSpace($_)) { return }
    try { $rows += ($_ | ConvertFrom-Json -ErrorAction Stop) }
    catch { Write-Warning "Skipping malformed JSONL row: $($_.Exception.Message)" }
}
$csv = Join-Path $OutputDirectory 'Evidence.csv'
$txt = Join-Path $OutputDirectory 'RootCauseReport.txt'
if ($rows.Count -gt 0) { $rows | Export-Csv -NoTypeInformation -Encoding UTF8 -Path $csv }
$confirmed = @($rows | Where-Object evidence -eq 'CONFIRMED')
$correlated = @($rows | Where-Object evidence -eq 'CORRELATED')
$trace = @($rows | Where-Object evidence -eq 'TRACE')
$lines = @(
    'VIEWPOINT ROOT CAUSE DIAGNOSTIC 2.0',
    "Generated: $(Get-Date -Format o)",
    "Input: $((Resolve-Path -LiteralPath $InputPath).Path)",
    "Total events: $($rows.Count)",
    "CONFIRMED: $($confirmed.Count)",
    "CORRELATED: $($correlated.Count)",
    "TRACE: $($trace.Count)",
    '',
    'CONFIRMED means the instrumented hook directly observed the condition; it does not automatically prove the wider mod/root cause.',
    'CORRELATED and TRACE are leads only. Missing events do not prove that a condition did not occur.',
    '',
    'Confirmed events:'
)
foreach ($r in $confirmed) { $lines += (($r | ConvertTo-Json -Compress -Depth 8)) }
$lines += ''; $lines += 'Correlated events:'
foreach ($r in $correlated) { $lines += (($r | ConvertTo-Json -Compress -Depth 8)) }
$lines += ''; $lines += 'Trace events:'
foreach ($r in $trace) { $lines += (($r | ConvertTo-Json -Compress -Depth 8)) }
$lines | Set-Content -LiteralPath $txt -Encoding UTF8
Write-Host "Events: $($rows.Count)"
Write-Host "TXT: $txt"
Write-Host "CSV: $csv"
