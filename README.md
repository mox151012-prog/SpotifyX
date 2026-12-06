# SpotifyX

A cautious, inspectable Windows companion for auditing and backing up local Spotify user configuration.

**Status: early development.** The current version does not patch Spotify's application files, download remote code, or bypass Premium/DRM restrictions.

## Safety principles

- No Microsoft Defender exclusions or administrator elevation.
- No telemetry, analytics, token capture, or network reporting.
- No remote script downloads or dynamic remote execution.
- Backups are local; restore verifies SHA-256 before writing.
- Restore creates a safety copy of any existing destination file.
- No Spotify executable/binary modification or signature removal.

## Requirements

- Windows 10 or Windows 11
- Windows PowerShell 5.1 or PowerShell 7

## Quick start

Download the repository and inspect the scripts. Open a **normal, non-elevated** PowerShell window in the extracted folder.

Read-only audit:

```powershell
.\SpotifyX.ps1 -Mode Audit
```

Inspect Spotify executable versions in common install paths (offline, read-only):

```powershell
.\SpotifyX.ps1 -Mode Compatibility
```

This reports detected executable version metadata only; it does not claim a patch is compatible.

Back up supported Spotify preferences (if found):

```powershell
.\SpotifyX.ps1 -Mode Backup
```

List backups:

```powershell
.\SpotifyX.ps1 -Mode ListBackups
```

Restore a backup (close Spotify first):

```powershell
.\SpotifyX.ps1 -Mode Restore -BackupId 20261206-120000-123
```

Use the actual ID shown by `ListBackups`. Restore checks each backup file against its SHA-256 value in the local manifest and makes a safety copy of the current destination before replacing it. This detects payload corruption relative to that manifest; it is not a digital signature or protection against someone who can alter both the payload and manifest.

Optional per-user installation:

```powershell
.\Install.ps1
```

Uninstall the program while preserving reports/backups:

```powershell
.\Uninstall.ps1
```

To remove reports and backups too:

```powershell
.\Uninstall.ps1 -RemoveLocalBackups
```

## Local data

Reports and backups are stored under `%LOCALAPPDATA%\SpotifyX\`. They are not transmitted anywhere. Backups can contain personal app preferences, so treat them as private.

## Static safety check

From the repository root:

```powershell
.\tests\StaticSafety.Tests.ps1
```

This is a simple pattern check, not a substitute for a full security review or runtime testing.

## Limitations

- Backup currently covers only common `prefs` files when present.
- Compatibility inspection detects executable version metadata in common install paths; it does not yet validate or apply UI patches.
- Spotify installation discovery is informational; it does not modify the installation.
- No signed installer or release package is published yet.
- The scripts have not yet been runtime-tested on your PC. Review before running.

SpotifyX is an independent community project and is not affiliated with Spotify AB. Spotify is a trademark of its respective owner.
