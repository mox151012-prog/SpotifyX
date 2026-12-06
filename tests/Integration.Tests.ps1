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

    & $scriptPath -Mode Audit | Out-Null
    $reports = Join-Path $env:LOCALAPPDATA 'SpotifyX\Reports'
    if (-not (Get-ChildItem -LiteralPath $reports -Filter 'audit-*.json')) {
        throw 'Audit did not create a JSON report.'
    }

    & $scriptPath -Mode Backup | Out-Null
    $backupRoot = Join-Path $env:LOCALAPPDATA 'SpotifyX\Backups'
    $backup = Get-ChildItem -LiteralPath $backupRoot -Directory | Select-Object -First 1
    if (-not $backup) { throw 'Backup folder was not created.' }

    Set-Content -LiteralPath $localPrefs -Value 'local-changed' -NoNewline
    Set-Content -LiteralPath $roamingPrefs -Value 'roaming-changed' -NoNewline
    & $scriptPath -Mode Restore -BackupId $backup.Name | Out-Null

    if ((Get-Content -LiteralPath $localPrefs -Raw) -ne 'local-original') {
        throw 'Local preferences were not restored.'
    }
    if ((Get-Content -LiteralPath $roamingPrefs -Raw) -ne 'roaming-original') {
        throw 'Roaming preferences were not restored.'
    }

    Write-Host 'Windows integration checks passed: parse, audit, backup, restore.'
}
finally {
    $env:LOCALAPPDATA = $originalLocal
    $env:APPDATA = $originalRoaming
    if (Test-Path -LiteralPath $temp) {
        Remove-Item -LiteralPath $temp -Recurse -Force
    }
}
