<#
.SYNOPSIS
Runs the standard Reframe prototype from the command line.

.PARAMETER InputFile
UTF-8 text file containing the requirement. Defaults to examples/sample-input.txt.

.PARAMETER OutputFile
Optional path to save the Markdown report as UTF-8.

.PARAMETER MatchLimit
Maximum number of local knowledge entries to retrieve. Default: 5.

.PARAMETER Model
Ollama model name. Defaults to config/reframe.json.

.PARAMETER OnlineFallback
When the local knowledge base has no match, generate a search query locally
and try the optional Bing RSS fallback. This sends the search query to Bing.

.PARAMETER SearchQuery
Optional explicit search query for the online fallback. Implies -OnlineFallback.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File .\scripts\Test-ReframeStandard.ps1

.EXAMPLE
powershell -ExecutionPolicy Bypass -File .\scripts\Test-ReframeStandard.ps1 -InputFile .\my-requirement.txt -OutputFile .\report.md
#>
[CmdletBinding()]
param(
    [string]$InputFile,
    [string]$OutputFile,
    [int]$MatchLimit = 5,
    [string]$Model,
    [switch]$OnlineFallback,
    [string]$SearchQuery
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Reframe.Standard.ps1')

try {
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
}
catch {
    # Console encoding is cosmetic.
}

$repoRoot = Get-ReframeRepoRoot
if (-not $InputFile) {
    $InputFile = Join-Path $repoRoot 'examples\sample-input.txt'
}
if (-not (Test-Path -LiteralPath $InputFile)) {
    throw "Input file not found: $InputFile"
}

$text = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $InputFile).Path, [Text.Encoding]::UTF8).Trim()
$request = @{ InputText = $text; MatchLimit = $MatchLimit }
if ($Model) {
    $request.Model = $Model
}
if ($OnlineFallback -or $SearchQuery) {
    $request.OnlineFallback = $true
}
if ($SearchQuery) {
    $request.SearchQuery = $SearchQuery
}
$result = Get-ReframeStandardResult @request

if ($OutputFile) {
    [IO.File]::WriteAllText($OutputFile, $result.Output, [Text.UTF8Encoding]::new($false))
    Write-Host ("Saved report: {0}" -f $OutputFile)
}
else {
    Write-Output $result.Output
}

Write-Host ''
Write-Host ("Mode: {0}" -f $result.Mode)
Write-Host ("Model: {0}" -f $result.Model)
Write-Host ("Local time: {0:F2}s" -f $result.ElapsedSeconds)
Write-Host ("Local tokens: {0} prompt + {1} output = {2}" -f $result.PromptTokens, $result.OutputTokens, ($result.PromptTokens + $result.OutputTokens))
Write-Host ("Retrieved: {0}" -f ($result.RetrievedTerms -join ' | '))
Write-Host ("Attempts: {0}" -f $result.Attempts)
if ($result.SearchQuery) {
    Write-Host ("Search query sent: {0}" -f $result.SearchQuery)
}
foreach ($source in @($result.WebSources)) {
    Write-Host ("Web source: {0} | {1}" -f $source.title, $source.url)
}
