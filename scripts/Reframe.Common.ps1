$script:ReframeRepoRoot = Split-Path $PSScriptRoot -Parent
$script:ReframeBackupRoot = Join-Path $env:LOCALAPPDATA 'ReframePowerToys\Backups'

function Get-ReframeRepoRoot {
    return $script:ReframeRepoRoot
}

function Read-ReframeJson {
    param([Parameter(Mandatory = $true)][string]$Path)
    $text = [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8)
    return ($text | ConvertFrom-Json)
}

function Write-ReframeJson {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)]$Value
    )
    $json = $Value | ConvertTo-Json -Depth 100 -Compress
    [IO.File]::WriteAllText($Path, $json, [Text.UTF8Encoding]::new($false))
}

function Set-ReframeProperty {
    param(
        [Parameter(Mandatory = $true)]$InputObject,
        [Parameter(Mandatory = $true)][string]$Name,
        $Value
    )
    $InputObject | Add-Member -MemberType NoteProperty -Name $Name -Value $Value -Force
}

function Get-ReframeMetadata {
    $metaPath = Join-Path $script:ReframeRepoRoot 'config\reframe.json'
    if (-not (Test-Path -LiteralPath $metaPath)) {
        throw "Missing config file: $metaPath"
    }
    return (Read-ReframeJson -Path $metaPath)
}

function Get-ReframeSettingsPath {
    return (Join-Path $env:LOCALAPPDATA 'Microsoft\PowerToys\AdvancedPaste\settings.json')
}

function Get-ReframeGeneralSettingsPath {
    return (Join-Path $env:LOCALAPPDATA 'Microsoft\PowerToys\settings.json')
}

function Get-ReframePowerToysCliPath {
    return (Join-Path $env:LOCALAPPDATA 'PowerToys\bin\PowerToys.AdvancedPaste.CLI.exe')
}

function Find-ReframeOllamaExe {
    param([string]$ExplicitPath)

    if ($ExplicitPath) {
        if (Test-Path -LiteralPath $ExplicitPath) {
            return (Resolve-Path -LiteralPath $ExplicitPath).Path
        }
        throw "Ollama executable not found: $ExplicitPath"
    }

    $candidates = New-Object System.Collections.Generic.List[string]

    foreach ($process in @(Get-Process -Name 'ollama' -ErrorAction SilentlyContinue)) {
        if ($process.Path -and (Test-Path -LiteralPath $process.Path)) {
            $candidates.Add($process.Path)
        }
    }

    $command = Get-Command 'ollama.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command -and $command.Source) {
        $candidates.Add($command.Source)
    }

    $candidates.Add((Join-Path $env:LOCALAPPDATA 'Programs\Ollama\ollama.exe'))
    $candidates.Add((Join-Path $env:ProgramFiles 'Ollama\ollama.exe'))
    $candidates.Add((Join-Path $env:LOCALAPPDATA 'Ollama\ollama.exe'))

    $registryRoots = @(
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    foreach ($entry in @(Get-ItemProperty $registryRoots -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -match '^Ollama' })) {
        if ($entry.InstallLocation) {
            $candidates.Add((Join-Path $entry.InstallLocation.TrimEnd('\') 'ollama.exe'))
        }
    }

    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate)) {
            return (Resolve-Path -LiteralPath $candidate).Path
        }
    }

    return $null
}

function Test-ReframeOllamaApi {
    try {
        $response = Invoke-RestMethod -Uri 'http://127.0.0.1:11434/api/tags' -TimeoutSec 4 -ErrorAction Stop
        return ($null -ne $response)
    }
    catch {
        return $false
    }
}

function Get-ReframeOllamaModels {
    try {
        $response = Invoke-RestMethod -Uri 'http://127.0.0.1:11434/api/tags' -TimeoutSec 4 -ErrorAction Stop
        return @($response.models | ForEach-Object { $_.name })
    }
    catch {
        return @()
    }
}

