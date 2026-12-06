# Static guardrails for shipped PowerShell scripts.
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$productionScripts = @(
    (Join-Path $repoRoot 'SpotifyX.ps1'),
    (Join-Path $repoRoot 'Install.ps1'),
    (Join-Path $repoRoot 'Uninstall.ps1')
)

$forbidden = @(
    'Invoke-Expression',
    'Add-MpPreference',
    'Set-MpPreference',
    'Invoke-WebRequest',
    'Invoke-RestMethod',
    'Start-BitsTransfer',
    'DownloadString',
    'DownloadFile',
    'Authorization',
    'Bearer ',
    'Start-Process'
)

foreach ($path in $productionScripts) {
    if (-not (Test-Path -LiteralPath $path)) {
        throw "Required production script missing: $path"
    }

    $content = Get-Content -LiteralPath $path -Raw
    foreach ($term in $forbidden) {
        if ($content.Contains($term)) {
            throw "Unexpected risky pattern '$term' found in $path"
        }
    }
}

Write-Host 'Static safety checks passed for all shipped PowerShell scripts.'
