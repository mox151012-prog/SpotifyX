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
        if (-not (Test-Path -LiteralPath $path)) {
            New-Item -ItemType Directory -Path $path -Force | Out-Null
        }
    }
}

function Get-SpotifyLocations {
    $candidates = @(
        (Join-Path $env:APPDATA 'Spotify'),
        (Join-Path $env:LOCALAPPDATA 'Spotify'),
        (Join-Path $env:LOCALAPPDATA 'Packages')
    ) | Select-Object -Unique

    $found = foreach ($path in $candidates) {
        if (Test-Path -LiteralPath $path) {
            $item = Get-Item -LiteralPath $path
            [pscustomobject]@{
                Path = $item.FullName
                Type = if ($path -like '*\Packages') { 'Package container (not backed up)' } else { 'User data candidate' }
            }
        }
    }

    $installCandidates = @(
        (Join-Path $env:APPDATA 'Spotify\Spotify.exe'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\Spotify.exe'),
        (Join-Path $env:ProgramFiles 'WindowsApps')
    )
    $installs = foreach ($path in $installCandidates) {
        if ($path -and (Test-Path -LiteralPath $path)) {
            [pscustomobject]@{ Path = $path; Exists = $true }
        }
    }

    [pscustomobject]@{
        UserDataCandidates = @($found)
        InstallCandidates = @($installs)
    }
}

function Get-SpotifyVersionInfo {
    $candidates = @(
        (Join-Path $env:APPDATA 'Spotify\Spotify.exe'),
        (Join-Path $env:LOCALAPPDATA 'Spotify\Spotify.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\Spotify\Spotify.exe'),
        (Join-Path $env:ProgramFiles 'Spotify\Spotify.exe')
    )
    if (${env:ProgramFiles(x86)}) {
        $candidates += Join-Path ${env:ProgramFiles(x86)} 'Spotify\Spotify.exe'
    }

    $found = foreach ($path in ($candidates | Select-Object -Unique)) {
        if ($path -and (Test-Path -LiteralPath $path -PathType Leaf)) {
            try {
                $item = Get-Item -LiteralPath $path
                [pscustomobject]@{
                    Path = $item.FullName
                    FileVersion = $item.VersionInfo.FileVersion
                    ProductVersion = $item.VersionInfo.ProductVersion
                    Length = $item.Length
                    LastWriteTimeUtc = $item.LastWriteTimeUtc.ToString('o')
                }
            } catch {
                [pscustomobject]@{
                    Path = $path
                    FileVersion = $null
                    ProductVersion = $null
                    Length = $null
                    LastWriteTimeUtc = $null
                    InspectionError = $_.Exception.Message
                }
            }
        }
    }

    [pscustomobject]@{
        ExecutablesFound = @($found)
        Compatibility = if (@($found).Count -gt 0) { 'Detected - no patch compatibility is asserted' } else { 'Not detected in common install paths' }
        PatchSupport = 'Not implemented; SpotifyX has not modified Spotify application files.'
    }
}

function Invoke-Compatibility {
    Ensure-Directories
    $info = Get-SpotifyVersionInfo
    $report = [pscustomobject]@{
        Product = 'SpotifyX'
        GeneratedUtc = [DateTime]::UtcNow.ToString('o')
        VersionInspection = $info
        NetworkAccess = 'None'
        ChangesMade = $false
    }
    $file = Join-Path $ReportRoot ("compatibility-{0}.json" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
    $report | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $file -Encoding UTF8
    $report | Format-List
    Write-Host "Compatibility report saved to: $file"
}

function Get-BackupFiles {
    $paths = @(
        (Join-Path $env:APPDATA 'Spotify\prefs'),
        (Join-Path $env:LOCALAPPDATA 'Spotify\prefs')
    )
    @($paths | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -Unique)
}

function Get-Hash([string]$Path) {
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
}

function Invoke-Audit {
    Ensure-Directories
    $locations = Get-SpotifyLocations
    $report = [pscustomobject]@{
        Product = 'SpotifyX'
        GeneratedUtc = [DateTime]::UtcNow.ToString('o')
        Computer = $env:COMPUTERNAME
        UserDataCandidates = $locations.UserDataCandidates
        InstallCandidates = $locations.InstallCandidates
        BackupableFiles = @(Get-BackupFiles)
        Notes = @(
            'Read-only discovery; no Spotify files or registry values were changed.',
            'No network requests, telemetry, token access, or Defender changes are performed.'
        )
    }
    $file = Join-Path $ReportRoot ("audit-{0}.json" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
    $report | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $file -Encoding UTF8
    $report | Format-List
    Write-Host "Audit report saved to: $file"
}

function Invoke-Backup {
    Ensure-Directories
    $files = Get-BackupFiles
    if ($files.Count -eq 0) {
        Write-Warning 'No supported Spotify prefs file was found. Nothing was backed up.'
        return
    }

    $id = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    $destination = Join-Path $BackupRoot $id
    # Millisecond IDs reduce collisions when backups are started close together.
    if (Test-Path -LiteralPath $destination) {
        throw "A backup with ID $id already exists. Wait briefly and try again."
    }
    New-Item -ItemType Directory -Path $destination | Out-Null
    $manifest = [System.Collections.Generic.List[object]]::new()

    foreach ($source in $files) {
        $label = if ($source -like (Join-Path $env:APPDATA '*')) { 'Roaming' } else { 'Local' }
        $target = Join-Path $destination "$label-prefs"
        Copy-Item -LiteralPath $source -Destination $target
        $manifest.Add([pscustomobject]@{
            OriginalPath = $source
            BackupFile = (Split-Path -Leaf $target)
            SHA256 = Get-Hash $target
            Length = (Get-Item -LiteralPath $target).Length
        })
    }

    [pscustomobject]@{
        Product = 'SpotifyX'
        BackupId = $id
        CreatedUtc = [DateTime]::UtcNow.ToString('o')
        Files = @($manifest)
    } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $destination 'manifest.json') -Encoding UTF8

    Write-Host "Backup created: $destination"
}

function Invoke-ListBackups {
    Ensure-Directories
    $items = Get-ChildItem -LiteralPath $BackupRoot -Directory | Sort-Object Name -Descending
    if (-not $items) {
        Write-Host 'No SpotifyX backups found.'
        return
    }
    $items | Select-Object Name, FullName, LastWriteTime | Format-Table -AutoSize
}

function Invoke-Restore {
    Ensure-Directories
    if (-not $BackupId -or $BackupId -notmatch '^\d{8}-\d{6}-\d{3}
        throw 'Specify a valid -BackupId shown by -Mode ListBackups.'
    }
    $folder = Join-Path $BackupRoot $BackupId
    $manifestPath = Join-Path $folder 'manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath)) { throw "Backup manifest not found: $manifestPath" }

    $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    $entries = @($manifest.Files)
    if ($entries.Count -lt 1 -or $entries.Count -gt 2) {
        throw 'Backup manifest must contain one or two supported preference files.'
    }

    $allowedMap = @{
        'Roaming-prefs' = (Join-Path $env:APPDATA 'Spotify\prefs')
        'Local-prefs'   = (Join-Path $env:LOCALAPPDATA 'Spotify\prefs')
    }
    $validated = [System.Collections.Generic.List[object]]::new()
    $seen = @{}

    # Preflight every entry before changing any live file. This prevents partial restores.
    foreach ($entry in $entries) {
        if (-not $entry.BackupFile -or -not $allowedMap.ContainsKey([string]$entry.BackupFile)) {
            throw 'Backup manifest contains an unsupported backup filename.'
        }
        if ($entry.OriginalPath -ne $allowedMap[[string]$entry.BackupFile]) {
            throw "Backup manifest contains an unsupported restore destination for $($entry.BackupFile)."
        }
        if ($seen.ContainsKey([string]$entry.BackupFile)) {
            throw "Backup manifest contains a duplicate entry: $($entry.BackupFile)"
        }
        $seen[[string]$entry.BackupFile] = $true

        $source = Join-Path $folder ([string]$entry.BackupFile)
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
            throw "Backup file missing: $source"
        }
        if ((Get-Hash $source) -ne $entry.SHA256) {
            throw "Hash mismatch; refusing to restore: $source"
        }
        $validated.Add([pscustomobject]@{
            Source = $source
            Destination = [string]$entry.OriginalPath
            BackupFile = [string]$entry.BackupFile
        })
    }

    foreach ($entry in $validated) {
        $parent = Split-Path -Parent $entry.Destination
        if (-not (Test-Path -LiteralPath $parent)) {
            New-Item -ItemType Directory -Path $parent -Force | Out-Null
        }
    }

    $safetyDir = Join-Path $BackupRoot ("pre-restore-{0}" -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
    $existing = @($validated | Where-Object { Test-Path -LiteralPath $_.Destination -PathType Leaf })
    if ($existing.Count -gt 0) {
        New-Item -ItemType Directory -Path $safetyDir -Force | Out-Null
        foreach ($entry in $existing) {
            Copy-Item -LiteralPath $entry.Destination -Destination (Join-Path $safetyDir $entry.BackupFile)
        }
    }

    foreach ($entry in $validated) {
        Copy-Item -LiteralPath $entry.Source -Destination $entry.Destination -Force
        Write-Host "Restored: $($entry.Destination)"
    }
}

switch ($Mode) {
    'Audit'      { Invoke-Audit }
    'Compatibility' { Invoke-Compatibility }
    'Backup'     { Invoke-Backup }
    'ListBackups'{ Invoke-ListBackups }
    'Restore'    { Invoke-Restore }
}
) {
        throw 'Specify a valid -BackupId shown by -Mode ListBackups.'
    }
    $folder = Join-Path $BackupRoot $BackupId
    $manifestPath = Join-Path $folder 'manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath)) { throw "Backup manifest not found: $manifestPath" }

    $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    $entries = @($manifest.Files)
    if ($entries.Count -lt 1 -or $entries.Count -gt 2) {
        throw 'Backup manifest must contain one or two supported preference files.'
    }

    $allowedMap = @{
        'Roaming-prefs' = (Join-Path $env:APPDATA 'Spotify\prefs')
        'Local-prefs'   = (Join-Path $env:LOCALAPPDATA 'Spotify\prefs')
    }
    $validated = [System.Collections.Generic.List[object]]::new()
    $seen = @{}

    # Preflight every entry before changing any live file. This prevents partial restores.
    foreach ($entry in $entries) {
        if (-not $entry.BackupFile -or -not $allowedMap.ContainsKey([string]$entry.BackupFile)) {
            throw 'Backup manifest contains an unsupported backup filename.'
        }
        if ($entry.OriginalPath -ne $allowedMap[[string]$entry.BackupFile]) {
            throw "Backup manifest contains an unsupported restore destination for $($entry.BackupFile)."
        }
        if ($seen.ContainsKey([string]$entry.BackupFile)) {
            throw "Backup manifest contains a duplicate entry: $($entry.BackupFile)"
        }
        $seen[[string]$entry.BackupFile] = $true

        $source = Join-Path $folder ([string]$entry.BackupFile)
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
            throw "Backup file missing: $source"
        }
        if ((Get-Hash $source) -ne $entry.SHA256) {
            throw "Hash mismatch; refusing to restore: $source"
        }
        $validated.Add([pscustomobject]@{
            Source = $source
            Destination = [string]$entry.OriginalPath
            BackupFile = [string]$entry.BackupFile
        })
    }

    foreach ($entry in $validated) {
        $parent = Split-Path -Parent $entry.Destination
        if (-not (Test-Path -LiteralPath $parent)) {
            New-Item -ItemType Directory -Path $parent -Force | Out-Null
        }
    }

    $safetyDir = Join-Path $BackupRoot ("pre-restore-{0}" -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
    $existing = @($validated | Where-Object { Test-Path -LiteralPath $_.Destination -PathType Leaf })
    if ($existing.Count -gt 0) {
        New-Item -ItemType Directory -Path $safetyDir -Force | Out-Null
        foreach ($entry in $existing) {
            Copy-Item -LiteralPath $entry.Destination -Destination (Join-Path $safetyDir $entry.BackupFile)
        }
    }

    foreach ($entry in $validated) {
        Copy-Item -LiteralPath $entry.Source -Destination $entry.Destination -Force
        Write-Host "Restored: $($entry.Destination)"
    }
}

