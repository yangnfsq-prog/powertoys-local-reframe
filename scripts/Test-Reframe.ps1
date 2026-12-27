[CmdletBinding()]
param(
    [string]$Action = '1',
    [string]$InputFile
)

$ErrorActionPreference = 'Stop'

$cli = Join-Path $env:LOCALAPPDATA 'PowerToys\bin\PowerToys.AdvancedPaste.CLI.exe'
if (-not (Test-Path -LiteralPath $cli)) {
    throw "PowerToys Advanced Paste CLI was not found: $cli"
}

$repoRoot = Split-Path $PSScriptRoot -Parent
if (-not $InputFile) {
    $InputFile = Join-Path $repoRoot 'examples\sample-input.txt'
}

$text = [IO.File]::ReadAllText($InputFile, [Text.Encoding]::UTF8)
$temp = Join-Path ([IO.Path]::GetTempPath()) ('reframe-test-' + [guid]::NewGuid().ToString('N') + '.txt')
[IO.File]::WriteAllText($temp, $text, [Text.UTF8Encoding]::new($false))

try {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $raw = & $cli transform --custom-action $Action --input $temp --stdout --json 2>&1
    $exitCode = $LASTEXITCODE
    $watch.Stop()

    if ($exitCode -ne 0) {
        throw ('PowerToys Advanced Paste failed: ' + (($raw | Out-String).Trim()))
    }

    $result = (($raw -join "`n") | ConvertFrom-Json)
    if ($result.status -ne 'success') {
        throw ('PowerToys returned an unexpected result: ' + ($raw -join "`n"))
    }

    Write-Host ('PowerToys CLI test succeeded in {0:F1} seconds.' -f $watch.Elapsed.TotalSeconds)
    Write-Output $result.output
}
finally {
    if (Test-Path -LiteralPath $temp) {
        Remove-Item -LiteralPath $temp -Force
    }
}
