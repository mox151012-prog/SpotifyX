[CmdletBinding()]
param(
    [switch]$RemoveLocalBackups
)

$ErrorActionPreference = 'Stop'
if (-not $env:LOCALAPPDATA) { throw 'LOCALAPPDATA is not available for this user.' }

$program = Join-Path (Join-Path $env:LOCALAPPDATA 'Programs') 'SpotifyX'
$expectedProgram = [System.IO.Path]::GetFullPath($program).TrimEnd([System.IO.Path]::DirectorySeparatorChar)
if ($expectedProgram -ne [System.IO.Path]::GetFullPath((Join-Path $env:LOCALAPPDATA 'Programs\SpotifyX')).TrimEnd([System.IO.Path]::DirectorySeparatorChar)) {
    throw 'Program removal path validation failed.'
}
if (Test-Path -LiteralPath $program) {
    $item = Get-Item -LiteralPath $program -Force
    if (-not $item.PSIsContainer -or (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)) {
        throw 'The SpotifyX program path is not a normal directory. Refusing recursive removal.'
    }
    Remove-Item -LiteralPath $program -Recurse -Force
    Write-Host 'SpotifyX program files removed.'
} else {
    Write-Host 'SpotifyX program folder was not present.'
}

$desktop = [Environment]::GetFolderPath('Desktop')
$shortcutPath = Join-Path $desktop 'SpotifyX.lnk'
if (Test-Path -LiteralPath $shortcutPath -PathType Leaf) {
    try {
        $shell = New-Object -ComObject WScript.Shell
        $shortcut = $shell.CreateShortcut($shortcutPath)
        if ($shortcut.TargetPath -eq (Join-Path $PSHOME 'powershell.exe') -and $shortcut.Arguments -like '*SpotifyX.Gui.ps1*') {
            Remove-Item -LiteralPath $shortcutPath -Force
        }
    } catch {
        Write-Warning ('Could not inspect the SpotifyX desktop shortcut: ' + $_.Exception.Message)
    }
}

$data = Join-Path $env:LOCALAPPDATA 'SpotifyX'
if ($RemoveLocalBackups) {
    if (Test-Path -LiteralPath $data) {
        $dataItem = Get-Item -LiteralPath $data -Force
        if (-not $dataItem.PSIsContainer -or (($dataItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)) {
            throw 'The SpotifyX data path is not a normal directory. Refusing recursive removal.'
        }
        Remove-Item -LiteralPath $data -Recurse -Force
        Write-Host 'SpotifyX reports and backups removed.'
    }
} else {
    Write-Host "Local reports and backups were preserved at: $data"
    Write-Host 'To remove them too, rerun with -RemoveLocalBackups.'
}