switch ($Mode) {
    'Audit'      { Invoke-Audit }
    'Compatibility' { Invoke-Compatibility }
    'Backup'     { Invoke-Backup }
    'ListBackups'{ Invoke-ListBackups }
    'Restore'    { Invoke-Restore }
}
) {
        throw 'Specify a valid -BackupId shown by -Mode ListBackups.'
    }
    $folder = Join-Path $BackupRoot $BackupId
    $manifestPath = Join-Path $folder 'manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath)) { throw "Backup manifest not found: $manifestPath" }

    $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    $entries = @($manifest.Files)
    if ($entries.Count -lt 1 -or $entries.Count -gt 2) {
        throw 'Backup manifest must contain one or two supported preference files.'
    }

    $allowedMap = @{
        'Roaming-prefs' = (Join-Path $env:APPDATA 'Spotify\prefs')
        'Local-prefs'   = (Join-Path $env:LOCALAPPDATA 'Spotify\prefs')
    }
    $validated = [System.Collections.Generic.List[object]]::new()
    $seen = @{}

    # Preflight every entry before changing any live file. This prevents partial restores.
    foreach ($entry in $entries) {
        if (-not $entry.BackupFile -or -not $allowedMap.ContainsKey([string]$entry.BackupFile)) {
            throw 'Backup manifest contains an unsupported backup filename.'
        }
        if ($entry.OriginalPath -ne $allowedMap[[string]$entry.BackupFile]) {
            throw "Backup manifest contains an unsupported restore destination for $($entry.BackupFile)."
        }
        if ($seen.ContainsKey([string]$entry.BackupFile)) {
            throw "Backup manifest contains a duplicate entry: $($entry.BackupFile)"
        }
        $seen[[string]$entry.BackupFile] = $true

        $source = Join-Path $folder ([string]$entry.BackupFile)
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
            throw "Backup file missing: $source"
        }
        if ((Get-Hash $source) -ne $entry.SHA256) {
            throw "Hash mismatch; refusing to restore: $source"
        }
        $validated.Add([pscustomobject]@{
            Source = $source
            Destination = [string]$entry.OriginalPath
            BackupFile = [string]$entry.BackupFile
        })
    }

    foreach ($entry in $validated) {
        $parent = Split-Path -Parent $entry.Destination
        if (-not (Test-Path -LiteralPath $parent)) {
            New-Item -ItemType Directory -Path $parent -Force | Out-Null
        }
    }

    $safetyDir = Join-Path $BackupRoot ("pre-restore-{0}" -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
    $existing = @($validated | Where-Object { Test-Path -LiteralPath $_.Destination -PathType Leaf })
    if ($existing.Count -gt 0) {
        New-Item -ItemType Directory -Path $safetyDir -Force | Out-Null
        foreach ($entry in $existing) {
            Copy-Item -LiteralPath $entry.Destination -Destination (Join-Path $safetyDir $entry.BackupFile)
        }
    }

    foreach ($entry in $validated) {
        Copy-Item -LiteralPath $entry.Source -Destination $entry.Destination -Force
        Write-Host "Restored: $($entry.Destination)"
    }
}

