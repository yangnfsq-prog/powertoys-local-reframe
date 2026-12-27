<#
.SYNOPSIS
Restores PowerToys settings from the most recent install backup.

.PARAMETER BackupDirectory
Optional path to a specific Reframe backup. Defaults to the newest backup.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File .\scripts\Uninstall-Reframe.ps1
#>
[CmdletBinding()]
param([string]$BackupDirectory)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Reframe.Common.ps1')

try {
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
}
catch {
    # Console encoding is cosmetic.
}

if (-not $BackupDirectory) {
    $BackupDirectory = Get-ReframeLatestBackup
}
if (-not $BackupDirectory) {
    throw 'No Reframe settings backup was found.'
}
if (-not (Test-Path -LiteralPath $BackupDirectory)) {
    throw "Backup directory not found: $BackupDirectory"
}

$resolved = (Resolve-Path -LiteralPath $BackupDirectory).Path
Write-Host ("Restoring PowerToys settings from: {0}" -f $resolved)

if (-not (Stop-ReframePowerToys)) {
    Write-Warning 'PowerToys did not exit cleanly; continuing after the timeout.'
}

Restore-ReframeBackup -BackupDirectory $resolved

if (-not (Start-ReframePowerToys)) {
    throw 'Settings were restored, but PowerToys did not start.'
}

Write-Host 'PowerToys settings restored. The Ollama model and downloaded files were not removed.' -ForegroundColor Green
