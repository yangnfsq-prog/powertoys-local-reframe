<#
.SYNOPSIS
Checks the PowerToys, Reframe, Ollama, and local model configuration.

.PARAMETER Fix
If Ollama is not listening, try to start the local Ollama service.

.PARAMETER Warm
Send a small local inference request to verify the model responds.

.PARAMETER OllamaExe
Full path to ollama.exe when it is installed in a non-standard location.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File .\scripts\Test-ReframeHealth.ps1 -Warm

.EXAMPLE
powershell -ExecutionPolicy Bypass -File .\scripts\Test-ReframeHealth.ps1 -Fix -Warm
#>
[CmdletBinding()]
param(
    [switch]$Fix,
    [switch]$Warm,
    [string]$OllamaExe
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Reframe.Common.ps1')

try {
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
}
catch {
    # Console encoding is cosmetic.
}

$script:checks = New-Object System.Collections.Generic.List[object]
$script:anyFailed = $false

function Add-ReframeHealthCheck {
    param(
        [string]$Name,
        [bool]$Ok,
        [string]$Detail
    )
    $script:checks.Add([pscustomobject]@{ Name = $Name; Ok = $Ok; Detail = $Detail })
    if (-not $Ok) {
        $script:anyFailed = $true
    }
    $status = 'FAIL'
    if ($Ok) {
        $status = 'OK'
    }
    Write-Host ("[{0}] {1}: {2}" -f $status, $Name, $Detail)
}

$meta = Get-ReframeMetadata
Write-Host ("Reframe health check {0}" -f $meta.version)

$cli = Get-ReframePowerToysCliPath
Add-ReframeHealthCheck -Name 'PowerToys Advanced Paste CLI' -Ok (Test-Path -LiteralPath $cli) -Detail $cli

$apPath = Get-ReframeSettingsPath
$ap = $null
if (Test-Path -LiteralPath $apPath) {
    try {
        $ap = Read-ReframeJson -Path $apPath
        Add-ReframeHealthCheck -Name 'Advanced Paste settings' -Ok $true -Detail $apPath
    }
    catch {
        Add-ReframeHealthCheck -Name 'Advanced Paste settings' -Ok $false -Detail ("Cannot parse: " + $_.Exception.Message)
    }
}
else {
    Add-ReframeHealthCheck -Name 'Advanced Paste settings' -Ok $false -Detail ("Not found: " + $apPath)
}

$provider = $null
$action = $null
if ($null -ne $ap) {
    $props = $ap.properties
    $aiEnabled = $false
    if ($props.IsAIEnabled) {
        $aiEnabled = [bool]$props.IsAIEnabled.value
    }
    Add-ReframeHealthCheck -Name 'Paste with AI enabled' -Ok $aiEnabled -Detail $(if ($aiEnabled) { 'enabled' } else { 'disabled' })

    $autoCopy = $false
    if ($props.AutoCopySelectionForCustomActionHotkey) {
        $autoCopy = [bool]$props.AutoCopySelectionForCustomActionHotkey.value
    }
    Add-ReframeHealthCheck -Name 'Auto-copy selected text for action hotkey' -Ok $autoCopy -Detail $(if ($autoCopy) { 'enabled' } else { 'disabled' })

    $providerConfig = $props.'paste-ai-configuration'
    $providerId = ''
    if ($providerConfig) {
        $providerId = [string]$providerConfig.'active-provider-id'
        foreach ($candidate in @($providerConfig.providers)) {
            if ([string]$candidate.id -eq $providerId) {
                $provider = $candidate
            }
        }
    }

    $providerOk = $false
    $providerDetail = 'No active provider found.'
    if ($null -ne $provider) {
        $providerOk = ([string]$provider.'service-type' -eq 'Ollama') -and
            ([bool]$provider.'is-local-model') -and
            (-not [string]::IsNullOrWhiteSpace([string]$provider.'model-name')) -and
            (-not [string]::IsNullOrWhiteSpace([string]$provider.'endpoint-url')) -and
            (-not [string]::IsNullOrWhiteSpace([string]$provider.'system-prompt'))
        $providerDetail = ("{0} | model={1} | endpoint={2}" -f $provider.'service-type', $provider.'model-name', $provider.'endpoint-url')
    }
    Add-ReframeHealthCheck -Name 'Local Ollama provider' -Ok $providerOk -Detail $providerDetail

    foreach ($candidate in @($props.'custom-actions'.value)) {
        if ([string]$candidate.name -eq [string]$meta.name) {
            $action = $candidate
        }
    }
    $actionOk = $false
    $actionDetail = 'Action not found.'
    if ($null -ne $action) {
        $actionOk = (-not [string]::IsNullOrWhiteSpace([string]$action.prompt)) -and
            ([int]$action.shortcut.code -gt 0) -and
            ([string]$action.'provider-id' -eq [string]$provider.id) -and
            ([bool]$action.isShown)
        $actionDetail = ("id={0} | provider={1} | keyCode={2}" -f $action.id, $action.'provider-id', $action.shortcut.code)
    }
    Add-ReframeHealthCheck -Name 'Reframe custom action' -Ok $actionOk -Detail $actionDetail

    if ($props.ShowCustomPreview) {
        # Preview is recommended but the setup still works without it.
        Add-ReframeHealthCheck -Name 'Preview before paste' -Ok $true -Detail ("enabled=" + [bool]$props.ShowCustomPreview.value + " (recommended enabled)")
    }
}

$ollama = $null
try {
    $ollama = Find-ReframeOllamaExe -ExplicitPath $OllamaExe
}
catch {
    $ollama = $null
}
Add-ReframeHealthCheck -Name 'Ollama executable' -Ok ($null -ne $ollama) -Detail $(if ($ollama) { $ollama } else { 'not found' })

$apiOk = Test-ReframeOllamaApi
if (-not $apiOk -and $Fix -and $ollama) {
    Write-Host 'Ollama API is unavailable. -Fix is starting it...'
    $apiOk = Start-ReframeOllama -OllamaExe $ollama -TimeoutSeconds 35
}
$apiDetail = 'http://127.0.0.1:11434/api/tags'
if (-not $apiOk) {
    $apiDetail = 'unreachable at http://127.0.0.1:11434/api/tags'
}
Add-ReframeHealthCheck -Name 'Ollama API' -Ok $apiOk -Detail $apiDetail

$modelName = ''
if ($null -ne $provider) {
    $modelName = [string]$provider.'model-name'
}
else {
    $modelName = [string]$meta.model
}
if ($apiOk -and $modelName) {
    $models = @(Get-ReframeOllamaModels)
    $modelOk = $models -contains $modelName
    $detail = $modelName
    if (-not $modelOk) {
        $detail = ("{0} not installed; available: {1}" -f $modelName, ($models -join ', '))
    }
    Add-ReframeHealthCheck -Name 'Local model' -Ok $modelOk -Detail $detail
}
else {
    Add-ReframeHealthCheck -Name 'Local model' -Ok $false -Detail 'Skipped because API or model name is unavailable.'
}

if ($Warm -and $apiOk -and $modelName) {
    try {
        $watch = [Diagnostics.Stopwatch]::StartNew()
        $payload = @{
            model = $modelName
            stream = $false
            think = $false
            messages = @(@{ role = 'user'; content = 'Reply with exactly OK.' })
            options = @{ num_predict = 4 }
        } | ConvertTo-Json -Depth 10 -Compress
        $body = [Text.Encoding]::UTF8.GetBytes($payload)
        $response = Invoke-RestMethod -Uri 'http://127.0.0.1:11434/api/chat' -Method Post -ContentType 'application/json; charset=utf-8' -Body $body -TimeoutSec 90
        $watch.Stop()
        $reply = [string]$response.message.content
        Add-ReframeHealthCheck -Name 'Warm-up inference' -Ok (-not [string]::IsNullOrWhiteSpace($reply)) -Detail ("{0:F1}s | reply={1}" -f $watch.Elapsed.TotalSeconds, $reply.Trim())
    }
    catch {
        Add-ReframeHealthCheck -Name 'Warm-up inference' -Ok $false -Detail $_.Exception.Message
    }
}

if ($script:anyFailed) {
    Write-Host ''
    Write-Host 'Some checks failed.' -ForegroundColor Red
    if (-not $Fix) {
        Write-Host 'If Ollama is simply not running, try:'
        Write-Host '  powershell -ExecutionPolicy Bypass -File .\scripts\Test-ReframeHealth.ps1 -Fix -Warm'
    }
    else {
        Write-Host 'If the service or model is still missing, run scripts\Install-Reframe.ps1 or inspect Ollama logs.'
    }
    exit 1
}

Write-Host ''
Write-Host 'All checks passed.' -ForegroundColor Green
if (-not $Warm) {
    Write-Host 'Tip: add -Warm to verify a real local model response.'
}
exit 0
