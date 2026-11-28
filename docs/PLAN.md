# Remote Coder: VS Code Extension Build Plan

## 1. What this extension is

| Part | Responsibility |
| --- | --- |
| **Extension (this repo)** | LAN WebSocket server. Streams editor state. Executes low-level primitives: insert text, backspace, move cursor, save, open/create files. Provides the custom Go/Create navigator and pairing UX. |
| **Flutter app (later)** | All intelligence: typing speed, bursts, typos and corrections, breaks, switching files every 20–30 lines, per-file progress, every setting. |

The extension is a **stateless executor**. It never decides *when* or *how fast* to type. This keeps it small, and tuning humanization never needs an extension release.

## 2. Locked decisions

| Topic | Decision | Why |
| --- | --- | --- |
| Language and bundler | TypeScript, bundled by esbuild | Current official recommendation; one output file |
| Scaffold | Official `generator-code` with flags | Standard, non-interactive |
| WebSocket | `ws` only | De facto standard; Node has no built-in WS server |
| QR code | `qrcode` | Typing an IP on a phone is painful; this is the only UX dependency |
| Tests | `vitest` on `src/core/` only | Pure logic is the risky part; no extension-host test harness in v1 |
| Text insertion | `TextEditor.edit`, **not** the `type` command | Deterministic: no auto-close, auto-indent, suggestions or format-on-type altering the text. The final file must equal the source exactly |
| Cursor after edits | Always set the selection explicitly | Never rely on implicit cursor movement |
| Paths on the wire | Root-relative POSIX (`src/a.ts`). Absolute paths never leave the extension | Portable, leaks nothing |
| Workspace | First workspace folder only. Local desktop VS Code only | Keeps v1 small |
| Wire format | JSON text frames | Trivial in Dart |
| Auth | Mandatory token | The socket can write files; it is exposed to the whole LAN |
| Server start | Manual by default (`remoteCoder.autoStart` = false) | Do not open a LAN port silently |
| Matching logic | Lives in the extension; the app asks `nav.shortestQuery` | One source of truth, no duplicate logic in Dart |
| Packaging | `vsce package --no-dependencies` | esbuild bundles everything; vsce’s dependency walk assumes an npm layout and fails under pnpm |

## 3. Toolchain and scaffold

Node and pnpm are already installed.

```bash
pnpm add -g yo generator-code
yo code remote-coder -t=ts -q --pkgManager=pnpm --bundle=esbuild
cd remote-coder
```

If `-q` still prompts: choose TypeScript, name `remote-coder`, pnpm, esbuild. If `pnpm add -g` complains about `PNPM_HOME`, run `pnpm setup` and reopen the terminal.

**After generation**

- Delete the sample `helloWorld` command, `src/test/`, and the mocha / `@vscode/test-*` dependencies. Keep the generator’s `esbuild.js`, `tsconfig.json`, `.vscode/launch.json`, `.vscode/tasks.json`, `.vscodeignore` and ESLint config.
- In the esbuild config set `external: ['vscode', 'bufferutil', 'utf-8-validate']`. The last two are optional native add-ons of `ws`; it falls back to pure JS without them.
- `pnpm add ws qrcode`
- `pnpm add -D @types/ws @types/qrcode vitest @vscode/vsce`
- Keep `@types/vscode` equal to the minimum `engines.vscode` the generator wrote. Keep the generator’s `@types/node`.
- Scripts: `typecheck` = `tsc --noEmit`, `test` = `vitest run`, `package` = `vsce package --no-dependencies --allow-missing-repository --skip-license`. Set a placeholder `publisher` (for example `local`) in `package.json`.
- `.vscodeignore` must exclude `node_modules`, `src`, `test`, `scripts`, `docs`, `.vscode`. Only `dist`, `package.json`, `README.md`, `media` ship.
- If pnpm prints “Ignored build scripts”, run `pnpm approve-builds` and allow only `esbuild` (and `@vscode/vsce-sign` if packaging asks).

**Dependency budget (hard limit).** Runtime: `ws`, `qrcode`. Dev: TypeScript, esbuild, ESLint (from generator), `@types/*`, `vitest`, `@vscode/vsce`. Nothing else.

**Manifest requirements**

