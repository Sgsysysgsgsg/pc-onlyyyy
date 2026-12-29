# Portal Play — Windows x64

Run `PortalPlay.bat` from the repository root. It requests administrator permission, then launches the existing one-button PowerShell/WPF interface using the bundled runtime files in `src/Assets`.

Required files:
- `src/Assets/PortalPlay.ps1`
- `src/Assets/usque.exe` (x64)
- `src/Assets/wintun.dll` (AMD64 / x64)

The BAT file is only a launcher; the connection engine and network configuration are still handled by the PowerShell script. Smart App Control or organizational security policy may still block downloaded scripts or executables. Do not disable Windows security protections to run this package.

## First connection
If `config.json` is absent, the app starts the engine's interactive registration flow. Registration creates local credentials. Do not share `config.json`: it contains private connection credentials.

## Logs
Runtime logs are written beside the engine under `src/Assets`:
- `portalplay.log`
- `usque.stdout.log`
- `usque.stderr.log`

The Connected state is shown only after the tunnel trace check succeeds. A successful launch alone does not guarantee that the VPN works on every Windows device.
