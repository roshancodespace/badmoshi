# Remote Coder Protocol (v1)

## 1. Connection

- **URL:** `ws://<lan-ip>:<port>/ws?token=<token>`
- **Auth:** Missing or invalid `token` query parameter rejects the HTTP upgrade with `401 Unauthorized`. Any path other than `/ws` returns `404 Not Found`.
- **Single controller:** Only one authenticated client is active at a time. A new authenticated connection replaces the previous one (the old socket is closed with code `4001`, reason `replaced`).
- **Heartbeat:** The server sends a WebSocket `ping` every 15 s and terminates a socket that missed the previous `pong`.
- **Payload limit:** `maxPayload` is 1 MiB.

## 2. Envelope

All frames are JSON text frames.

```text
App -> Ext   { "id": "17", "type": "edit.insert", "params": { ... } }
Ext -> App   { "id": "17", "ok": true,  "result": { ... } }
             { "id": "17", "ok": false, "error": { "code": "wrong_file", "message": "...", "data": { } } }
Ext -> App   { "event": "cursor.changed", "data": { ... } }
```

- `id` is chosen by the client and echoed back in the response.
- Malformed JSON or an unknown `type` returns `bad_request` and keeps the socket open.
- Unexpected handler errors return `internal`.

## 3. Shared Shapes

- `Path`: root-relative POSIX string (e.g. `src/a.ts`). Absolute paths never leave the extension.
- `Pos`: `{ "line": number, "character": number }` (0-based, UTF-16 code units, matching Dart `String.length`).
- `Selection`: `{ "anchor": Pos, "active": Pos }`.
- `Range`: `{ "start": Pos, "end": Pos }`.
- `EditorState`:
  ```json
  {
    "path": "src/a.ts",
    "languageId": "typescript",
    "version": 3,
    "isDirty": false,
    "eol": "\n",
    "content": "...",
    "selections": [{ "anchor": { "line": 0, "character": 0 }, "active": { "line": 0, "character": 0 } }]
  }
  ```
  When the file exceeds 2,000,000 characters, `content` is `null` and `"tooLarge": true` is included.
- `Resolution`:
  - `{ "status": "open", "path": Path }`
  - `{ "status": "create", "path": Path, "kind": "file" | "folder" }`
  - `{ "status": "ambiguous", "candidates": Path[] }`
  - `{ "status": "none" }`
  - `{ "status": "invalid", "code": ErrorCode, "message": string }`

## 4. Events (Extension → App)

| Event | Data | Source |
| --- | --- | --- |
| `hello` | `{ protocol: 1, workspace: { name }, extensionVersion }` | On connect |
| `state.snapshot` | `{ active: EditorState \| null, tabs: TabInfo[], focused: boolean }` | On connect |
| `window.focused` | `{ focused: boolean }` | `window.onDidChangeWindowState` |
| `editor.active` | `EditorState \| null` | `window.onDidChangeActiveTextEditor` |
| `doc.changed` | `{ path, version, isDirty, changes: [{ range, rangeOffset, rangeLength, text }] }` | `workspace.onDidChangeTextDocument` |
| `cursor.changed` | `{ path, selections }` (40 ms trailing debounce) | `window.onDidChangeTextEditorSelection` |
| `doc.saved` | `{ path, version }` | `workspace.onDidSaveTextDocument` |
| `tabs.changed` | `{ tabs: [{ path, isActive, isDirty }] }` | `window.tabGroups.onDidChangeTabs` |
| `files.changed` | `{ added: Path[], removed: Path[] }` | File watcher |
| `nav.state` | `{ open: boolean, value: string, resolution: Resolution \| null }` | Custom Go/Create QuickPick |
| `diagnostics.changed` | `{ path, items: [{ range, severity: "error" \| "warning" \| "info" \| "hint", message }] }` | `languages.onDidChangeDiagnostics` |

Rules:
- Only `file:` documents inside the workspace root are reported. Untitled buffers, output panels, and files outside the root are ignored.
- Ranges in a single `doc.changed` event refer to the document **before** the change; apply them from highest `rangeOffset` to lowest.
- A `doc.changed` with an empty `changes` array is valid (dirty-state flip).

## 5. Commands (App → Extension)

In **Bluetooth HID mode**, the Flutter app uses `state.get`, `doc.get`, `files.list`, `nav.resolve`, and `nav.shortestQuery` for read-only context and drives all typing, shortcuts (`Ctrl+Alt+J` / `Cmd+Alt+J`, `Enter`, `Ctrl+S`), and editing over BT HID. The direct-RPC commands (`nav.open`, `nav.setValue`, `nav.accept`, `nav.cancel`, `file.open`, `file.create`, `file.save`, `edit.*`, `cursor.set`) remain available as optional direct-RPC primitives.

| Type | Params | Result |
| --- | --- | --- |
| `state.get` | none | `{ active: EditorState \| null, tabs: TabInfo[], focused: boolean }` |
| `doc.get` | `{ path? }` (defaults to active editor) | `EditorState` |
| `files.list` | none | `{ files: Path[], truncated: boolean }` |
| `nav.open` | `{ value? }` (optional direct RPC) | `{ open: true }` |
| `nav.setValue` | `{ value }` (optional direct RPC) | `{ resolution: Resolution, alternatives: Path[] }` |
| `nav.accept` | none (optional direct RPC) | `{ done: true, action: "opened" \| "created_file" \| "created_folder", path }` or `{ done: false, resolution }` |
| `nav.cancel` | none (optional direct RPC) | `{}` |
| `nav.resolve` | `{ query }` (dry run, no UI, no side effects) | `{ resolution: Resolution, alternatives: Path[] }` |
| `nav.shortestQuery` | `{ path, minFragmentLength? }` | `{ query: string }` |
| `file.open` | `{ path }` (optional direct RPC) | `{ path, version }` |
| `file.create` | `{ path }` (optional direct RPC) | `{ path, kind: "file" \| "folder", created: boolean, opened: boolean }` |
| `file.save` | `{ path }` (optional direct RPC) | `{ version }` |
| `edit.insert` | `{ path, text, ifVersion? }` (optional direct RPC) | `{ version, cursor: Pos }` |
| `edit.backspace` | `{ path, count, ifVersion? }` (optional direct RPC) | `{ version, cursor: Pos }` |
| `cursor.set` | `{ path, line, character, anchor? }` (optional direct RPC) | `{ cursor: Pos }` |

## 6. Error Codes

`unauthorized`, `bad_request`, `no_active_editor`, `wrong_file`, `version_mismatch` (`data: { version }`), `not_found`, `exists`, `is_directory`, `outside_workspace`, `forbidden`, `no_picker`, `internal`.