- `activationEvents`: `onStartupFinished`.
- `capabilities`: `virtualWorkspaces: false` and `untrustedWorkspaces: { supported: false, description: "Opens a network port and edits files." }`.
- Commands: `remoteCoder.start`, `remoteCoder.stop`, `remoteCoder.navigate`, `remoteCoder.copyUrl`, `remoteCoder.regenerateToken`, `remoteCoder.showPanel`.
- Keybinding for `remoteCoder.navigate`: `ctrl+alt+j` (mac `cmd+alt+j`), active when an editor or the workbench has focus. Check it against Keyboard Shortcuts for conflicts.
- Settings: `remoteCoder.port` (default 7337), `remoteCoder.host` (default `0.0.0.0`), `remoteCoder.autoStart` (false), `remoteCoder.excludeGlobs` (default `**/node_modules/**`, `**/.git/**`, `**/dist/**`, `**/build/**`, `**/out/**`, `**/.dart_tool/**`).
- Activity bar container `remoteCoder` with one webview view `remoteCoder.panel`, plus a minimal monochrome `media/icon.svg`.

## 4. Project layout

```text
src/
  extension.ts          wiring only: create modules, register commands, dispose
  config.ts             reads settings
  core/                 PURE TypeScript. No 'vscode' import. Unit-tested
    protocol.ts         message, event, error and shared types
    pathing.ts          normalize, validate, split dir/name
    matcher.ts          tokenize, exact(), fuzzy(), resolve()
    shortestQuery.ts    the 4-step ladder
    network.ts          rank LAN IPv4 addresses
  server/
    wsServer.ts         http + ws, auth, heartbeat, replace-on-connect, broadcast
    router.ts           type -> handler map, error mapping
  editor/
    stateStreamer.ts    VS Code events -> protocol events
    editing.ts          insert, backspace, cursor.set, save
    fileIndex.ts        workspace file list + watcher
    fileOps.ts          open / create (mkdir -p) via workspace.fs
  nav/
    navigator.ts        QuickPick used by the human AND driven remotely
  ui/
    statusBar.ts
    panelView.ts        webview provider + static HTML template
test/                   vitest specs for src/core only
scripts/probe.mjs       <= 50 line CLI client that stands in for the phone
docs/                   PLAN.md, DECISIONS.md, PROTOCOL.md
```

Dependency rule: `core` imports nothing from `vscode`; every other folder may import `core`.

## 5. Protocol (version 1)

### 5.1 Connection

- URL: `ws://<lan-ip>:<port>/ws?token=<token>`.
- Wrong or missing token: reject the upgrade with HTTP 401. Any other path: 404.
- One controller at a time. A new authenticated connection **replaces** the old one (old socket closed with code 4001, reason `replaced`). This makes phone reconnects painless.
- Heartbeat: server sends a WS ping every 15 s and terminates a socket that missed the previous pong.
- `maxPayload`: 1 MiB.

### 5.2 Envelope

```text
App -> Ext   { "id": "17", "type": "edit.insert", "params": { ... } }
Ext -> App   { "id": "17", "ok": true,  "result": { ... } }
             { "id": "17", "ok": false, "error": { "code": "wrong_file", "message": "...", "data": { } } }
Ext -> App   { "event": "cursor.changed", "data": { ... } }
```

Ids are chosen by the app and echoed back. Malformed JSON or an unknown `type` returns `bad_request` and keeps the socket open. Every handler runs inside try/catch; an unexpected throw becomes `internal`. The extension must never crash on bad input.

### 5.3 Shared shapes

- `Path`: root-relative POSIX string.
- `Pos`: `{ line, character }`, 0-based, UTF-16 code units. Dart’s `String.length` is also UTF-16, so offsets match.
- `Selection`: `{ anchor: Pos, active: Pos }`.
- `EditorState`: `{ path, languageId, version, isDirty, eol, content, selections }`. `content` is `null` with `tooLarge: true` when the file exceeds 2,000,000 characters.
- `Resolution`: `{status:"open", path}`, `{status:"create", path, kind:"file"|"folder"}`, `{status:"ambiguous", candidates}`, `{status:"none"}`, `{status:"invalid", code, message}`.

### 5.4 Events (extension to app)

