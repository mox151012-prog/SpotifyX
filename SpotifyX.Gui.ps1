[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$installRoot = Join-Path $env:LOCALAPPDATA 'Programs\SpotifyX'
$coreScript = Join-Path $installRoot 'SpotifyX.ps1'
$dataRoot = Join-Path $env:LOCALAPPDATA 'SpotifyX'
$backupRoot = Join-Path $dataRoot 'Backups'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

if (-not (Test-Path -LiteralPath $coreScript -PathType Leaf)) {
    [System.Windows.Forms.MessageBox]::Show('SpotifyX core files were not found. Run Install.ps1 again.','SpotifyX','OK','Error') | Out-Null
    exit 1
}

$form = New-Object System.Windows.Forms.Form
$form.Text = 'SpotifyX'
$form.StartPosition = 'CenterScreen'
$form.Size = New-Object System.Drawing.Size(900,680)
$form.MinimumSize = New-Object System.Drawing.Size(760,560)
$form.BackColor = [System.Drawing.Color]::FromArgb(22,25,31)
$form.ForeColor = [System.Drawing.Color]::White
$form.Font = New-Object System.Drawing.Font('Segoe UI',9)

$header = New-Object System.Windows.Forms.Label
$header.Text = 'SpotifyX'
$header.Font = New-Object System.Drawing.Font('Segoe UI Semibold',22)
$header.ForeColor = [System.Drawing.Color]::White
$header.Location = New-Object System.Drawing.Point(24,18)
$header.Size = New-Object System.Drawing.Size(300,42)
$form.Controls.Add($header)

$sub = New-Object System.Windows.Forms.Label
$sub.Text = 'A local companion for Spotify preferences, backups and recovery'
$sub.ForeColor = [System.Drawing.Color]::FromArgb(177,185,198)
$sub.Location = New-Object System.Drawing.Point(27,60)
$sub.Size = New-Object System.Drawing.Size(700,24)
$form.Controls.Add($sub)

$status = New-Object System.Windows.Forms.Label
$status.Text = 'Ready - SpotifyX runs only when you open it.'
$status.ForeColor = [System.Drawing.Color]::FromArgb(130,210,160)
$status.Location = New-Object System.Drawing.Point(27,96)
$status.Size = New-Object System.Drawing.Size(820,24)
$form.Controls.Add($status)

function New-ActionButton([string]$Text,[int]$X,[int]$Y,[int]$W=150) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $Text
    $b.Location = New-Object System.Drawing.Point($X,$Y)
    $b.Size = New-Object System.Drawing.Size($W,38)
    $b.FlatStyle = 'Flat'
    $b.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(75,85,100)
    $b.BackColor = [System.Drawing.Color]::FromArgb(43,50,61)
    $b.ForeColor = [System.Drawing.Color]::White
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $form.Controls.Add($b)
    return $b
}

$auditButton = New-ActionButton 'Run Audit' 27 137 130
$compatButton = New-ActionButton 'Compatibility' 166 137 145
$backupButton = New-ActionButton 'Create Backup' 320 137 145
$listButton = New-ActionButton 'Refresh Backups' 474 137 145

$backupLabel = New-Object System.Windows.Forms.Label
$backupLabel.Text = 'Available backups'
$backupLabel.ForeColor = [System.Drawing.Color]::FromArgb(205,212,222)
$backupLabel.Location = New-Object System.Drawing.Point(27,195)
$backupLabel.Size = New-Object System.Drawing.Size(180,22)
$form.Controls.Add($backupLabel)

$backupList = New-Object System.Windows.Forms.ComboBox
$backupList.Location = New-Object System.Drawing.Point(27,220)
$backupList.Size = New-Object System.Drawing.Size(440,30)
$backupList.DropDownStyle = 'DropDownList'
$backupList.BackColor = [System.Drawing.Color]::FromArgb(35,40,49)
$backupList.ForeColor = [System.Drawing.Color]::White
$form.Controls.Add($backupList)

$restoreButton = New-ActionButton 'Restore Selected Backup' 480 217 190
$restoreButton.BackColor = [System.Drawing.Color]::FromArgb(90,65,45)

$restoreNote = New-Object System.Windows.Forms.Label
$restoreNote.Text = 'Restore requires Spotify to be fully closed and explicit confirmation.'
$restoreNote.ForeColor = [System.Drawing.Color]::FromArgb(225,180,130)
$restoreNote.Location = New-Object System.Drawing.Point(27,260)
$restoreNote.Size = New-Object System.Drawing.Size(800,22)
$form.Controls.Add($restoreNote)

$outputLabel = New-Object System.Windows.Forms.Label
$outputLabel.Text = 'Activity and results'
$outputLabel.ForeColor = [System.Drawing.Color]::FromArgb(205,212,222)
$outputLabel.Location = New-Object System.Drawing.Point(27,300)
$outputLabel.Size = New-Object System.Drawing.Size(200,22)
$form.Controls.Add($outputLabel)

