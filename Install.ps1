[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$destination = Join-Path $env:LOCALAPPDATA 'Programs\SpotifyX'
New-Item -ItemType Directory -Path $destination -Force | Out-Null

$source = Join-Path $PSScriptRoot 'SpotifyX.ps1'
if (-not (Test-Path -LiteralPath $source)) {
    throw 'SpotifyX.ps1 was not found beside Install.ps1. Extract the complete project first.'
}

Copy-Item -LiteralPath $source -Destination (Join-Path $destination 'SpotifyX.ps1') -Force
Write-Host "SpotifyX installed for the current Windows user at: $destination"
Write-Host 'No administrator rights or Defender exclusions were requested.'
Write-Host 'Run it with: powershell.exe -NoProfile -File "' + (Join-Path $destination 'SpotifyX.ps1') + '" -Mode Audit'