function Start-ReframeOllama {
    param(
        [Parameter(Mandatory = $true)][string]$OllamaExe,
        [int]$TimeoutSeconds = 30
    )

    if (Test-ReframeOllamaApi) {
        return $true
    }

    $modelsPath = [Environment]::GetEnvironmentVariable('OLLAMA_MODELS', 'User')
    if ($modelsPath) {
        $env:OLLAMA_MODELS = $modelsPath
    }

    $appExe = Join-Path (Split-Path $OllamaExe -Parent) 'ollama app.exe'
    if (Test-Path -LiteralPath $appExe) {
        try {
            Start-Process -FilePath $appExe -WindowStyle Hidden -ErrorAction Stop
        }
        catch {
            # Fall through to the command-line server below.
        }
    }

    $deadline = (Get-Date).AddSeconds([Math]::Max(5, [Math]::Min(8, $TimeoutSeconds)))
    while ((Get-Date) -lt $deadline) {
        if (Test-ReframeOllamaApi) {
            return $true
        }
        Start-Sleep -Milliseconds 500
    }

    if (-not (Test-ReframeOllamaApi)) {
        Start-Process -FilePath $OllamaExe -ArgumentList 'serve' -WindowStyle Hidden
    }

    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        if (Test-ReframeOllamaApi) {
            return $true
        }
        Start-Sleep -Milliseconds 500
    }
    return $false
}

function Stop-ReframePowerToys {
    $processes = @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $_.ProcessName -eq 'PowerToys' -or $_.ProcessName -like 'PowerToys.*'
    })
    foreach ($process in $processes) {
        try {
            Stop-Process -Id $process.Id -Force -ErrorAction Stop
        }
        catch {
            # The process may have already exited.
        }
    }

    $deadline = (Get-Date).AddSeconds(8)
    while ((Get-Date) -lt $deadline) {
        $remaining = @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
            $_.ProcessName -eq 'PowerToys' -or $_.ProcessName -like 'PowerToys.*'
        })
        if ($remaining.Count -eq 0) {
            return $true
        }
        Start-Sleep -Milliseconds 300
    }
    return $false
}

function Start-ReframePowerToys {
    $exe = Join-Path $env:LOCALAPPDATA 'PowerToys\PowerToys.exe'
    if (-not (Test-Path -LiteralPath $exe)) {
        throw "PowerToys executable not found: $exe"
    }

    Start-Process -FilePath $exe
    $deadline = (Get-Date).AddSeconds(20)
    $started = $false
    while ((Get-Date) -lt $deadline) {
        if (Get-Process -Name 'PowerToys' -ErrorAction SilentlyContinue) {
            $started = $true
            break
        }
        Start-Sleep -Milliseconds 500
    }
    if (-not $started) {
        return $false
    }

    Start-Sleep -Seconds 4
    return $true
}

function Backup-ReframePowerToys {
    param(
        [Parameter(Mandatory = $true)][string]$AdvancedPasteSettings,
        [Parameter(Mandatory = $true)][string]$PowerToysSettings,
        [Parameter(Mandatory = $true)][string]$Version
    )

    if (-not (Test-Path -LiteralPath $AdvancedPasteSettings)) {
        throw "Advanced Paste settings not found: $AdvancedPasteSettings"
    }
    if (-not (Test-Path -LiteralPath $PowerToysSettings)) {
        throw "PowerToys general settings not found: $PowerToysSettings"
    }

    if (-not (Test-Path -LiteralPath $script:ReframeBackupRoot)) {
        New-Item -ItemType Directory -Path $script:ReframeBackupRoot -Force | Out-Null
    }

    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $backupDir = Join-Path $script:ReframeBackupRoot ('install-' + $stamp)
    $suffix = 1
    while (Test-Path -LiteralPath $backupDir) {
        $backupDir = Join-Path $script:ReframeBackupRoot ('install-' + $stamp + '-' + $suffix)
        $suffix++
    }
    New-Item -ItemType Directory -Path $backupDir -Force | Out-Null

    Copy-Item -LiteralPath $AdvancedPasteSettings -Destination (Join-Path $backupDir 'AdvancedPaste.settings.json') -Force
    Copy-Item -LiteralPath $PowerToysSettings -Destination (Join-Path $backupDir 'PowerToys.settings.json') -Force

    $manifest = [pscustomobject]@{
        version = $Version
        createdAt = (Get-Date).ToString('o')
        advancedPasteSettings = $AdvancedPasteSettings
        powerToysSettings = $PowerToysSettings
    }
    Write-ReframeJson -Path (Join-Path $backupDir 'manifest.json') -Value $manifest
    return $backupDir
}

