<#
.SYNOPSIS
Installs or updates the local Reframe provider and PowerToys custom action.

.DESCRIPTION
Checks PowerToys and Ollama, starts Ollama if needed, downloads the configured
model when missing, backs up the PowerToys settings, and updates only the
Reframe provider and action. The original PowerToys settings are restored if
the install and its smoke test fail.

.PARAMETER Model
Ollama model to use. Defaults to the model in config/reframe.json.

.PARAMETER Shortcut
Shortcut with modifiers and one letter A-Z, for example Ctrl+Alt+K.

.PARAMETER OllamaExe
Full path to ollama.exe when it is installed in a non-standard location.

.PARAMETER SkipModelPull
Fail instead of downloading a missing model.

.PARAMETER SkipSmokeTest
Skip the final PowerToys CLI rewrite test. Not recommended.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File .\scripts\Install-Reframe.ps1

.EXAMPLE
powershell -ExecutionPolicy Bypass -File .\scripts\Install-Reframe.ps1 -Shortcut Ctrl+Alt+K
#>
[CmdletBinding()]
param(
    [string]$Model,
    [string]$Shortcut,
    [string]$OllamaExe,
    [switch]$SkipModelPull,
    [switch]$SkipSmokeTest
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Reframe.Common.ps1')

try {
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
}
catch {
    # Console encoding is cosmetic; keep going in hosts that do not support it.
}

$meta = Get-ReframeMetadata
if (-not $PSBoundParameters.ContainsKey('Model')) {
    $Model = [string]$meta.model
}
if (-not $PSBoundParameters.ContainsKey('Shortcut')) {
    $Shortcut = [string]$meta.shortcut
}
$hotkey = ConvertTo-ReframeHotkey -Shortcut $Shortcut

$cli = Get-ReframePowerToysCliPath
if (-not (Test-Path -LiteralPath $cli)) {
    throw "PowerToys Advanced Paste CLI not found. Install or update PowerToys first: $cli"
}

$advancedPasteSettingsPath = Get-ReframeSettingsPath
$powerToysSettingsPath = Get-ReframeGeneralSettingsPath
if (-not (Test-Path -LiteralPath $advancedPasteSettingsPath)) {
    throw "Advanced Paste settings not found. Start PowerToys once, then run this installer again: $advancedPasteSettingsPath"
}
if (-not (Test-Path -LiteralPath $powerToysSettingsPath)) {
    throw "PowerToys settings not found. Start PowerToys once, then run this installer again: $powerToysSettingsPath"
}

$actionPrompt = [IO.File]::ReadAllText((Join-Path (Get-ReframeRepoRoot) $meta.actionPromptFile), [Text.Encoding]::UTF8).TrimEnd()
$systemPrompt = [IO.File]::ReadAllText((Join-Path (Get-ReframeRepoRoot) $meta.systemPromptFile), [Text.Encoding]::UTF8).TrimEnd()
if (-not $actionPrompt -or -not $systemPrompt) {
    throw 'Prompt files are missing or empty.'
}

$ollama = Find-ReframeOllamaExe -ExplicitPath $OllamaExe
if (-not $ollama) {
    throw 'Ollama executable was not found. Install Ollama, or pass -OllamaExe with its full path.'
}

Write-Host ("Reframe installer {0}" -f $meta.version)
Write-Host ("Ollama: {0}" -f $ollama)

if (-not (Test-ReframeOllamaApi)) {
    Write-Host 'Ollama API is not responding. Starting Ollama...'
    if (-not (Start-ReframeOllama -OllamaExe $ollama -TimeoutSeconds 35)) {
        throw 'Ollama API is still unavailable at http://127.0.0.1:11434/. Start Ollama, then run the installer again.'
    }
}

$installedModels = @(Get-ReframeOllamaModels)
if ($installedModels -notcontains $Model) {
    if ($SkipModelPull) {
        throw "Model '$Model' is not installed. Run 'ollama pull $Model' or omit -SkipModelPull."
    }
    Write-Host ("Model '{0}' is missing. Downloading with Ollama..." -f $Model)
    & $ollama pull $Model
    if ($LASTEXITCODE -ne 0) {
        throw "Ollama could not download model '$Model' (exit code $LASTEXITCODE)."
    }
    $installedModels = @(Get-ReframeOllamaModels)
    if ($installedModels -notcontains $Model) {
        throw "Ollama reported success, but model '$Model' is still missing."
    }
}
Write-Host ("Model ready: {0}" -f $Model)

$backupDir = Backup-ReframePowerToys -AdvancedPasteSettings $advancedPasteSettingsPath -PowerToysSettings $powerToysSettingsPath -Version $meta.version
Write-Host ("Settings backup: {0}" -f $backupDir)

if (-not (Stop-ReframePowerToys)) {
    Write-Warning 'PowerToys did not exit cleanly; continuing after the timeout.'
}

$newActionId = $null
$mutated = $false
try {
    $ap = Read-ReframeJson -Path $advancedPasteSettingsPath
    $general = Read-ReframeJson -Path $powerToysSettingsPath
    if (-not $ap.PSObject.Properties['properties']) {
        throw 'Unexpected Advanced Paste settings format: missing properties.'
    }
    $props = $ap.properties

    $providerId = [string]$meta.providerId
    $knownProviderIds = @($providerId) + @($meta.legacyProviderIds | ForEach-Object { [string]$_ })
    if (-not $props.PSObject.Properties['paste-ai-configuration']) {
        Set-ReframeProperty -InputObject $props -Name 'paste-ai-configuration' -Value ([pscustomobject]@{ providers = @() })
    }
    $providerConfig = $props.'paste-ai-configuration'
    if (-not $providerConfig.PSObject.Properties['providers'] -or $null -eq $providerConfig.providers) {
        Set-ReframeProperty -InputObject $providerConfig -Name 'providers' -Value @()
    }

    $keptProviders = New-Object System.Collections.Generic.List[object]
    $provider = $null
    foreach ($candidate in @($providerConfig.providers)) {
        if ($knownProviderIds -contains [string]$candidate.id) {
            if ($null -eq $provider) {
                $provider = $candidate
            }
            continue
        }
        $keptProviders.Add($candidate)
    }
    if ($null -eq $provider) {
        $provider = [pscustomobject]@{
            id = $providerId
            'service-type' = 'Ollama'
            'model-name' = $Model
            'endpoint-url' = [string]$meta.endpoint
            'api-version' = ''
            'deployment-name' = ''
            'model-path' = ''
            'system-prompt' = $systemPrompt
            'moderation-enabled' = $false
            'enable-advanced-ai' = $false
            'is-local-model' = $true
        }
    }
    else {
        Set-ReframeProperty $provider 'id' $providerId
        Set-ReframeProperty $provider 'service-type' 'Ollama'
        Set-ReframeProperty $provider 'model-name' $Model
        Set-ReframeProperty $provider 'endpoint-url' ([string]$meta.endpoint)
        Set-ReframeProperty $provider 'api-version' ''
        Set-ReframeProperty $provider 'deployment-name' ''
        Set-ReframeProperty $provider 'model-path' ''
        Set-ReframeProperty $provider 'system-prompt' $systemPrompt
        Set-ReframeProperty $provider 'moderation-enabled' $false
        Set-ReframeProperty $provider 'enable-advanced-ai' $false
        Set-ReframeProperty $provider 'is-local-model' $true
    }
    $keptProviders.Add($provider)
    Set-ReframeProperty $providerConfig 'active-provider-id' $providerId
    Set-ReframeProperty $providerConfig 'providers' @($keptProviders.ToArray())

    if (-not $props.PSObject.Properties['custom-actions'] -or $null -eq $props.'custom-actions'.value) {
        Set-ReframeProperty -InputObject $props -Name 'custom-actions' -Value ([pscustomobject]@{ value = @() })
    }
    $existingActions = @($props.'custom-actions'.value)
    $keptActions = New-Object System.Collections.Generic.List[object]
    $action = $null
    $maxActionId = 0
    foreach ($candidate in $existingActions) {
        if ([int]$candidate.id -gt $maxActionId) {
            $maxActionId = [int]$candidate.id
        }
        if ([string]$candidate.name -eq [string]$meta.name) {
            if ($null -eq $action) {
                $action = $candidate
            }
            continue
        }
        $keptActions.Add($candidate)
    }
    if ($null -eq $action) {
        $action = [pscustomobject]@{ id = ($maxActionId + 1) }
    }
    Set-ReframeProperty $action 'name' ([string]$meta.name)
    Set-ReframeProperty $action 'description' ([string]$meta.description)
    Set-ReframeProperty $action 'prompt' $actionPrompt
    Set-ReframeProperty $action 'provider-id' $providerId
    Set-ReframeProperty $action 'shortcut' $hotkey
    Set-ReframeProperty $action 'isShown' $true
    $keptActions.Add($action)
    Set-ReframeProperty $props.'custom-actions' 'value' @($keptActions.ToArray())
    $newActionId = [int]$action.id

    Set-ReframeProperty $props 'IsAIEnabled' ([pscustomobject]@{ value = $true })
    Set-ReframeProperty $props 'AutoCopySelectionForCustomActionHotkey' ([pscustomobject]@{ value = $true })
    Set-ReframeProperty $props 'ShowCustomPreview' ([pscustomobject]@{ value = $true })

    if (-not $general.PSObject.Properties['enabled'] -or $null -eq $general.enabled) {
        Set-ReframeProperty $general 'enabled' ([pscustomobject]@{})
    }
    Set-ReframeProperty $general.enabled 'AdvancedPaste' $true
    Set-ReframeProperty $general 'startup' $true

    Write-ReframeJson -Path $advancedPasteSettingsPath -Value $ap
    $mutated = $true
    Write-ReframeJson -Path $powerToysSettingsPath -Value $general

    if (-not (Start-ReframePowerToys)) {
        throw 'PowerToys did not start after writing settings.'
    }

    $providerList = (& $cli providers list 2>&1 | Out-String)
    if ($providerList -notmatch [regex]::Escape($providerId)) {
        throw "PowerToys CLI does not see provider '$providerId' after restart."
    }

    if (-not $SkipSmokeTest) {
        & (Join-Path $PSScriptRoot 'Test-Reframe.ps1') -Action ([string]$newActionId)
        if ($LASTEXITCODE -ne 0) {
            throw 'The post-install rewrite smoke test failed.'
        }
    }

    Write-Host ''
    Write-Host 'Reframe installation completed successfully.' -ForegroundColor Green
    Write-Host ("Action: {0} (id {1})" -f $meta.name, $newActionId)
    Write-Host ("Shortcut: {0}" -f $Shortcut)
    Write-Host 'Select some text in any app, press the shortcut, then confirm the preview.'
    Write-Host ("Rollback: {0}" -f (Join-Path $PSScriptRoot 'Uninstall-Reframe.ps1'))
}
catch {
    $failure = $_
    Write-Host ''
    Write-Warning ("Install failed: {0}" -f $failure.Exception.Message)
    if ($mutated -or -not (Get-Process -Name 'PowerToys' -ErrorAction SilentlyContinue)) {
        Write-Host 'Restoring the PowerToys settings backup...'
        try {
            Stop-ReframePowerToys | Out-Null
            Restore-ReframeBackup -BackupDirectory $backupDir
            Start-ReframePowerToys | Out-Null
            Write-Host 'Backup restored.'
        }
        catch {
            Write-Warning ("Rollback also failed: {0}. Backup: {1}" -f $_.Exception.Message, $backupDir)
        }
    }
    throw $failure
}
