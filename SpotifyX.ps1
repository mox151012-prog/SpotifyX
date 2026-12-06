[CmdletBinding()]
param(
    [ValidateSet('Audit','Compatibility','Backup','ListBackups','Restore')]
    [string]$Mode = 'Audit',
    [string]$BackupId
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$Root = Join-Path $env:LOCALAPPDATA 'SpotifyX'
$BackupRoot = Join-Path $Root 'Backups'
$ReportRoot = Join-Path $Root 'Reports'

function Ensure-Directories {
    foreach ($path in @($Root, $BackupRoot, $ReportRoot)) {
        if (-not (Test-Path -LiteralPath $path)) { New-Item -ItemType Directory -Path $path -Force | Out-Null }
    }
}
function Get-SpotifyLocations {
    $candidates = @((Join-Path $env:APPDATA 'Spotify'),(Join-Path $env:LOCALAPPDATA 'Spotify'),(Join-Path $env:LOCALAPPDATA 'Packages')) | Select-Object -Unique
    $found = foreach ($path in $candidates) {
        if (Test-Path -LiteralPath $path) {
            $item = Get-Item -LiteralPath $path
            [pscustomobject]@{ Path=$item.FullName; Type=$(if ($path -like '*\Packages') {'Package container (not backed up)'} else {'User data candidate'}) }
        }
    }
    $installCandidates = @((Join-Path $env:APPDATA 'Spotify\Spotify.exe'),(Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\Spotify.exe'),(Join-Path $env:ProgramFiles 'WindowsApps'))
    $installs = foreach ($path in $installCandidates) {
        if ($path -and (Test-Path -LiteralPath $path)) { [pscustomobject]@{Path=$path;Exists=$true} }
    }
    [pscustomobject]@{ UserDataCandidates=@($found); InstallCandidates=@($installs) }
}
function Get-SpotifyVersionInfo {
    $candidates = @((Join-Path $env:APPDATA 'Spotify\Spotify.exe'),(Join-Path $env:LOCALAPPDATA 'Spotify\Spotify.exe'),(Join-Path $env:LOCALAPPDATA 'Programs\Spotify\Spotify.exe'),(Join-Path $env:ProgramFiles 'Spotify\Spotify.exe'))
    if (${env:ProgramFiles(x86)}) { $candidates += Join-Path ${env:ProgramFiles(x86)} 'Spotify\Spotify.exe' }
    $found = foreach ($path in ($candidates | Select-Object -Unique)) {
        if ($path -and (Test-Path -LiteralPath $path -PathType Leaf)) {
            try {
                $item=Get-Item -LiteralPath $path
                [pscustomobject]@{Path=$item.FullName;FileVersion=$item.VersionInfo.FileVersion;ProductVersion=$item.VersionInfo.ProductVersion;Length=$item.Length;LastWriteTimeUtc=$item.LastWriteTimeUtc.ToString('o')}
            } catch {
                [pscustomobject]@{Path=$path;FileVersion=$null;ProductVersion=$null;Length=$null;LastWriteTimeUtc=$null;InspectionError=$_.Exception.Message}
            }
        }
    }
    [pscustomobject]@{ExecutablesFound=@($found);Compatibility=$(if (@($found).Count -gt 0) {'Detected - no patch compatibility is asserted'} else {'Not detected in common install paths'});PatchSupport='Not implemented; SpotifyX has not modified Spotify application files.'}
}
function Invoke-Compatibility {
    Ensure-Directories
    $report=[pscustomobject]@{Product='SpotifyX';GeneratedUtc=[DateTime]::UtcNow.ToString('o');VersionInspection=(Get-SpotifyVersionInfo);NetworkAccess='None';ChangesMade=$false}
    $file=Join-Path $ReportRoot ("compatibility-{0}.json" -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
    $report | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $file -Encoding UTF8
    $report | Format-List
    Write-Host "Compatibility report saved to: $file"
}
function Get-BackupFiles {
    $entries = [System.Collections.Generic.List[object]]::new()
    $desktopCandidates = @(
        [pscustomobject]@{Path=(Join-Path $env:APPDATA 'Spotify\prefs');BackupFile='Roaming-prefs'},
        [pscustomobject]@{Path=(Join-Path $env:LOCALAPPDATA 'Spotify\prefs');BackupFile='Local-prefs'}
    )
    foreach ($candidate in $desktopCandidates) {
        if (Test-Path -LiteralPath $candidate.Path -PathType Leaf) {
            $entries.Add([pscustomobject]@{Path=$candidate.Path;BackupFile=$candidate.BackupFile})
        }
    }

    # Microsoft Store Spotify: include only the root prefs file and direct
    # profile prefs files. Do not include caches, offline media, or databases.
    $storeRoot = Join-Path $env:LOCALAPPDATA 'Packages\SpotifyAB.SpotifyMusic_zpdnekdrzrea0\LocalState\Spotify'
    $storePrefs = Join-Path $storeRoot 'prefs'
    if (Test-Path -LiteralPath $storePrefs -PathType Leaf) {
        $entries.Add([pscustomobject]@{Path=$storePrefs;BackupFile='Store-root-prefs'})
    }
    $usersRoot = Join-Path $storeRoot 'Users'
    if (Test-Path -LiteralPath $usersRoot -PathType Container) {
        foreach ($profile in (Get-ChildItem -LiteralPath $usersRoot -Directory -Force)) {
            if ($profile.Name -notmatch '^[A-Za-z0-9_-]+-user$') { continue }
            $profilePrefs = Join-Path $profile.FullName 'prefs'
            if (Test-Path -LiteralPath $profilePrefs -PathType Leaf) {
                $entries.Add([pscustomobject]@{Path=$profilePrefs;BackupFile=("Store-user-{0}-prefs" -f $profile.Name)})
            }
        }
    }
    @($entries | Sort-Object BackupFile -Unique)
}
function Get-Hash([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash }
function Invoke-Audit {
    Ensure-Directories
    $locations=Get-SpotifyLocations
    $report=[pscustomobject]@{Product='SpotifyX';GeneratedUtc=[DateTime]::UtcNow.ToString('o');Computer=$env:COMPUTERNAME;UserDataCandidates=$locations.UserDataCandidates;InstallCandidates=$locations.InstallCandidates;BackupableFiles=@((Get-BackupFiles) | ForEach-Object {$_.Path});Notes=@('Read-only discovery; no Spotify files or registry values were changed.','No network requests, telemetry, token access, or Defender changes are performed.')}
    $file=Join-Path $ReportRoot ("audit-{0}.json" -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
    $report | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $file -Encoding UTF8
    $report | Format-List
    Write-Host "Audit report saved to: $file"
}
function Invoke-Backup {
    Ensure-Directories
    $files=Get-BackupFiles
    if ($files.Count -eq 0) {Write-Warning 'No supported Spotify prefs file was found. Nothing was backed up.';return}
    $id=Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    $destination=Join-Path $BackupRoot $id
    $working=Join-Path $BackupRoot (".working-" + [guid]::NewGuid().ToString('N'))
    if (Test-Path -LiteralPath $destination) {throw "A backup with ID $id already exists. Wait briefly and try again."}
    New-Item -ItemType Directory -Path $working | Out-Null
    try {
        $manifest=[System.Collections.Generic.List[object]]::new()
        foreach ($fileEntry in $files) {
            $source = $fileEntry.Path
            $target=Join-Path $working $fileEntry.BackupFile
            Copy-Item -LiteralPath $source -Destination $target
            $sourceInfo=Get-Item -LiteralPath $source
            $targetInfo=Get-Item -LiteralPath $target
            $sourceHash=Get-Hash $source
            $targetHash=Get-Hash $target
            if ($sourceHash -ne $targetHash -or $sourceInfo.Length -ne $targetInfo.Length) {
                throw "Backup verification failed for $source. The incomplete backup will be discarded."
            }
            $manifest.Add([pscustomobject]@{OriginalPath=$source;BackupFile=$fileEntry.BackupFile;SHA256=$targetHash;Length=$targetInfo.Length})
        }
        [pscustomobject]@{Product='SpotifyX';BackupId=$id;CreatedUtc=[DateTime]::UtcNow.ToString('o');Files=@($manifest)} | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $working 'manifest.json') -Encoding UTF8
        if (Test-Path -LiteralPath $destination) {throw "Backup destination already exists: $destination"}
        Move-Item -LiteralPath $working -Destination $destination
        Write-Host "Verified backup created: $destination"
    } catch {
        if (Test-Path -LiteralPath $working) {Remove-Item -LiteralPath $working -Recurse -Force -ErrorAction SilentlyContinue}
        throw
    }
}
function Invoke-ListBackups {
    Ensure-Directories
    $items=Get-ChildItem -LiteralPath $BackupRoot -Directory | Sort-Object Name -Descending
    if (-not $items) {Write-Host 'No SpotifyX backups found.';return}
    $items | Select-Object Name,FullName,LastWriteTime | Format-Table -AutoSize
}
function Invoke-Restore {
    Ensure-Directories
    if (-not $BackupId -or $BackupId -notmatch '^\d{8}-\d{6}-\d{3}$') {throw 'Specify a valid -BackupId shown by -Mode ListBackups.'}
    $folder=Join-Path $BackupRoot $BackupId
    $manifestPath=Join-Path $folder 'manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {throw "Backup manifest not found: $manifestPath"}
    $manifest=Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    if ($manifest.Product -ne 'SpotifyX' -or $manifest.BackupId -ne $BackupId) {throw 'Backup manifest identity does not match the selected backup.'}
    $entries=@($manifest.Files)
    if ($entries.Count -lt 1 -or $entries.Count -gt 32) {throw 'Backup manifest must contain between one and 32 supported preference files.'}
    # Build the restore allow-list from known preference locations, not only
    # currently existing prefs files. This permits restoring a prefs file that
    # was deleted, while restricting destinations to known Spotify locations.
    $allowedMap=@{
        'Roaming-prefs'=(Join-Path $env:APPDATA 'Spotify\\prefs')
        'Local-prefs'=(Join-Path $env:LOCALAPPDATA 'Spotify\\prefs')
    }
    $storeRoot = Join-Path $env:LOCALAPPDATA 'Packages\\SpotifyAB.SpotifyMusic_zpdnekdrzrea0\\LocalState\\Spotify'
    $allowedMap['Store-root-prefs'] = Join-Path $storeRoot 'prefs'
    $usersRoot = Join-Path $storeRoot 'Users'
    if (Test-Path -LiteralPath $usersRoot -PathType Container) {
        foreach ($profile in (Get-ChildItem -LiteralPath $usersRoot -Directory -Force)) {
            if ($profile.Name -match '^[A-Za-z0-9_-]+-user
    $validated=[System.Collections.Generic.List[object]]::new()
    $seen=@{}
    foreach ($entry in $entries) {
        if (-not $entry.BackupFile -or -not $allowedMap.ContainsKey([string]$entry.BackupFile)) {throw 'Backup manifest contains an unsupported backup filename.'}
        if ($entry.OriginalPath -ne $allowedMap[[string]$entry.BackupFile]) {throw "Backup manifest contains an unsupported restore destination for $($entry.BackupFile)."}
        if ($seen.ContainsKey([string]$entry.BackupFile)) {throw "Backup manifest contains a duplicate entry: $($entry.BackupFile)"}
        $seen[[string]$entry.BackupFile]=$true
        $source=Join-Path $folder ([string]$entry.BackupFile)
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {throw "Backup file missing: $source"}
        $sourceInfo=Get-Item -LiteralPath $source
        if ((Get-Hash $source) -ne [string]$entry.SHA256) {throw "Hash mismatch; refusing to restore: $source"}
        if ($sourceInfo.Length -ne [long]$entry.Length) {throw "File length mismatch; refusing to restore: $source"}
        $parent=Split-Path -Parent ([string]$entry.OriginalPath)
        if (-not (Test-Path -LiteralPath $parent -PathType Container)) {throw "Restore destination folder does not exist; refusing to create or modify it: $parent"}
        $validated.Add([pscustomobject]@{Source=$source;Destination=[string]$entry.OriginalPath;BackupFile=[string]$entry.BackupFile;Parent=$parent;Existed=(Test-Path -LiteralPath $entry.OriginalPath -PathType Leaf)})
    }

    # Stage every payload beside its destination, then verify it before touching live files.
    $staged=[System.Collections.Generic.List[object]]::new()
    $safetyDir=Join-Path $BackupRoot ("pre-restore-{0}" -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
    $committed=[System.Collections.Generic.List[object]]::new()
    $safetyCreated=$false
    try {
        foreach ($entry in $validated) {
            $stage=Join-Path $entry.Parent (".SpotifyX-stage-" + [guid]::NewGuid().ToString('N') + ".tmp")
            Copy-Item -LiteralPath $entry.Source -Destination $stage
            $entry | Add-Member -NotePropertyName Stage -NotePropertyValue $stage
            $staged.Add($entry)
            $stageInfo=Get-Item -LiteralPath $stage
            $sourceInfo=Get-Item -LiteralPath $entry.Source
            if ((Get-Hash $stage) -ne (Get-Hash $entry.Source) -or $stageInfo.Length -ne $sourceInfo.Length) {
                throw "Staged restore verification failed for $($entry.Destination). No live preference files were changed."
            }
        }

        $existing=@($validated | Where-Object {$_.Existed})
        if ($existing.Count -gt 0) {
            if (Test-Path -LiteralPath $safetyDir) {throw 'Could not create a unique pre-restore safety backup directory.'}
            New-Item -ItemType Directory -Path $safetyDir | Out-Null
            $safetyCreated=$true
            foreach ($entry in $existing) {
                $safetyFile=Join-Path $safetyDir $entry.BackupFile
                Copy-Item -LiteralPath $entry.Destination -Destination $safetyFile
                if ((Get-Hash $safetyFile) -ne (Get-Hash $entry.Destination)) {throw "Safety backup verification failed for $($entry.Destination). Restore was not started."}
                $entry | Add-Member -NotePropertyName SafetyFile -NotePropertyValue $safetyFile
            }
        }

        foreach ($entry in $staged) {
            if (Test-Path -LiteralPath $entry.Destination -PathType Leaf) {
                $replaceBackup=Join-Path $entry.Parent (".SpotifyX-replaced-" + [guid]::NewGuid().ToString('N') + ".tmp")
                $entry | Add-Member -NotePropertyName ReplaceBackup -NotePropertyValue $replaceBackup
                [System.IO.File]::Replace($entry.Stage,$entry.Destination,$replaceBackup)
            } else {
                [System.IO.File]::Move($entry.Stage,$entry.Destination)
            }
            $committed.Add($entry)
            if ($entry.ReplaceBackup -and (Test-Path -LiteralPath $entry.ReplaceBackup)) {Remove-Item -LiteralPath $entry.ReplaceBackup -Force -ErrorAction SilentlyContinue}
            Write-Host "Restored: $($entry.Destination)"
        }
        Write-Host 'Restore completed. Existing preferences were copied to the pre-restore safety backup.'
    } catch {
        $restoreError=$_.Exception.Message
        $rollbackErrors=[System.Collections.Generic.List[string]]::new()
        for ($i=$committed.Count-1; $i -ge 0; $i--) {
            $entry=$committed[$i]
            try {
                if ($entry.Existed -and $entry.SafetyFile -and (Test-Path -LiteralPath $entry.SafetyFile -PathType Leaf)) {
                    Copy-Item -LiteralPath $entry.SafetyFile -Destination $entry.Destination -Force
                    if ((Get-Hash $entry.SafetyFile) -ne (Get-Hash $entry.Destination)) {throw 'Rollback copy verification failed.'}
                } elseif (-not $entry.Existed -and (Test-Path -LiteralPath $entry.Destination -PathType Leaf)) {
                    Remove-Item -LiteralPath $entry.Destination -Force
                }
            } catch {
                $rollbackErrors.Add("$($entry.Destination): $($_.Exception.Message)")
            }
        }
        if ($rollbackErrors.Count -gt 0) {
            throw "Restore failed: $restoreError Rollback was incomplete; manually review these paths: $($rollbackErrors -join '; '). Safety files: $safetyDir"
        }
        if ($committed.Count -gt 0) {throw "Restore failed: $restoreError All committed files were rolled back using the safety copies."}
        throw "Restore failed before live files were changed: $restoreError"
    } finally {
        foreach ($entry in $staged) {
            if ($entry.Stage -and (Test-Path -LiteralPath $entry.Stage)) {Remove-Item -LiteralPath $entry.Stage -Force -ErrorAction SilentlyContinue}
            if ($entry.ReplaceBackup -and (Test-Path -LiteralPath $entry.ReplaceBackup)) {Remove-Item -LiteralPath $entry.ReplaceBackup -Force -ErrorAction SilentlyContinue}
        }
        if ($safetyCreated) {Write-Host "Pre-restore safety files: $safetyDir"}
    }
}
switch ($Mode) {
    'Audit' {Invoke-Audit}
    'Compatibility' {Invoke-Compatibility}
    'Backup' {Invoke-Backup}
    'ListBackups' {Invoke-ListBackups}
    'Restore' {Invoke-Restore}
}
) {
                $allowedMap[("Store-user-{0}-prefs" -f $profile.Name)] = Join-Path $profile.FullName 'prefs'
            }
        }
    }
    $validated=[System.Collections.Generic.List[object]]::new()
    $seen=@{}
    foreach ($entry in $entries) {
        if (-not $entry.BackupFile -or -not $allowedMap.ContainsKey([string]$entry.BackupFile)) {throw 'Backup manifest contains an unsupported backup filename.'}
        if ($entry.OriginalPath -ne $allowedMap[[string]$entry.BackupFile]) {throw "Backup manifest contains an unsupported restore destination for $($entry.BackupFile)."}
        if ($seen.ContainsKey([string]$entry.BackupFile)) {throw "Backup manifest contains a duplicate entry: $($entry.BackupFile)"}
        $seen[[string]$entry.BackupFile]=$true
        $source=Join-Path $folder ([string]$entry.BackupFile)
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {throw "Backup file missing: $source"}
        $sourceInfo=Get-Item -LiteralPath $source
        if ((Get-Hash $source) -ne [string]$entry.SHA256) {throw "Hash mismatch; refusing to restore: $source"}
        if ($sourceInfo.Length -ne [long]$entry.Length) {throw "File length mismatch; refusing to restore: $source"}
        $parent=Split-Path -Parent ([string]$entry.OriginalPath)
        if (-not (Test-Path -LiteralPath $parent -PathType Container)) {throw "Restore destination folder does not exist; refusing to create or modify it: $parent"}
        $validated.Add([pscustomobject]@{Source=$source;Destination=[string]$entry.OriginalPath;BackupFile=[string]$entry.BackupFile;Parent=$parent;Existed=(Test-Path -LiteralPath $entry.OriginalPath -PathType Leaf)})
    }

    # Stage every payload beside its destination, then verify it before touching live files.
    $staged=[System.Collections.Generic.List[object]]::new()
    $safetyDir=Join-Path $BackupRoot ("pre-restore-{0}" -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
    $committed=[System.Collections.Generic.List[object]]::new()
    $safetyCreated=$false
    try {
        foreach ($entry in $validated) {
            $stage=Join-Path $entry.Parent (".SpotifyX-stage-" + [guid]::NewGuid().ToString('N') + ".tmp")
            Copy-Item -LiteralPath $entry.Source -Destination $stage
            $entry | Add-Member -NotePropertyName Stage -NotePropertyValue $stage
            $staged.Add($entry)
            $stageInfo=Get-Item -LiteralPath $stage
            $sourceInfo=Get-Item -LiteralPath $entry.Source
            if ((Get-Hash $stage) -ne (Get-Hash $entry.Source) -or $stageInfo.Length -ne $sourceInfo.Length) {
                throw "Staged restore verification failed for $($entry.Destination). No live preference files were changed."
            }
        }

        $existing=@($validated | Where-Object {$_.Existed})
        if ($existing.Count -gt 0) {
            if (Test-Path -LiteralPath $safetyDir) {throw 'Could not create a unique pre-restore safety backup directory.'}
            New-Item -ItemType Directory -Path $safetyDir | Out-Null
            $safetyCreated=$true
            foreach ($entry in $existing) {
                $safetyFile=Join-Path $safetyDir $entry.BackupFile
                Copy-Item -LiteralPath $entry.Destination -Destination $safetyFile
                if ((Get-Hash $safetyFile) -ne (Get-Hash $entry.Destination)) {throw "Safety backup verification failed for $($entry.Destination). Restore was not started."}
                $entry | Add-Member -NotePropertyName SafetyFile -NotePropertyValue $safetyFile
            }
        }

        foreach ($entry in $staged) {
            if (Test-Path -LiteralPath $entry.Destination -PathType Leaf) {
                $replaceBackup=Join-Path $entry.Parent (".SpotifyX-replaced-" + [guid]::NewGuid().ToString('N') + ".tmp")
                $entry | Add-Member -NotePropertyName ReplaceBackup -NotePropertyValue $replaceBackup
                [System.IO.File]::Replace($entry.Stage,$entry.Destination,$replaceBackup)
            } else {
                [System.IO.File]::Move($entry.Stage,$entry.Destination)
            }
            $committed.Add($entry)
            if ($entry.ReplaceBackup -and (Test-Path -LiteralPath $entry.ReplaceBackup)) {Remove-Item -LiteralPath $entry.ReplaceBackup -Force -ErrorAction SilentlyContinue}
            Write-Host "Restored: $($entry.Destination)"
        }
        Write-Host 'Restore completed. Existing preferences were copied to the pre-restore safety backup.'
    } catch {
        $restoreError=$_.Exception.Message
        $rollbackErrors=[System.Collections.Generic.List[string]]::new()
        for ($i=$committed.Count-1; $i -ge 0; $i--) {
            $entry=$committed[$i]
            try {
                if ($entry.Existed -and $entry.SafetyFile -and (Test-Path -LiteralPath $entry.SafetyFile -PathType Leaf)) {
                    Copy-Item -LiteralPath $entry.SafetyFile -Destination $entry.Destination -Force
                    if ((Get-Hash $entry.SafetyFile) -ne (Get-Hash $entry.Destination)) {throw 'Rollback copy verification failed.'}
                } elseif (-not $entry.Existed -and (Test-Path -LiteralPath $entry.Destination -PathType Leaf)) {
                    Remove-Item -LiteralPath $entry.Destination -Force
                }
            } catch {
                $rollbackErrors.Add("$($entry.Destination): $($_.Exception.Message)")
            }
        }
        if ($rollbackErrors.Count -gt 0) {
            throw "Restore failed: $restoreError Rollback was incomplete; manually review these paths: $($rollbackErrors -join '; '). Safety files: $safetyDir"
        }
        if ($committed.Count -gt 0) {throw "Restore failed: $restoreError All committed files were rolled back using the safety copies."}
        throw "Restore failed before live files were changed: $restoreError"
    } finally {
        foreach ($entry in $staged) {
            if ($entry.Stage -and (Test-Path -LiteralPath $entry.Stage)) {Remove-Item -LiteralPath $entry.Stage -Force -ErrorAction SilentlyContinue}
            if ($entry.ReplaceBackup -and (Test-Path -LiteralPath $entry.ReplaceBackup)) {Remove-Item -LiteralPath $entry.ReplaceBackup -Force -ErrorAction SilentlyContinue}
        }
        if ($safetyCreated) {Write-Host "Pre-restore safety files: $safetyDir"}
    }
}
switch ($Mode) {
    'Audit' {Invoke-Audit}
    'Compatibility' {Invoke-Compatibility}
    'Backup' {Invoke-Backup}
    'ListBackups' {Invoke-ListBackups}
    'Restore' {Invoke-Restore}
}
