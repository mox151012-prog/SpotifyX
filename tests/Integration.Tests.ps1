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

    # Simulate a Microsoft Store Spotify package with one root prefs file
    # and two profile prefs files. No real user profile is touched in CI.
    $storeRoot = Join-Path $env:LOCALAPPDATA 'Packages\SpotifyAB.SpotifyMusic_zpdnekdrzrea0\LocalState\Spotify'
    $storeUsers = Join-Path $storeRoot 'Users'
    $profileOne = Join-Path $storeUsers 'profile-one-user'
    $profileTwo = Join-Path $storeUsers 'profile-two-user'
    New-Item -ItemType Directory -Path $storeRoot,$profileOne,$profileTwo -Force | Out-Null
    $storeRootPrefs = Join-Path $storeRoot 'prefs'
    $storeProfileOnePrefs = Join-Path $profileOne 'prefs'
    $storeProfileTwoPrefs = Join-Path $profileTwo 'prefs'
    Set-Content -LiteralPath $storeRootPrefs -Value 'store-root-original' -NoNewline
    Set-Content -LiteralPath $storeProfileOnePrefs -Value 'store-profile-one-original' -NoNewline
    Set-Content -LiteralPath $storeProfileTwoPrefs -Value 'store-profile-two-original' -NoNewline

    $tokens = $null
    $parseErrors = $null
    [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$parseErrors) | Out-Null
    if ($parseErrors.Count -gt 0) { throw ("PowerShell parse errors: " + ($parseErrors | Out-String)) }

    $localBeforeInspection = (Get-FileHash -LiteralPath $localPrefs -Algorithm SHA256).Hash
    $roamingBeforeInspection = (Get-FileHash -LiteralPath $roamingPrefs -Algorithm SHA256).Hash
    & $scriptPath -Mode Audit | Out-Null
    & $scriptPath -Mode Compatibility | Out-Null
    if ((Get-FileHash -LiteralPath $localPrefs -Algorithm SHA256).Hash -ne $localBeforeInspection) { throw 'Read-only inspection changed local preferences.' }
    if ((Get-FileHash -LiteralPath $roamingPrefs -Algorithm SHA256).Hash -ne $roamingBeforeInspection) { throw 'Read-only inspection changed roaming preferences.' }
    $auditFile = Get-ChildItem -LiteralPath $reports -Filter 'audit-*.json' | Select-Object -First 1
    $auditData = Get-Content -LiteralPath $auditFile.FullName -Raw | ConvertFrom-Json
    if (@($auditData.BackupableFiles | Where-Object {$_ -like '*SpotifyAB.SpotifyMusic*'}).Count -ne 3) { throw 'Audit did not discover all three Microsoft Store prefs files.' }

    $reports = Join-Path $env:LOCALAPPDATA 'SpotifyX\Reports'
    if (-not (Get-ChildItem -LiteralPath $reports -Filter 'compatibility-*.json')) { throw 'Compatibility inspection did not create a JSON report.' }
    if (-not (Get-ChildItem -LiteralPath $reports -Filter 'audit-*.json')) { throw 'Audit did not create a JSON report.' }

    & $scriptPath -Mode Backup | Out-Null
    $backupRoot = Join-Path $env:LOCALAPPDATA 'SpotifyX\Backups'
    $backup = Get-ChildItem -LiteralPath $backupRoot -Directory | Select-Object -First 1
    if (-not $backup) { throw 'Backup folder was not created.' }
    if ($backup.Name -notmatch '^\d{8}-\d{6}-\d{3}
    Set-Content -LiteralPath $localPrefs -Value 'local-changed' -NoNewline
    Set-Content -LiteralPath $roamingPrefs -Value 'roaming-changed' -NoNewline

    $manifestPath = Join-Path $backup.FullName 'manifest.json'
    $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    $localBackupFile = Join-Path $backup.FullName 'Local-prefs'
    $goodBackupPayload = Get-Content -LiteralPath $localBackupFile -Raw
    Set-Content -LiteralPath $localBackupFile -Value 'tampered-payload' -NoNewline
    $tamperRejected = $false
    try { & $scriptPath -Mode Restore -BackupId $backup.Name } catch { $tamperRejected = $true }
    if (-not $tamperRejected) { throw 'Restore accepted a tampered backup payload.' }
    if ((Get-Content -LiteralPath $localPrefs -Raw) -ne 'local-changed') { throw 'Tampered restore changed live local preferences.' }
    if ((Get-Content -LiteralPath $roamingPrefs -Raw) -ne 'roaming-changed') { throw 'Tampered restore partially changed live roaming preferences.' }
    Set-Content -LiteralPath $localBackupFile -Value $goodBackupPayload -NoNewline

    $sentinel = Join-Path $temp 'must-not-be-overwritten.txt'
    Set-Content -LiteralPath $sentinel -Value 'sentinel-original' -NoNewline
    $manifest.Files[0].OriginalPath = $sentinel
    $manifest | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
    $pathRejected = $false
    try { & $scriptPath -Mode Restore -BackupId $backup.Name } catch { $pathRejected = $true }
    if (-not $pathRejected) { throw 'Restore accepted an unsupported manifest destination.' }
    if ((Get-Content -LiteralPath $sentinel -Raw) -ne 'sentinel-original') { throw 'Malicious manifest changed the sentinel file.' }

    foreach ($entry in $manifest.Files) {
        if ($entry.BackupFile -eq 'Local-prefs') { $entry.OriginalPath = $localPrefs }
        elseif ($entry.BackupFile -eq 'Roaming-prefs') { $entry.OriginalPath = $roamingPrefs }
    }
    $manifest | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
    & $scriptPath -Mode Restore -BackupId $backup.Name | Out-Null

    if ((Get-Content -LiteralPath $localPrefs -Raw) -ne 'local-original') { throw 'Local preferences were not restored.' }
    if ((Get-Content -LiteralPath $roamingPrefs -Raw) -ne 'roaming-original') { throw 'Roaming preferences were not restored.' }
    if ((Get-Content -LiteralPath $storeRootPrefs -Raw) -ne 'store-root-original') { throw 'Store root preferences were not restored.' }
    if ((Get-Content -LiteralPath $storeProfileOnePrefs -Raw) -ne 'store-profile-one-original') { throw 'Store profile one preferences were not restored.' }
    if ((Get-Content -LiteralPath $storeProfileTwoPrefs -Raw) -ne 'store-profile-two-original') { throw 'Store profile two preferences were not restored.' }

    # Exercise per-user install/uninstall only inside the isolated temporary profile.
    & (Join-Path $repoRoot 'Install.ps1') | Out-Null
    $installedScript = Join-Path $env:LOCALAPPDATA 'Programs\\SpotifyX\\SpotifyX.ps1'
    if (-not (Test-Path -LiteralPath $installedScript -PathType Leaf)) { throw 'Installer did not place SpotifyX.ps1 in the per-user program folder.' }
    & (Join-Path $repoRoot 'Uninstall.ps1') | Out-Null
    if (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'Programs\\SpotifyX')) { throw 'Uninstaller did not remove the program folder.' }
    if (-not (Test-Path -LiteralPath $backup.FullName)) { throw 'Default uninstall unexpectedly removed local backups.' }

    & (Join-Path $repoRoot 'Install.ps1') | Out-Null
    & (Join-Path $repoRoot 'Uninstall.ps1') -RemoveLocalBackups | Out-Null
    if (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'SpotifyX')) { throw 'Explicit data removal did not remove SpotifyX local data.' }

    Write-Host 'Windows integration checks passed: parse, audit, compatibility, read-only hashes, verified backup, restore, tamper rejection, path rejection, install, uninstall, and backup preservation/removal.'
}
finally {
    $env:LOCALAPPDATA = $originalLocal
    $env:APPDATA = $originalRoaming
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
}
) { throw 'Backup ID did not include the expected millisecond precision.' }
    $storeManifest = Get-Content -LiteralPath (Join-Path $backup.FullName 'manifest.json') -Raw | ConvertFrom-Json
    if (@($storeManifest.Files).Count -ne 5) { throw "Expected two desktop and three Store prefs files in backup; found $(@($storeManifest.Files).Count)." }
    foreach ($name in @('Store-root-prefs','Store-user-profile-one-user-prefs','Store-user-profile-two-user-prefs')) {
        if (-not (Test-Path -LiteralPath (Join-Path $backup.FullName $name) -PathType Leaf)) { throw "Store backup payload missing: $name" }
    }

    Set-Content -LiteralPath $localPrefs -Value 'local-changed' -NoNewline
    Set-Content -LiteralPath $roamingPrefs -Value 'roaming-changed' -NoNewline

    $manifestPath = Join-Path $backup.FullName 'manifest.json'
    $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    $localBackupFile = Join-Path $backup.FullName 'Local-prefs'
    $goodBackupPayload = Get-Content -LiteralPath $localBackupFile -Raw
    Set-Content -LiteralPath $localBackupFile -Value 'tampered-payload' -NoNewline
    $tamperRejected = $false
    try { & $scriptPath -Mode Restore -BackupId $backup.Name } catch { $tamperRejected = $true }
    if (-not $tamperRejected) { throw 'Restore accepted a tampered backup payload.' }
    if ((Get-Content -LiteralPath $localPrefs -Raw) -ne 'local-changed') { throw 'Tampered restore changed live local preferences.' }
    if ((Get-Content -LiteralPath $roamingPrefs -Raw) -ne 'roaming-changed') { throw 'Tampered restore partially changed live roaming preferences.' }
    Set-Content -LiteralPath $localBackupFile -Value $goodBackupPayload -NoNewline

    $sentinel = Join-Path $temp 'must-not-be-overwritten.txt'
    Set-Content -LiteralPath $sentinel -Value 'sentinel-original' -NoNewline
    $manifest.Files[0].OriginalPath = $sentinel
    $manifest | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
    $pathRejected = $false
    try { & $scriptPath -Mode Restore -BackupId $backup.Name } catch { $pathRejected = $true }
    if (-not $pathRejected) { throw 'Restore accepted an unsupported manifest destination.' }
    if ((Get-Content -LiteralPath $sentinel -Raw) -ne 'sentinel-original') { throw 'Malicious manifest changed the sentinel file.' }

    foreach ($entry in $manifest.Files) {
        if ($entry.BackupFile -eq 'Local-prefs') { $entry.OriginalPath = $localPrefs }
        elseif ($entry.BackupFile -eq 'Roaming-prefs') { $entry.OriginalPath = $roamingPrefs }
    }
    $manifest | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
    & $scriptPath -Mode Restore -BackupId $backup.Name | Out-Null

    if ((Get-Content -LiteralPath $localPrefs -Raw) -ne 'local-original') { throw 'Local preferences were not restored.' }
    if ((Get-Content -LiteralPath $roamingPrefs -Raw) -ne 'roaming-original') { throw 'Roaming preferences were not restored.' }

    # Exercise per-user install/uninstall only inside the isolated temporary profile.
    & (Join-Path $repoRoot 'Install.ps1') | Out-Null
    $installedScript = Join-Path $env:LOCALAPPDATA 'Programs\\SpotifyX\\SpotifyX.ps1'
    if (-not (Test-Path -LiteralPath $installedScript -PathType Leaf)) { throw 'Installer did not place SpotifyX.ps1 in the per-user program folder.' }
    & (Join-Path $repoRoot 'Uninstall.ps1') | Out-Null
    if (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'Programs\\SpotifyX')) { throw 'Uninstaller did not remove the program folder.' }
    if (-not (Test-Path -LiteralPath $backup.FullName)) { throw 'Default uninstall unexpectedly removed local backups.' }

    & (Join-Path $repoRoot 'Install.ps1') | Out-Null
    & (Join-Path $repoRoot 'Uninstall.ps1') -RemoveLocalBackups | Out-Null
    if (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'SpotifyX')) { throw 'Explicit data removal did not remove SpotifyX local data.' }

    Write-Host 'Windows integration checks passed: parse, audit, compatibility, read-only hashes, verified backup, restore, tamper rejection, path rejection, install, uninstall, and backup preservation/removal.'
}
finally {
    $env:LOCALAPPDATA = $originalLocal
    $env:APPDATA = $originalRoaming
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
}
