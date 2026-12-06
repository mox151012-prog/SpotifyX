$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$scriptPath = Join-Path $repoRoot 'SpotifyX.ps1'
$originalLocal = $env:LOCALAPPDATA
$originalRoaming = $env:APPDATA
$temp = Join-Path ([IO.Path]::GetTempPath()) ("SpotifyX-Test-" + [guid]::NewGuid().ToString('N'))

try {
    $env:LOCALAPPDATA = Join-Path $temp 'Local'
    $env:APPDATA = Join-Path $temp 'Roaming'
    $localSpotify = Join-Path $env:LOCALAPPDATA 'Spotify'
    $roamingSpotify = Join-Path $env:APPDATA 'Spotify'
    New-Item -ItemType Directory -Path $localSpotify,$roamingSpotify -Force | Out-Null

    $localPrefs = Join-Path $localSpotify 'prefs'
    $roamingPrefs = Join-Path $roamingSpotify 'prefs'
    Set-Content -LiteralPath $localPrefs -Value 'local-original' -NoNewline
    Set-Content -LiteralPath $roamingPrefs -Value 'roaming-original' -NoNewline

    $tokens = $null
    $parseErrors = $null
    [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$parseErrors) | Out-Null
    if ($parseErrors.Count -gt 0) {
        throw ("PowerShell parse errors: " + ($parseErrors | Out-String))
    }

    $localBeforeInspection = Get-FileHash -LiteralPath $localPrefs -Algorithm SHA256
    $roamingBeforeInspection = Get-FileHash -LiteralPath $roamingPrefs -Algorithm SHA256
    & $scriptPath -Mode Audit | Out-Null
    & $scriptPath -Mode Compatibility | Out-Null
    if ((Get-FileHash -LiteralPath $localPrefs -Algorithm SHA256).Hash -ne $localBeforeInspection.Hash) {
        throw 'Read-only inspection changed the local preferences file.'
    }
    if ((Get-FileHash -LiteralPath $roamingPrefs -Algorithm SHA256).Hash -ne $roamingBeforeInspection.Hash) {
        throw 'Read-only inspection changed the roaming preferences file.'
    }
    $reports = Join-Path $env:LOCALAPPDATA 'SpotifyX\Reports'
    if (-not (Get-ChildItem -LiteralPath $reports -Filter 'compatibility-*.json')) {
        throw 'Compatibility inspection did not create a JSON report.'
    }
    $reports = Join-Path $env:LOCALAPPDATA 'SpotifyX\Reports'
    if (-not (Get-ChildItem -LiteralPath $reports -Filter 'audit-*.json')) {
        throw 'Audit did not create a JSON report.'
    }

    & $scriptPath -Mode Backup | Out-Null
    $backupRoot = Join-Path $env:LOCALAPPDATA 'SpotifyX\Backups'
    $backup = Get-ChildItem -LiteralPath $backupRoot -Directory | Select-Object -First 1
    if (-not $backup) { throw 'Backup folder was not created.' }
    if ($backup.Name -notmatch '^\d{8}-\d{6}-\d{3}
    Set-Content -LiteralPath $localPrefs -Value 'local-changed' -NoNewline
    Set-Content -LiteralPath $roamingPrefs -Value 'roaming-changed' -NoNewline

    # A modified backup payload must be rejected without touching live preferences.
    $manifestPath = Join-Path $backup.FullName 'manifest.json'
    $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    $localEntry = $manifest.Files | Where-Object { $_.BackupFile -eq 'Local-prefs' } | Select-Object -First 1
    $localBackupFile = Join-Path $backup.FullName 'Local-prefs'
    $goodBackupPayload = Get-Content -LiteralPath $localBackupFile -Raw
    Set-Content -LiteralPath $localBackupFile -Value 'tampered-payload' -NoNewline
    $tamperRejected = $false
    try {
        & $scriptPath -Mode Restore -BackupId $backup.Name
    } catch {
        $tamperRejected = $true
    }
    if (-not $tamperRejected) { throw 'Restore accepted a tampered backup payload.' }
    if ((Get-Content -LiteralPath $localPrefs -Raw) -ne 'local-changed') {
        throw 'Tampered restore changed the live local preferences.'
    }
    if ((Get-Content -LiteralPath $roamingPrefs -Raw) -ne 'roaming-changed') {
        throw 'Tampered restore partially changed the live roaming preferences.'
    }
    Set-Content -LiteralPath $localBackupFile -Value $goodBackupPayload -NoNewline

    # A modified manifest must not redirect restore outside supported prefs paths.
    $sentinel = Join-Path $temp 'must-not-be-overwritten.txt'
    Set-Content -LiteralPath $sentinel -Value 'sentinel-original' -NoNewline
    $manifest.Files[0].OriginalPath = $sentinel
    $manifest | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
    $pathRejected = $false
    try {
        & $scriptPath -Mode Restore -BackupId $backup.Name
    } catch {
        $pathRejected = $true
    }
    if (-not $pathRejected) { throw 'Restore accepted an unsupported manifest destination.' }
    if ((Get-Content -LiteralPath $sentinel -Raw) -ne 'sentinel-original') {
        throw 'Malicious manifest changed the sentinel file.'
    }

    # Restore the original manifest and verify the normal restore path.
    $manifest.Files[0].OriginalPath = if ($manifest.Files[0].BackupFile -eq 'Local-prefs') { $localPrefs } else { $roamingPrefs }
    $manifest.Files[1].OriginalPath = if ($manifest.Files[1].BackupFile -eq 'Local-prefs') { $localPrefs } else { $roamingPrefs }
    $manifest | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
    & $scriptPath -Mode Restore -BackupId $backup.Name | Out-Null

    if ((Get-Content -LiteralPath $localPrefs -Raw) -ne 'local-original') {
        throw 'Local preferences were not restored.'
    }
    if ((Get-Content -LiteralPath $roamingPrefs -Raw) -ne 'roaming-original') {
        throw 'Roaming preferences were not restored.'
    }

    Write-Host 'Windows integration checks passed: parse, audit, backup, restore, tamper rejection, path traversal rejection.'
}
finally {
    $env:LOCALAPPDATA = $originalLocal
    $env:APPDATA = $originalRoaming
    if (Test-Path -LiteralPath $temp) {
        Remove-Item -LiteralPath $temp -Recurse -Force
    }
}
) {
        throw 'Backup ID did not include the expected millisecond precision.'
    }

    Set-Content -LiteralPath $localPrefs -Value 'local-changed' -NoNewline
    Set-Content -LiteralPath $roamingPrefs -Value 'roaming-changed' -NoNewline

    # A modified backup payload must be rejected without touching live preferences.
    $manifestPath = Join-Path $backup.FullName 'manifest.json'
    $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    $localEntry = $manifest.Files | Where-Object { $_.BackupFile -eq 'Local-prefs' } | Select-Object -First 1
    $localBackupFile = Join-Path $backup.FullName 'Local-prefs'
    $goodBackupPayload = Get-Content -LiteralPath $localBackupFile -Raw
    Set-Content -LiteralPath $localBackupFile -Value 'tampered-payload' -NoNewline
    $tamperRejected = $false
    try {
        & $scriptPath -Mode Restore -BackupId $backup.Name
    } catch {
        $tamperRejected = $true
    }
    if (-not $tamperRejected) { throw 'Restore accepted a tampered backup payload.' }
    if ((Get-Content -LiteralPath $localPrefs -Raw) -ne 'local-changed') {
        throw 'Tampered restore changed the live local preferences.'
    }
    if ((Get-Content -LiteralPath $roamingPrefs -Raw) -ne 'roaming-changed') {
        throw 'Tampered restore partially changed the live roaming preferences.'
    }
    Set-Content -LiteralPath $localBackupFile -Value $goodBackupPayload -NoNewline

    # A modified manifest must not redirect restore outside supported prefs paths.
    $sentinel = Join-Path $temp 'must-not-be-overwritten.txt'
    Set-Content -LiteralPath $sentinel -Value 'sentinel-original' -NoNewline
    $manifest.Files[0].OriginalPath = $sentinel
    $manifest | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
    $pathRejected = $false
    try {
        & $scriptPath -Mode Restore -BackupId $backup.Name
    } catch {
        $pathRejected = $true
    }
    if (-not $pathRejected) { throw 'Restore accepted an unsupported manifest destination.' }
    if ((Get-Content -LiteralPath $sentinel -Raw) -ne 'sentinel-original') {
        throw 'Malicious manifest changed the sentinel file.'
    }

    # Restore the original manifest and verify the normal restore path.
    $manifest.Files[0].OriginalPath = if ($manifest.Files[0].BackupFile -eq 'Local-prefs') { $localPrefs } else { $roamingPrefs }
    $manifest.Files[1].OriginalPath = if ($manifest.Files[1].BackupFile -eq 'Local-prefs') { $localPrefs } else { $roamingPrefs }
    $manifest | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
    & $scriptPath -Mode Restore -BackupId $backup.Name | Out-Null

    if ((Get-Content -LiteralPath $localPrefs -Raw) -ne 'local-original') {
        throw 'Local preferences were not restored.'
    }
    if ((Get-Content -LiteralPath $roamingPrefs -Raw) -ne 'roaming-original') {
        throw 'Roaming preferences were not restored.'
    }

    Write-Host 'Windows integration checks passed: parse, audit, backup, restore, tamper rejection, path traversal rejection.'
}
finally {
    $env:LOCALAPPDATA = $originalLocal
    $env:APPDATA = $originalRoaming
    if (Test-Path -LiteralPath $temp) {
        Remove-Item -LiteralPath $temp -Recurse -Force
    }
}