| Event | Data | VS Code source |
| --- | --- | --- |
| `hello` | `{ protocol: 1, workspace: { name }, extensionVersion }` | on connect |
| `state.snapshot` | `{ active: EditorState or null, tabs }` | on connect, and `state.get` |
| `editor.active` | `EditorState` or `null` | `window.onDidChangeActiveTextEditor` |
| `doc.changed` | `{ path, version, isDirty, changes: [{ range, rangeOffset, rangeLength, text }] }` | `workspace.onDidChangeTextDocument` |
| `cursor.changed` | `{ path, selections }`, trailing debounce 40 ms | `window.onDidChangeTextEditorSelection` |
| `doc.saved` | `{ path, version }` | `workspace.onDidSaveTextDocument` |
| `tabs.changed` | `{ tabs: [{ path, isActive, isDirty }] }` | `window.tabGroups.onDidChangeTabs` |
| `files.changed` | `{ added: Path[], removed: Path[] }` | file watcher |
| `diagnostics.changed` | `{ path, items: [{ range, severity: "error" \| "warning" \| "info" \| "hint", message }] }` | `languages.onDidChangeDiagnostics` |

Rules: only `file:` documents inside the workspace root are reported. Untitled buffers, output panels and files outside the root are ignored. Ranges in one `doc.changed` refer to the document **before** the change, so apply them from the highest offset to the lowest. A `doc.changed` with an empty `changes` list is valid (dirty-state flip).

### 5.5 Commands (app to extension)

| Type | Params | Result |
| --- | --- | --- |
| `state.get` | none | snapshot |
| `doc.get` | `{ path? }` (default active) | `EditorState` |
| `files.list` | none | `{ files: Path[], truncated }` |
| `nav.open` | `{ value? }` | `{ open: true }` |
| `nav.setValue` | `{ value }` | `{ resolution, alternatives: Path[] }` |
| `nav.accept` | none | `{ done: true, action: "opened" \| "created_file" \| "created_folder", path }` or `{ done: false, resolution }` |
| `nav.cancel` | none | `{}` |
| `nav.resolve` | `{ query }` (dry run, no UI, no side effects) | `{ resolution, alternatives }` |
| `nav.shortestQuery` | `{ path, minFragmentLength? }` | `{ query }` |
| `file.open` | `{ path }` (existing file only) | `{ path, version }` |
| `file.create` | `{ path }` (same rules as navigator path mode) | `{ path, kind, created }` |
| `file.save` | `{ path }` | `{ version }` |
| `edit.insert` | `{ path, text, ifVersion? }` | `{ version, cursor: Pos }` |
| `edit.backspace` | `{ path, count, ifVersion? }` | `{ version, cursor: Pos }` |
| `cursor.set` | `{ path, line, character, anchor? }` | `{ cursor: Pos }` |

### 5.6 Error codes

`unauthorized`, `bad_request`, `no_active_editor`, `wrong_file`, `version_mismatch` (data: `{ version }`), `not_found`, `exists`, `is_directory`, `outside_workspace`, `forbidden`, `no_picker`, `internal`.

## 6. Navigator (the custom Go/Create system)

One picker serves two users: a human pressing the shortcut, and the app driving it through `nav.*` so the screen shows realistic navigation.

### 6.1 Input grammar

1. Trim. Convert `\` to `/`.
2. If the input contains `/` (including `./name` and `/name`): **path mode**. It is a root-relative exact path. Strip a leading `./` or `/`. A trailing `/` means folder. Spaces are literal.
3. Otherwise **name mode**. Split on whitespace. The last token is the file name; earlier tokens are folder fragments.

Slash means “exact path from root”, space means “fragments”. Never mix the two. This is why `lib/a.txt` never silently means `src/lib/a.txt`.

### 6.2 Path mode

- Validate in `pathing.ts` before touching the filesystem: reject `..` segments, empty segments, absolute paths, the characters `< > : " | ? *` and NUL (`outside_workspace` or `forbidden`), and any path whose first segment is `.git` (`forbidden`).
- Existence is checked with `workspace.fs.stat`, not the index. The filesystem is the truth.
- Existing file: open it. Existing folder typed as a file: `is_directory`.
- Missing: `workspace.fs.createDirectory(parent)` (it creates all missing parents), then write an empty file **only if it still does not exist**, then open it with `preview: false`.
- Trailing `/`: create the folder chain and open nothing.

### 6.2b Name mode matching

- `exact(query)`: files whose basename equals the name token (case-insensitive) **and** where every folder token is a case-insensitive substring of the file’s directory path (root files have an empty directory path).
- `fuzzy(query)` (UI only): same folder filter, basename starts with the token, then basename contains it. Cap at 20.
- Single token: exactly one exact match opens it; several is `ambiguous`; none means **create at project root**.
- Two or more tokens: one exact opens it; several is `ambiguous`; none is `none`. **Multi-token input never creates a file.**
- To create a root file whose name already exists nested, type `./name`.
- A linear scan over the file list is fine. No tries, no fuzzy libraries.

