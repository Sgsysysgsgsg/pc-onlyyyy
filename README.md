# Portal Play — Windows x64

This package contains the Windows single-file launcher project and the supplied x64 engine/Wintun assets.

## Build
Push these files to `Sgsysysgsgsg/pc-onlyyyy` on `main`, then open Actions → Build PortalPlay Windows EXE → Run workflow. Download the `PortalPlay-Windows-x64` artifact after a successful run.

## Important security note
The launcher currently embeds the PowerShell UI script and extracts it under `%LOCALAPPDATA%\\PortalPlay` at runtime before starting it hidden. This removes loose script files from the distribution folder but does not provide strong source-code protection; a user with access to the machine can inspect the extracted script. A true compiled rewrite of the tunnel/UI logic is required for stronger protection.

No `config.json`, private key, or access token is included. Registration creates local credentials on first connection.
