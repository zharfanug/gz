# Changelog

## v1.0.0 - 2026-12-04

Rewrite of gz 0.1.x with a new install method and versioning.

### Added
- Install with one command: system-wide to `/opt/gz` (linked as `/usr/local/bin/gz`) or per user to `~/.local/gz`.
- Bash and POSIX `sh` builds; the installer picks one and verifies its SHA-256 checksum.
- `-U` to update.
- `update` and `merge`: `-l` / `--latest` to also move the `latest` tag.

### Changed
- `update` and `merge` no longer move the `latest` tag unless `-l` is given.
- `update` and `merge` push the current branch, not always `main`.
- If gz can't ask for confirmation (script or pipe) and `-y` isn't given, the answer is now "no".
- Each command rejects options it doesn't support.
- `-V` is now `-v`.
- `gz submodule list` is now `gz submodule ls`.
- `gz tag` refuses invalid tag names and says whether it creates or moves the tag.
- `gz submodule rm` also works when given a path with a trailing slash.
- Licensed under GPL-3.0-or-later (was MIT).

### Removed
- Releases on a moving `latest` tag. Releases are now versioned (`v1.0.0`, …).