### 6.3 Picker behaviour

- `window.createQuickPick`, `ignoreFocusOut = true`, placeholder showing the grammar (`file.txt · folder/file.txt · frag name.ext · folder/`).
- Set `alwaysShow: true` on **every** item. Otherwise VS Code re-filters and reorders them with its own fuzzy rule.
- Item order: exact matches, then the “Create …” item (when applicable), then fuzzy matches. The top item is always the literal meaning of what was typed.
- Rebuild items on every value change, and also directly inside `nav.setValue`. Do not rely on `onDidChangeValue` firing for programmatic changes.
- Human Enter: act on the highlighted item.
- **Remote `nav.accept` is strict.** It acts only if the resolution is unambiguous (valid path mode, one exact match, or single-token create). Otherwise it returns `{ done: false, resolution }`, opens nothing and leaves the picker open so the app can refine with `nav.setValue`. On success it closes the picker.
- If no picker is open, `nav.setValue`, `nav.accept` and `nav.cancel` return `no_picker`.

### 6.4 shortestQuery(target, minFragmentLength = 3)

Try each step in order. After building a query, verify it with the real `exact()`; accept it only if it returns exactly `[target]`.

1. The basename alone, if it contains no whitespace.
2. `<fragment> <basename>`. The fragment is a **suffix** of one parent folder name. Visit folders from nearest to farthest, and for each length from `minFragmentLength` up to the full folder name. A folder shorter than the minimum is used whole. Skip folder names that contain whitespace.
3. Whole folder names, nearest first, adding one more folder each attempt: `lib ui button.dart`.
4. The root-relative path (`./name` for a root file). A slash makes it exact, so it is always unique.

The app may pass a random `minFragmentLength` per call to vary what it types.

### 6.5 Truth table (write these as tests first)

Test index: `a.txt`, `fake_folder/a.txt`, `nested_1/file.txt`, `src/lib/util.ts`, `src/app/util.ts`, `my docs/my file.txt`.

| Typed | Result |
| --- | --- |
| `test.txt` | create `test.txt` at root |
| `nested_1/file.txt` | open (exists) |
| `nested_2/deep/x.txt` | create `nested_2/deep/`, then the file, then open |
| `utils/` | create the folder only |
| `file.txt` | open `nested_1/file.txt` (unique basename) |
| `a.txt` | ambiguous: `a.txt`, `fake_folder/a.txt` |
| `der a.txt` | open `fake_folder/a.txt` |
| `./a.txt` | open root `a.txt` |
| `./b.txt` | create root `b.txt` |
| `util.ts` | ambiguous: `src/lib/util.ts`, `src/app/util.ts` |
| `lib util.ts` | open `src/lib/util.ts` |
| `zzz util.ts` | none (never creates) |
| `../x` | invalid: `outside_workspace` |
| `.git/config` | invalid: `forbidden` |

| `shortestQuery` target | Query |
| --- | --- |
| `nested_1/file.txt` | `file.txt` |
| `fake_folder/a.txt` | `der a.txt` |
| `a.txt` (root) | `./a.txt` |
| `src/lib/util.ts` | `lib util.ts` |
| `src/app/util.ts` | `app util.ts` |
| `my docs/my file.txt` | `my docs/my file.txt` |

## 7. Editing rules (exact semantics)

- Every edit command requires `path`. If the active editor’s path differs: `wrong_file`. The app must `file.open` first. This prevents typing into the wrong file.
- If `ifVersion` is given and differs from `document.version`: `version_mismatch` with the current version. This catches drift from format-on-save, autosave or a human touching the file.
- **`edit.insert`**: replace the current selection with `text` (an empty selection is a plain insert) via `editor.edit`. Before the edit record `startOffset = document.offsetAt(selection.start)`. VS Code converts line breaks to the document’s EOL, so compute `normalized = text.replace(/\r\n|\n/g, eolString)`. After the edit: `end = document.positionAt(startOffset + normalized.length)`, set `editor.selection` to an empty selection at `end`, then `revealRange` with `TextEditorRevealType.Default` (minimal scroll, like a human).
- **`edit.backspace`**: if the selection is non-empty, delete the selection. Otherwise delete `count` characters before the cursor, treating a CRLF as one character, clamped at the start of the document. Return the new cursor.
- **`cursor.set`**: clamp with `document.validatePosition`; `anchor` omitted means a collapsed cursor; reveal the cursor.
- **`file.open` and navigator opens**: `showTextDocument(doc, { preview: false })` so tabs persist like a normal coding session.
- Do not implement `type` command simulation, bracket pairing or indentation. The app sends the exact characters it wants.