function Get-ReframeLatestBackup {
    if (-not (Test-Path -LiteralPath $script:ReframeBackupRoot)) {
        return $null
    }
    $backups = @(Get-ChildItem -LiteralPath $script:ReframeBackupRoot -Directory -Filter 'install-*' -ErrorAction SilentlyContinue |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'manifest.json') } |
        Sort-Object Name -Descending)
    if ($backups.Count -eq 0) {
        return $null
    }
    return $backups[0].FullName
}

function Restore-ReframeBackup {
    param([Parameter(Mandatory = $true)][string]$BackupDirectory)

    $resolved = (Resolve-Path -LiteralPath $BackupDirectory -ErrorAction Stop).Path
    $rootResolved = (Resolve-Path -LiteralPath $script:ReframeBackupRoot -ErrorAction Stop).Path.TrimEnd('\')
    if (-not $resolved.StartsWith($rootResolved + '\', [StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to restore from outside the Reframe backup directory: $resolved"
    }

    $manifestPath = Join-Path $resolved 'manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath)) {
        throw "Backup manifest not found: $manifestPath"
    }
    $manifest = Read-ReframeJson -Path $manifestPath
    $apSource = Join-Path $resolved 'AdvancedPaste.settings.json'
    $generalSource = Join-Path $resolved 'PowerToys.settings.json'
    if (-not (Test-Path -LiteralPath $apSource) -or -not (Test-Path -LiteralPath $generalSource)) {
        throw "Backup is incomplete: $resolved"
    }

    Copy-Item -LiteralPath $apSource -Destination $manifest.advancedPasteSettings -Force
    Copy-Item -LiteralPath $generalSource -Destination $manifest.powerToysSettings -Force
}

function ConvertTo-ReframeHotkey {
    param([Parameter(Mandatory = $true)][string]$Shortcut)

    $hotkey = [ordered]@{
        win = $false
        ctrl = $false
        alt = $false
        shift = $false
        code = 0
        key = ''
    }

    foreach ($rawPart in ($Shortcut -split '\+')) {
        $part = $rawPart.Trim()
        $lower = $part.ToLowerInvariant()
        if ($lower -eq 'ctrl' -or $lower -eq 'control') {
            $hotkey.ctrl = $true
        }
        elseif ($lower -eq 'alt') {
            $hotkey.alt = $true
        }
        elseif ($lower -eq 'shift') {
            $hotkey.shift = $true
        }
        elseif ($lower -eq 'win') {
            $hotkey.win = $true
        }
        elseif ($part -match '^[A-Za-z]$') {
            $hotkey.code = [int][char]$part.ToUpperInvariant()
        }
        else {
            throw "Unsupported shortcut key '$part'. Use one letter A-Z, for example Ctrl+Alt+J."
        }
    }

    if ($hotkey.code -eq 0) {
        throw "Shortcut must include one letter A-Z, for example Ctrl+Alt+J."
    }
    if (-not ($hotkey.ctrl -or $hotkey.alt -or $hotkey.shift -or $hotkey.win)) {
        throw "Shortcut must include Ctrl, Alt, Shift, or Win."
    }

    return [pscustomobject]$hotkey
}
