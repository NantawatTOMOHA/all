[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })]
    [string]$GameExe,

    [Parameter(Mandatory = $true)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })]
    [string]$AgentJar,

    [string]$ReportPath = (Join-Path $env:USERPROFILE 'Zomboid\ViewpointRootCauseRuntime.jsonl'),

    [string[]]$GameArguments = @()
)

$ErrorActionPreference = 'Stop'
$GameExe = (Resolve-Path -LiteralPath $GameExe).Path
$AgentJar = (Resolve-Path -LiteralPath $AgentJar).Path
$ReportPath = [System.IO.Path]::GetFullPath($ReportPath)

$running = Get-Process -Name 'ProjectZomboid64', 'ProjectZomboid' -ErrorAction SilentlyContinue
if ($running) {
    throw 'Project Zomboid is already running. Exit the game first; JAVA_TOOL_OPTIONS only affects a newly launched JVM.'
}

$reportDirectory = Split-Path -Parent $ReportPath
if (-not (Test-Path -LiteralPath $reportDirectory)) {
    New-Item -ItemType Directory -Path $reportDirectory -Force | Out-Null
}
if (Test-Path -LiteralPath $ReportPath) {
    Remove-Item -LiteralPath $ReportPath -Force
}

$previous = $env:JAVA_TOOL_OPTIONS
# Quote the complete -javaagent token so paths containing spaces remain one JVM option.
$env:JAVA_TOOL_OPTIONS = '-javaagent:"{0}={1}"' -f $AgentJar, $ReportPath

try {
    Write-Host '[ViewpointRootCause] Launching a new game process with the diagnostic agent.'
    Write-Host "[ViewpointRootCause] Report: $ReportPath"
    Start-Process -FilePath $GameExe -ArgumentList $GameArguments -WorkingDirectory (Split-Path -Parent $GameExe) -Wait
}
finally {
    $env:JAVA_TOOL_OPTIONS = $previous
}

if (Test-Path -LiteralPath $ReportPath) {
    Write-Host "[ViewpointRootCause] Report created: $ReportPath"
    Select-String -LiteralPath $ReportPath -Pattern 'class_instrumented|array_store_failure|instrumentation_error'
} else {
    Write-Warning 'No runtime report was created. Check whether this launcher starts a JVM that honors JAVA_TOOL_OPTIONS.'
}
