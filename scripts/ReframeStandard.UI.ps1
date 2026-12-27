[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
. (Join-Path $PSScriptRoot 'Reframe.Standard.ps1')

$repoRoot = Get-ReframeRepoRoot
$ui = Read-ReframeJson -Path (Join-Path $repoRoot 'config\standard-ui.zh-CN.json')

[Windows.Forms.Application]::EnableVisualStyles()
$form = New-Object Windows.Forms.Form
$form.Text = [string]$ui.windowTitle
$form.ClientSize = New-Object Drawing.Size(1180, 820)
$form.MinimumSize = New-Object Drawing.Size(980, 720)
$form.StartPosition = 'CenterScreen'
$form.BackColor = [Drawing.Color]::FromArgb(247, 248, 250)
$form.Font = New-Object Drawing.Font('Microsoft YaHei UI', 10)

$intro = New-Object Windows.Forms.Label
$intro.Text = [string]$ui.intro
$intro.Location = New-Object Drawing.Point(14, 12)
$intro.Size = New-Object Drawing.Size(1150, 47)
$intro.Anchor = 'Top,Left,Right'
$intro.ForeColor = [Drawing.Color]::FromArgb(55, 65, 81)
$form.Controls.Add($intro)

$inputLabel = New-Object Windows.Forms.Label
$inputLabel.Text = [string]$ui.inputLabel
$inputLabel.Location = New-Object Drawing.Point(14, 64)
$inputLabel.Size = New-Object Drawing.Size(1150, 22)
$inputLabel.Anchor = 'Top,Left,Right'
$inputLabel.Font = New-Object Drawing.Font('Microsoft YaHei UI', 10, [Drawing.FontStyle]::Bold)
$form.Controls.Add($inputLabel)

$inputBox = New-Object Windows.Forms.TextBox
$inputBox.Location = New-Object Drawing.Point(14, 88)
$inputBox.Size = New-Object Drawing.Size(1150, 220)
$inputBox.Anchor = 'Top,Left,Right'
$inputBox.Multiline = $true
$inputBox.AcceptsReturn = $true
$inputBox.ScrollBars = 'Vertical'
$inputBox.Font = New-Object Drawing.Font('Microsoft YaHei UI', 11)
$inputBox.BackColor = [Drawing.Color]::White
$form.Controls.Add($inputBox)

$runButton = New-Object Windows.Forms.Button
$runButton.Text = [string]$ui.run
$runButton.Location = New-Object Drawing.Point(14, 318)
$runButton.Size = New-Object Drawing.Size(210, 38)
$runButton.BackColor = [Drawing.Color]::FromArgb(37, 99, 235)
$runButton.ForeColor = [Drawing.Color]::White
$runButton.FlatStyle = 'Flat'
$runButton.FlatAppearance.BorderSize = 0
$form.Controls.Add($runButton)

$copyButton = New-Object Windows.Forms.Button
$copyButton.Text = [string]$ui.copy
$copyButton.Location = New-Object Drawing.Point(234, 318)
$copyButton.Size = New-Object Drawing.Size(140, 38)
$copyButton.Enabled = $false
$form.Controls.Add($copyButton)

$clearButton = New-Object Windows.Forms.Button
$clearButton.Text = [string]$ui.clear
$clearButton.Location = New-Object Drawing.Point(384, 318)
$clearButton.Size = New-Object Drawing.Size(110, 38)
$form.Controls.Add($clearButton)

$onlineCheckBox = New-Object Windows.Forms.CheckBox
$onlineCheckBox.Text = [string]$ui.onlineCheckbox
$onlineCheckBox.Location = New-Object Drawing.Point(508, 322)
$onlineCheckBox.Size = New-Object Drawing.Size(540, 30)
$onlineCheckBox.FlatStyle = 'System'
$onlineCheckBox.Checked = $false
$onlineCheckBox.Font = New-Object Drawing.Font('Microsoft YaHei UI', 9)
$form.Controls.Add($onlineCheckBox)

$closeButton = New-Object Windows.Forms.Button
$closeButton.Text = [string]$ui.close
$closeButton.Location = New-Object Drawing.Point(1064, 318)
$closeButton.Size = New-Object Drawing.Size(100, 38)
$closeButton.Anchor = 'Top,Right'
$form.Controls.Add($closeButton)

$statusLabel = New-Object Windows.Forms.Label
$statusLabel.Text = [string]$ui.statusIdle
$statusLabel.Location = New-Object Drawing.Point(14, 364)
$statusLabel.Size = New-Object Drawing.Size(1150, 28)
$statusLabel.Anchor = 'Top,Left,Right'
$statusLabel.AutoEllipsis = $true
$statusLabel.ForeColor = [Drawing.Color]::FromArgb(75, 85, 99)
$form.Controls.Add($statusLabel)

$outputLabel = New-Object Windows.Forms.Label
$outputLabel.Text = [string]$ui.outputLabel
$outputLabel.Location = New-Object Drawing.Point(14, 402)
$outputLabel.Size = New-Object Drawing.Size(1150, 22)
$outputLabel.Anchor = 'Top,Left,Right'
$outputLabel.Font = New-Object Drawing.Font('Microsoft YaHei UI', 10, [Drawing.FontStyle]::Bold)
$form.Controls.Add($outputLabel)

$outputBox = New-Object Windows.Forms.TextBox
$outputBox.Location = New-Object Drawing.Point(14, 426)
$outputBox.Size = New-Object Drawing.Size(1150, 334)
$outputBox.Anchor = 'Top,Bottom,Left,Right'
$outputBox.Multiline = $true
$outputBox.ReadOnly = $true
$outputBox.ScrollBars = 'Vertical'
$outputBox.WordWrap = $true
$outputBox.Font = New-Object Drawing.Font('Microsoft YaHei UI', 10.5)
$outputBox.BackColor = [Drawing.Color]::White
$form.Controls.Add($outputBox)

$footer = New-Object Windows.Forms.Label
$footer.Text = [string]$ui.footer
$footer.Location = New-Object Drawing.Point(14, 780)
$footer.Size = New-Object Drawing.Size(1150, 24)
$footer.Anchor = 'Bottom,Left,Right'
$footer.ForeColor = [Drawing.Color]::FromArgb(100, 116, 139)
$form.Controls.Add($footer)

$samplePath = Join-Path $repoRoot 'examples\sample-input.txt'
if (Test-Path -LiteralPath $samplePath) {
    $inputBox.Text = [IO.File]::ReadAllText($samplePath, [Text.Encoding]::UTF8).Trim()
}

$runButton.Add_Click({
    if ([string]::IsNullOrWhiteSpace($inputBox.Text)) {
        $statusLabel.Text = [string]$ui.statusEmpty
        $statusLabel.ForeColor = [Drawing.Color]::FromArgb(180, 83, 9)
        return
    }

    $runButton.Enabled = $false
    $copyButton.Enabled = $false
    $onlineCheckBox.Enabled = $false
    $statusLabel.Text = [string]$ui.statusRunning
    $statusLabel.ForeColor = [Drawing.Color]::FromArgb(180, 83, 9)
    $form.Cursor = [Windows.Forms.Cursors]::WaitCursor
    $statusLabel.Refresh()
    [Windows.Forms.Application]::DoEvents()

    try {
        $result = Get-ReframeStandardResult -InputText $inputBox.Text
        $cancelledOnline = $false
        if ($result.Mode -eq 'none' -and $onlineCheckBox.Checked) {
            $statusLabel.Text = [string]$ui.statusGeneratingQuery
            $statusLabel.Refresh()
            [Windows.Forms.Application]::DoEvents()
            $webQuery = Get-ReframeWebSearchQuery -InputText $inputBox.Text
            $confirmText = [string]::Format([string]$ui.confirmOnlineBody, [string]$webQuery.Query)
            $choice = [Windows.Forms.MessageBox]::Show(
                $confirmText,
                [string]$ui.confirmOnlineTitle,
                [Windows.Forms.MessageBoxButtons]::YesNo,
                [Windows.Forms.MessageBoxIcon]::Question,
                [Windows.Forms.MessageBoxDefaultButton]::Button2)
            if ($choice -eq [Windows.Forms.DialogResult]::Yes) {
                $statusLabel.Text = [string]$ui.statusOnlineSearching
                $statusLabel.Refresh()
                [Windows.Forms.Application]::DoEvents()
                $result = Get-ReframeWebFallbackResult -InputText $inputBox.Text -SearchQuery ([string]$webQuery.Query)
            }
            else {
                $cancelledOnline = $true
            }
        }
        $displayText = ([string]$result.Output).Replace("`r`n", "`n").Replace("`n", "`r`n")
        $outputBox.Text = $displayText
        $outputBox.SelectionStart = 0
        $outputBox.SelectionLength = 0
        $copyButton.Enabled = $true
        if ($cancelledOnline) {
            $statusLabel.Text = [string]$ui.statusOnlineCancelled
            $statusLabel.ForeColor = [Drawing.Color]::FromArgb(180, 83, 9)
        }
        else {
            switch ([string]$result.Mode) {
                'local' {
                    $termNames = @($result.RetrievedTerms) -join ', '
                    $statusLabel.Text = [string]::Format([string]$ui.statusDone, $result.ElapsedSeconds, $result.PromptTokens, $result.OutputTokens, $termNames)
                    $statusLabel.ForeColor = [Drawing.Color]::FromArgb(21, 128, 61)
                }
                'web' {
                    $sourceCount = @($result.WebSources).Count
                    $statusLabel.Text = [string]::Format([string]$ui.statusWebDone, $result.ElapsedSeconds, $sourceCount, $result.PromptTokens, $result.OutputTokens, [string]$result.SearchQuery)
                    $statusLabel.ForeColor = [Drawing.Color]::FromArgb(21, 128, 61)
                }
                'web-unavailable' {
                    $statusLabel.Text = [string]$ui.statusWebUnavailable
                    $statusLabel.ForeColor = [Drawing.Color]::FromArgb(180, 83, 9)
                }
                default {
                    $statusLabel.Text = [string]$ui.statusNoMatch
                    $statusLabel.ForeColor = [Drawing.Color]::FromArgb(180, 83, 9)
                }
            }
        }
    }
    catch {
        $statusLabel.Text = [string]::Format([string]$ui.statusError, $_.Exception.Message)
        $statusLabel.ForeColor = [Drawing.Color]::FromArgb(185, 28, 28)
        [void][Windows.Forms.MessageBox]::Show($_.Exception.Message, [string]$ui.windowTitle, [Windows.Forms.MessageBoxButtons]::OK, [Windows.Forms.MessageBoxIcon]::Warning)
    }
    finally {
        $runButton.Enabled = $true
        $onlineCheckBox.Enabled = $true
        $form.Cursor = [Windows.Forms.Cursors]::Default
    }
})

$copyButton.Add_Click({
    if ([string]::IsNullOrWhiteSpace($outputBox.Text)) {
        $statusLabel.Text = [string]$ui.copyEmpty
        return
    }
    try {
        [Windows.Forms.Clipboard]::SetText($outputBox.Text)
        $statusLabel.Text = [string]$ui.statusCopied
        $statusLabel.ForeColor = [Drawing.Color]::FromArgb(21, 128, 61)
    }
    catch {
        $statusLabel.Text = [string]::Format([string]$ui.statusError, $_.Exception.Message)
        $statusLabel.ForeColor = [Drawing.Color]::FromArgb(185, 28, 28)
    }
})

$clearButton.Add_Click({
    $inputBox.Text = ''
    $outputBox.Text = ''
    $copyButton.Enabled = $false
    $statusLabel.Text = [string]$ui.statusIdle
    $statusLabel.ForeColor = [Drawing.Color]::FromArgb(75, 85, 99)
    $inputBox.Focus()
})

$closeButton.Add_Click({ $form.Close() })

$form.Add_Shown({ $inputBox.Focus() })

[void]$form.ShowDialog()