$output = New-Object System.Windows.Forms.TextBox
$output.Location = New-Object System.Drawing.Point(27,326)
$output.Size = New-Object System.Drawing.Size(830,270)
$output.Anchor = 'Top,Bottom,Left,Right'
$output.Multiline = $true
$output.ReadOnly = $true
$output.ScrollBars = 'Vertical'
$output.WordWrap = $true
$output.BackColor = [System.Drawing.Color]::FromArgb(13,16,21)
$output.ForeColor = [System.Drawing.Color]::FromArgb(220,226,235)
$output.Font = New-Object System.Drawing.Font('Consolas',9)
$form.Controls.Add($output)

$footer = New-Object System.Windows.Forms.Label
$footer.Text = 'Independent utility - does not modify Spotify application files or run in the background.'
$footer.ForeColor = [System.Drawing.Color]::FromArgb(145,155,170)
$footer.Location = New-Object System.Drawing.Point(27,610)
$footer.Size = New-Object System.Drawing.Size(820,22)
$footer.Anchor = 'Bottom,Left'
$form.Controls.Add($footer)

function Refresh-BackupList {
    $backupList.Items.Clear()
    if (Test-Path -LiteralPath $backupRoot -PathType Container) {
        $folders = Get-ChildItem -LiteralPath $backupRoot -Directory | Where-Object { $_.Name -match '^\d{8}-\d{6}-\d{3}$' } | Sort-Object Name -Descending
        foreach ($folder in $folders) {
            $display = $folder.Name
            $manifestPath = Join-Path $folder.FullName 'manifest.json'
            if (Test-Path -LiteralPath $manifestPath -PathType Leaf) {
                try {
                    $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
                    $display += '  (' + @($manifest.Files).Count + ' files)'
                } catch { $display += '  (manifest unreadable)' }
            }
            [void]$backupList.Items.Add([pscustomobject]@{ Id=$folder.Name; Display=$display })
        }
    }
    $backupList.DisplayMember = 'Display'
    if ($backupList.Items.Count -gt 0) { $backupList.SelectedIndex = 0 }
}

function Invoke-Core([string]$Mode,[string]$SelectedBackup='') {
    $status.Text = "Running $Mode..."
    $form.UseWaitCursor = $true
    $form.Refresh()
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = Join-Path $PSHOME 'powershell.exe'
        $psi.Arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $coreScript + '" -Mode ' + $Mode
        if ($Mode -eq 'Restore') { $psi.Arguments += ' -BackupId "' + $SelectedBackup + '"' }
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $process = New-Object System.Diagnostics.Process
        $process.StartInfo = $psi
        [void]$process.Start()
        $stdout = $process.StandardOutput.ReadToEnd()
        $stderr = $process.StandardError.ReadToEnd()
        $process.WaitForExit()
        $result = $stdout
        if ($stderr) { $result += [Environment]::NewLine + 'ERROR:' + [Environment]::NewLine + $stderr }
        if (-not $result.Trim()) { $result = '(The command completed without additional output.)' }
        $output.Text = $result
        if ($process.ExitCode -eq 0) {
            $status.Text = "$Mode completed successfully."
            $status.ForeColor = [System.Drawing.Color]::FromArgb(130,210,160)
        } else {
            $status.Text = "$Mode reported an error. Review the output."
            $status.ForeColor = [System.Drawing.Color]::FromArgb(240,145,125)
        }
    } catch {
        $output.Text = $_.Exception.Message
        $status.Text = "$Mode could not be completed."
        $status.ForeColor = [System.Drawing.Color]::FromArgb(240,145,125)
    } finally {
        $form.UseWaitCursor = $false
        Refresh-BackupList
    }
}

$auditButton.Add_Click({ Invoke-Core 'Audit' })
$compatButton.Add_Click({ Invoke-Core 'Compatibility' })
$backupButton.Add_Click({
    $answer = [System.Windows.Forms.MessageBox]::Show('Create a local backup of supported Spotify preference files now?','Create backup','YesNo','Question')
    if ($answer -eq [System.Windows.Forms.DialogResult]::Yes) { Invoke-Core 'Backup' }
})
$listButton.Add_Click({ Refresh-BackupList; $status.Text = 'Backup list refreshed.' })
$restoreButton.Add_Click({
    if (-not $backupList.SelectedItem) {
        [System.Windows.Forms.MessageBox]::Show('No backup is selected. Create or refresh a backup first.','SpotifyX','OK','Information') | Out-Null
        return
    }
    $selected = $backupList.SelectedItem
    $answer = [System.Windows.Forms.MessageBox]::Show("Restore backup $($selected.Id)?$([Environment]::NewLine)$([Environment]::NewLine)Close Spotify completely first. SpotifyX will validate the backup and create safety copies of existing preference files. Restore is not fully atomic.",'Confirm restore','YesNo','Warning')
    if ($answer -eq [System.Windows.Forms.DialogResult]::Yes) { Invoke-Core 'Restore' $selected.Id }
})

Refresh-BackupList
$output.Text = "Welcome to SpotifyX.$([Environment]::NewLine)$([Environment]::NewLine)Choose Run Audit to inspect supported preference files. Create Backup to save a verified local copy. Restore is intentionally guarded by a confirmation step.$([Environment]::NewLine)$([Environment]::NewLine)Your reports and backups stay on this PC."
[void]$form.ShowDialog()
$form.Dispose()