## 8. User experience

**Status bar item (left).** Four states, updated reactively:

- Off: `$(debug-disconnect) Remote Coder: Off` (click starts the server).
- Waiting: `$(broadcast) Remote Coder: Waiting for phone`.
- Connected: `$(check) Remote Coder: Phone connected`.
- Error: `$(error) Remote Coder: Port busy` (another VS Code window owns the port).

The tooltip shows the URL. Clicking opens the panel.

**Panel (webview view).** Vanilla HTML and JS, strict CSP with a nonce, no external resources, VS Code theme variables. The extension pushes state with `postMessage` on every change. Sections:

1. Live status line.
2. Checklist that ticks itself: **Start server** → **Phone on the same Wi-Fi (a network you trust, because the connection is not encrypted)** → **Scan the QR or enter URL + token in the app** → **Connected**.
3. Connection box: URL, QR (SVG generated by `qrcode`, payload = full `ws://…?token=…` URL), Copy URL, Regenerate token, and a text list of any other LAN addresses.
4. Shortcuts: the Go/Create key and a three-line grammar cheat sheet.
5. Preflight warnings, read only, never auto-fixed: `files.autoSave` is not `off`; `editor.formatOnSave` is true; `editor.codeActionsOnSave` is non-empty. One line each saying these change file content mid-typing.

**Silence rule.** No toasts for connect or disconnect (the screen may be recorded). Show an error message only when the server fails to start.

**LAN address choice.** `os.networkInterfaces()`, IPv4 only, skip internal and `169.254.*`. Sort `192.168.*` first, then `10.*`, then `172.16–31.*`, then the rest. The first one goes in the QR. Windows machines with WSL or Hyper-V expose virtual adapters, which is why the others are listed.

## 9. Security (non-negotiable)

- Token: 16 random bytes as hex from `crypto.randomBytes`, stored in `context.globalState`, compared with `crypto.timingSafeEqual`. `Regenerate token` closes every connection.
- Bind `0.0.0.0` by default (required for LAN use). Configurable.
- Every path passes through `pathing.ts` before any filesystem call.
- `maxPayload` 1 MiB. Malformed input never throws out of the router.
- The extension is disabled in Restricted Mode (see manifest).
- Plain `ws://` is accepted for a trusted home network. Do not add TLS in v1.

## 10. Phases

### Phase 1: skeleton, server, state streaming

1. Scaffold and clean up per section 3. Write the manifest, settings and commands.
2. `core/protocol.ts`, `core/pathing.ts`, `core/network.ts` with tests.
3. `server/wsServer.ts` and `server/router.ts`: auth, heartbeat, replace-on-connect, `hello`, error mapping.
4. `editor/stateStreamer.ts` (events from section 5.4 except `files.changed` and `diagnostics.changed`), `editor/editing.ts`, handlers for `state.get`, `doc.get`, `edit.*`, `cursor.set`, `file.save`.
5. Start and Stop commands and a basic status bar item.
6. `scripts/probe.mjs`: connect with the URL, print every event, read JSON commands from stdin.

**Definition of Done:** `pnpm typecheck` and `pnpm test` pass. In the Extension Development Host: a wrong token gets 401; a correct token receives `hello` and a snapshot; `edit.insert` with the right `path` types at the cursor and the cursor lands after the text; a wrong `path` returns `wrong_file`; a stale `ifVersion` returns `version_mismatch`; closing the probe flips the status bar back to Waiting.

### Phase 2: navigator and file operations

1. Write the section 6.5 truth tables as vitest specs **first**, then `core/matcher.ts` and `core/shortestQuery.ts` until they pass.
2. `editor/fileIndex.ts`: `workspace.findFiles('**/*', excludeGlob)` using the setting, a `createFileSystemWatcher` feeding `files.changed`, cap 50,000 files (`truncated: true` beyond that).
3. `editor/fileOps.ts`: open and create per 6.2.
4. `nav/navigator.ts`, the `remoteCoder.navigate` command and keybinding, and handlers for `nav.*`, `file.*`, `files.list`.

