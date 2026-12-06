# SpotifyX

A cautious, inspectable Windows companion for backing up and auditing local Spotify client configuration.

**Status: early development. This is not yet a one-click Spotify patcher or a security-audited installer.**

## Safety principles

- No Microsoft Defender exclusions.
- No administrator elevation requested.
- No telemetry, analytics, token capture, or network reporting.
- No remote script downloads or dynamic remote execution.
- Back up before supported changes; provide restore capability.
- Do not bypass Premium entitlements, DRM, or playback restrictions.
- Do not modify Spotify executable binaries or remove their signatures.

## Planned first version

- Read-only discovery of common Spotify installation and user-data locations.
- Local JSON audit report.
- Timestamped backup of selected Spotify user configuration files.
- Restore from a SpotifyX backup, making a safety copy before overwriting.
- SHA-256 hashes for backed-up files.

SpotifyX will store reports and backups locally under `%LOCALAPPDATA%\SpotifyX\`. It will not transmit account data, settings, or credentials.

## Requirements

- Windows 10 or Windows 11
- Windows PowerShell 5.1 or PowerShell 7

## Project status

The initial source and tests are being developed. No signed release package is available yet. Inspect all scripts before running them, and do not run them elevated.

SpotifyX is an independent community project and is not affiliated with Spotify AB. Spotify is a trademark of its respective owner.