switch ($Mode) {
    'Audit'      { Invoke-Audit }
    'Compatibility' { Invoke-Compatibility }
    'Backup'     { Invoke-Backup }
    'ListBackups'{ Invoke-ListBackups }
    'Restore'    { Invoke-Restore }
}
) {
        throw 'Specify a valid -BackupId shown by -Mode ListBackups.'
    }
    $folder = Join-Path $BackupRoot $BackupId
    $manifestPath = Join-Path $folder 'manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath)) { throw "Backup manifest not found: $manifestPath" }

    $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    $entries = @($manifest.Files)
    if ($entries.Count -lt 1 -or $entries.Count -gt 2) {
        throw 'Backup manifest must contain one or two supported preference files.'
    }

    $allowedMap = @{
        'Roaming-prefs' = (Join-Path $env:APPDATA 'Spotify\prefs')
        'Local-prefs'   = (Join-Path $env:LOCALAPPDATA 'Spotify\prefs')
    }
    $validated = [System.Collections.Generic.List[object]]::new()
    $seen = @{}

    # Preflight every entry before changing any live file. This prevents partial restores.
    foreach ($entry in $entries) {
        if (-not $entry.BackupFile -or -not $allowedMap.ContainsKey([string]$entry.BackupFile)) {
            throw 'Backup manifest contains an unsupported backup filename.'
        }
        if ($entry.OriginalPath -ne $allowedMap[[string]$entry.BackupFile]) {
            throw "Backup manifest contains an unsupported restore destination for $($entry.BackupFile)."
        }
        if ($seen.ContainsKey([string]$entry.BackupFile)) {
            throw "Backup manifest contains a duplicate entry: $($entry.BackupFile)"
        }
        $seen[[string]$entry.BackupFile] = $true

        $source = Join-Path $folder ([string]$entry.BackupFile)
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
            throw "Backup file missing: $source"
        }
        if ((Get-Hash $source) -ne $entry.SHA256) {
            throw "Hash mismatch; refusing to restore: $source"
        }
        $validated.Add([pscustomobject]@{
            Source = $source
            Destination = [string]$entry.OriginalPath
            BackupFile = [string]$entry.BackupFile
        })
    }

    foreach ($entry in $validated) {
        $parent = Split-Path -Parent $entry.Destination
        if (-not (Test-Path -LiteralPath $parent)) {
            New-Item -ItemType Directory -Path $parent -Force | Out-Null
        }
    }

    $safetyDir = Join-Path $BackupRoot ("pre-restore-{0}" -f (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
    $existing = @($validated | Where-Object { Test-Path -LiteralPath $_.Destination -PathType Leaf })
    if ($existing.Count -gt 0) {
        New-Item -ItemType Directory -Path $safetyDir -Force | Out-Null
        foreach ($entry in $existing) {
            Copy-Item -LiteralPath $entry.Destination -Destination (Join-Path $safetyDir $entry.BackupFile)
        }
    }

    foreach ($entry in $validated) {
        Copy-Item -LiteralPath $entry.Source -Destination $entry.Destination -Force
        Write-Host "Restored: $($entry.Destination)"
    }
}

switch ($Mode) {
    'Audit'      { Invoke-Audit }
    'Compatibility' { Invoke-Compatibility }
    'Backup'     { Invoke-Backup }
    'ListBackups'{ Invoke-ListBackups }
    'Restore'    { Invoke-Restore }
}
