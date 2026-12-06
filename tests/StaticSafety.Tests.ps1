# Lightweight static safety checks; run from the repository root.
$ErrorActionPreference = 'Stop'
$script = Get-Content -LiteralPath (Join-Path $PSScriptRoot '..\SpotifyX.ps1') -Raw

$forbidden = @(
    'Invoke-Expression',
    'Add-MpPreference',
    'Set-MpPreference',
    'Authorization',
    'Bearer ',
    'Invoke-WebRequest',
    'Start-BitsTransfer'
)

foreach ($term in $forbidden) {
    if ($script.Contains($term)) {
        throw "Unexpected risky pattern found in SpotifyX.ps1: $term"
    }
}

Write-Host 'Static safety checks passed.'
