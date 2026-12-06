[CmdletBinding()]
param(
    [switch]$RemoveLocalBackups
)

$ErrorActionPreference = 'Stop'
$program = Join-Path $env:LOCALAPPDATA 'Programs\SpotifyX'
if (Test-Path -LiteralPath $program) {
    Remove-Item -LiteralPath $program -Recurse -Force
    Write-Host 'SpotifyX program files removed.'
} else {
    Write-Host 'SpotifyX program folder was not present.'
}

$data = Join-Path $env:LOCALAPPDATA 'SpotifyX'
if ($RemoveLocalBackups) {
    if (Test-Path -LiteralPath $data) {
        Remove-Item -LiteralPath $data -Recurse -Force
        Write-Host 'SpotifyX reports and backups removed.'
    }
} else {
    Write-Host "Local reports and backups were preserved at: $data"
    Write-Host 'To remove them too, rerun with -RemoveLocalBackups.'
}
