# SpotifyX

A cautious, inspectable Windows companion for auditing and backing up local Spotify user configuration.

**Status: early development.** The current version does not patch Spotify's application files, download remote code, or bypass Premium/DRM restrictions.

## Safety principles

- No Microsoft Defender exclusions or administrator elevation.
- No telemetry, analytics, token capture, or network reporting.
- No remote script downloads or dynamic remote execution.
- Backups are built in a temporary folder, verified against the source, then moved into the completed-backup list. The manifest records the original path and a distinct payload name for each supported preference file.
- Restore stages and verifies every payload beside its destination before replacing live preferences.
- Restore creates verified safety copies of existing destination files and attempts rollback if a later replacement fails.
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

Inspect Spotify desktop executable metadata and Microsoft Store package metadata (offline, read-only):

```powershell
.\SpotifyX.ps1 -Mode Compatibility
```

This reports detected desktop executable and/or Microsoft Store package metadata. Detection does not establish patch compatibility; SpotifyX does not implement or apply patches.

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

Use the actual ID shown by `ListBackups`. Restore checks each backup file against its SHA-256 value in the local manifest, stages and re-verifies all payloads, and makes verified safety copies of existing destinations before replacing them. If a later replacement fails, SpotifyX attempts to roll back files already replaced. This is best-effort recovery, not a fully atomic transaction: power loss, disk failure, permissions changes, or a failed rollback can still require manual recovery. Keep Spotify closed during restore. The hash detects payload corruption relative to the local manifest; it is not a digital signature or protection against someone who can alter both the payload and manifest.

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

- Backup covers common desktop `prefs` files and, for the Microsoft Store package `SpotifyAB.SpotifyMusic`, the package-root `LocalState\\Spotify\\prefs` plus direct `Users\\<profile>\\prefs` files when present. It deliberately excludes caches, browser storage, offline media, and other databases.
- Compatibility inspection detects desktop executable metadata in common paths and Microsoft Store package metadata through the local Windows Appx cmdlet. Detection does not establish patch compatibility; UI patch validation and application are not implemented.
- Spotify installation discovery is informational; it does not modify the installation.
- No signed installer or release package is published yet.
- CI exercises the scripts using temporary test profiles on GitHub-hosted Windows; this is not a test on your own PC or live Spotify profile.
- The installer writes only to the current user's Programs folder. The uninstaller preserves reports and backups unless `-RemoveLocalBackups` is explicitly supplied.

SpotifyX is an independent community project and is not affiliated with Spotify AB. Spotify is a trademark of its respective owner.