**Definition of Done:** every truth-table row passes in unit tests. By hand: the shortcut opens the picker and reproduces the table. Through the probe: `nav.open`, `nav.setValue`, `nav.accept` works for open and create; an ambiguous `a.txt` returns `done: false` with candidates, and refining with `der a.txt` then succeeds; `nav.shortestQuery` returns the expected queries.

### Phase 3: pairing UX and diagnostics

1. Full status bar states, the panel from section 8 (QR, checklist, copy URL, regenerate token, preflight).
2. `diagnostics.changed` event.
3. Friendly error when the port is busy.

**Definition of Done:** the panel reflects connect and disconnect within about a second without reload; the QR decodes to the exact URL; preflight warnings appear when the settings are on; `pnpm package` produces a `.vsix` that installs with `code --install-extension` and works.

### Phase 4: docs and cleanup

`README.md` (setup, firewall note, shortcut), `docs/PROTOCOL.md` (a hand-written copy of section 5 for the Flutter side), remove dead code, final `typecheck`, `test`, `package`.

### Phase 5: BT HID Context Bridge Additions (v2)

See [APP_PLAN.md](./APP_PLAN.md) for the Android Flutter + Bluetooth HID app plan and monorepo layout (`extension/` + `app/`).

1. Stream `window.focused` (`{ focused: boolean }`) on `window.onDidChangeWindowState` and include `focused` in `state.snapshot` so the BT HID app pauses immediately if VS Code loses focus.
2. Stream `nav.state` (`{ open: boolean, value: string, resolution: Resolution | null }`) from `navigator.ts` when the QuickPick opens, changes, or closes so the BT HID app can verify `Ctrl+Alt+J` / `Cmd+Alt+J` navigation deterministically.
3. Keep existing `edit.*` / `file.*` / `cursor.set` handlers intact as optional direct-RPC commands documented in `docs/PROTOCOL.md`.

## 11. Testing

- `vitest` specs for `src/core/**` only: `pathing` (traversal, `.git`, backslashes, forbidden characters, trailing slash), `matcher` (every truth-table row), `shortestQuery` (every row plus a folder shorter than the minimum, and a folder name containing a space), `network` (address ordering).
- Everything touching `vscode` is verified manually with the probe script and the Extension Development Host (F5). No mocks of `vscode`.

## 12. Non-goals (do not build)

- Typing speed, bursts, typos, corrections, breaks, file-switching schedule, per-file progress (all in the app).
- Mouse or coordinate automation (future work).
- Multi-root workspaces, Remote-SSH, WSL, containers, VS Code for the Web.
- TLS, accounts, cloud relay, mDNS or any auto-discovery.
- Webview frameworks, extension-host integration tests, telemetry.
- Closing tabs, deleting or renaming files, terminals, git.
- Simulated keystrokes through the `type` command.
- Any state kept for the app inside the extension (except the token).
- Automatically changing the user’s settings.

## 13. Notes for the Flutter phase (not part of this task)

- Suggested packages: `web_socket_channel` for the socket and `mobile_scanner` for the QR. Check current versions when you start.
- Plain `ws://` to a LAN IP needs platform allowances: Android cleartext traffic (manifest flag or network security config) and, on iOS, a local-network usage description plus the ATS local-networking exception.
- On first start Windows shows a Firewall prompt: allow **Private** networks.
- Per-file progress model in the app: `{ path, sourceText, writtenLength }`. After any file switch: `file.open`, then `cursor.set` to the end of what was written, then `edit.insert` with `ifVersion`. On `version_mismatch`, call `doc.get` and re-sync.
- Typical write loop: `nav.shortestQuery` for the target, then `nav.open`, `nav.setValue` typed character by character at human speed, `nav.accept`.

## 14. Assumptions to confirm before building

1. The `shortestQuery` generator lives in the extension, not in Dart.
2. “`der a.txt`” is read as: a short **suffix of the parent folder name** (default 3 characters, growing only on conflict), a space, then the file name. Matching is substring-based, so a human can type any fragment.
3. A slash always means an exact root-relative path. Fragment search only works with spaces.
4. The phone drives the editor with semantic commands. The extension does not press keys.
5. The server is off until you start it (a setting turns on auto-start).
