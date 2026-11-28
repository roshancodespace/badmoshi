# Remote Coder

LAN WebSocket server for VS Code. Streams editor state and executes low-level editing, cursor, file, and Go/Create navigation commands from a companion client on your local network.

## Setup

1. Install the extension (or run `pnpm release` and install `remote-coder-0.0.1.vsix`).
2. Click **Remote Coder: Off** in the left status bar (or run **Remote Coder: Start Server** from the Command Palette) to start the WebSocket server.
3. Open the **Remote Coder** panel in the Activity Bar to view the connection URL, QR code, and preflight warnings.
4. Connect your phone/client on the same trusted local Wi-Fi network by scanning the QR code or entering the `ws://<ip>:<port>/ws?token=<token>` URL.

> **Firewall note:** On Windows or Linux with a host firewall, allow incoming TCP connections on port `7337` (or your configured `remoteCoder.port`) on **Private** / local home networks. Because the connection uses plain `ws://`, only use Remote Coder on a trusted LAN.

## Navigator Shortcut

Press **`Ctrl+Alt+J`** (macOS: **`Cmd+Alt+J`**) to open the custom Go/Create navigator:

- `file.txt` — open unique match by name, or create at workspace root if none exists
- `frag name.ext` — filter by folder fragment + exact basename (never creates)
- `folder/file.txt` — open or create exact root-relative path (`folder/` creates a folder only)

## Commands & Settings

**Commands:**
- `Remote Coder: Start Server` (`remoteCoder.start`)
- `Remote Coder: Stop Server` (`remoteCoder.stop`)
- `Remote Coder: Go to or Create File` (`remoteCoder.navigate`)
- `Remote Coder: Copy Connection URL` (`remoteCoder.copyUrl`)
- `Remote Coder: Regenerate Token` (`remoteCoder.regenerateToken`)
- `Remote Coder: Show Panel` (`remoteCoder.showPanel`)

**Settings:**
- `remoteCoder.port` (default: `7337`)
- `remoteCoder.host` (default: `"0.0.0.0"`)
- `remoteCoder.autoStart` (default: `false`)
- `remoteCoder.excludeGlobs` (default: `**/node_modules/**`, `**/.git/**`, `**/dist/**`, `**/build/**`, `**/out/**`, `**/.dart_tool/**`)
