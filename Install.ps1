[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
if (-not $env:LOCALAPPDATA) { throw 'LOCALAPPDATA is not available for this user.' }

$source = Join-Path $PSScriptRoot 'SpotifyX.ps1'
if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
    throw 'SpotifyX.ps1 was not found beside Install.ps1. Extract the complete project first.'
}

$programsRoot = Join-Path $env:LOCALAPPDATA 'Programs'
$destination = Join-Path $programsRoot 'SpotifyX'
if (Test-Path -LiteralPath $programsRoot) {
    $parent = Get-Item -LiteralPath $programsRoot -Force
    if (-not $parent.PSIsContainer -or (($parent.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)) {
        throw 'The Programs parent is not a normal directory. Refusing to write through it.'
    }
}
if (Test-Path -LiteralPath $destination) {
    $existing = Get-Item -LiteralPath $destination -Force
    if (-not $existing.PSIsContainer -or (($existing.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)) {
        throw 'The SpotifyX install destination is not a normal directory. Refusing to write through it.'
    }
}
New-Item -ItemType Directory -Path $destination -Force | Out-Null
Copy-Item -LiteralPath $source -Destination (Join-Path $destination 'SpotifyX.ps1') -Force
Write-Host "SpotifyX installed for the current Windows user at: $destination"
Write-Host 'No administrator rights or Defender exclusions were requested.'
Write-Host ('Run it with: powershell.exe -NoProfile -File "' + (Join-Path $destination 'SpotifyX.ps1') + '" -Mode Audit')
