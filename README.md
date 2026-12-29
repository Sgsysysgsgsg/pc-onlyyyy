# Portal Play — Windows x64

This repository builds a single-file Windows launcher named `PortalPlay.exe`.

## Required private/local build assets

Place these files under `src/Assets/` before running the workflow:

- `PortalPlay.ps1` — the reviewed UI/tunnel script.
- `usque.exe` — the x64 engine binary, after checking its origin and license.
- `wintun.dll` — AMD64 DLL from the official Wintun package.

The workflow intentionally fails until all three are present. It does not download an unknown engine binary or package credentials.

## Build

Open Actions → Build PortalPlay Windows EXE → Run workflow. Download the `PortalPlay-Windows-x64` artifact.

The launcher embeds the script and engine files into the EXE and extracts them under LocalAppData at runtime. This raises the effort required to inspect the source but is not tamper-proof or impossible to reverse engineer.

Never commit `config.json`, access tokens, private keys, or user registration credentials.
