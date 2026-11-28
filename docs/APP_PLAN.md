# Remote Coder: Android Flutter App & BT HID Bridge Plan

*v2 Plan · Android-only Flutter app + Bluetooth HID keyboard bridge + VS Code WebSocket context sync*

## 1. Architecture Overview

Two halves working together like a real human developer:

| Part | Role |
| --- | --- |
| **Bluetooth HID Bridge (Phone → PC OS)** | Phone registers as a physical Bluetooth HID keyboard (`BluetoothHidDevice`) with a spoofable device name. Sends **all** keystrokes and shortcuts (`Ctrl+Alt+J`, navigator queries, `Enter`, code characters, `Backspace`, `Ctrl+S`). |
| **VS Code Extension WebSocket (PC → Phone)** | **Read-only live context & safety sensor** (plus `nav.shortestQuery`). Streams active file, `doc.changed` deltas, `cursor.changed`, `files.list`, `window.focused`, and `nav.state`. Never streams text edits in automation mode. |

### Why Both Together

1. **Zero detectable text-injection APIs:** Every character and shortcut arrives as real hardware Bluetooth HID input.
2. **Focus safety:** `window.focused` pauses typing instantly if the user alt-tabs out of VS Code.
3. **Auto-close / auto-indent awareness:** Reading `doc.changed` + `cursor.changed` replaces blind "editor assist" guesswork — the app sees the actual whitespace and auto-closed brackets/quotes in VS Code and steps over or reconciles them deterministically.
4. **Deterministic QuickPick navigation:** App presses `Ctrl+Alt+J` (`Cmd+Alt+J` on macOS) via HID, waits for `nav.state { open: true }`, types `nav.shortestQuery` via HID, verifies `resolution`, and presses `Enter` via HID.

---

## 2. Monorepo Layout (Phase 0 Migration)

```text
badmoshi/
  AGENTS.md
  docs/
    PLAN.md             VS Code extension plan (Phases 1-5)
    APP_PLAN.md         This plan (Android Flutter app)
    PROTOCOL.md         Shared WebSocket v1+ protocol spec
    DECISIONS.md        Logged architectural choices
  extension/            Existing VS Code extension (moved from repo root)
  app/                  Flutter Android app
    android/
      app/src/main/kotlin/.../
        MainActivity.kt
        HidBridgePlugin.kt      BluetoothHidDevice + adapter name + bonding + battery exemption
        HidDescriptor.kt        Standard 8-byte boot keyboard + 1-byte LED report
        HidKeepAliveService.kt  Minimal foreground service during active automation
    lib/
      main.dart
      app_state.dart            Plain ChangeNotifier coordinator (BT + WS + Runner)
      core/                     PURE Dart (no flutter imports). Unit-tested
        keymap.dart             US QWERTY -> (hidUsage, modifiers) + adjacent typo map
        github_url.dart         Parse public GitHub URL -> archive zip URL
        zip_filter.dart         Wrapper-strip, binary check, default globs, file tree
        editor_mirror.dart      Apply doc.changed deltas, track cursor & nav.state
        sync_reconciler.dart    Reconcile live buffer (auto-indent / auto-close / drift)
        humanizer.dart          Bursts, typos, casual breaks (1-2m), deep breaks (5-10m), limits
        config.dart             Typed settings model
      hid/
        hid_bridge.dart         MethodChannel / EventChannel wrapper for Kotlin plugin
      ws/
        ws_client.dart          WebSocket connection, RPC requests, event stream
      import/
        project_importer.dart   Local zip file picker + GitHub HTTP zip download
      engine/
        automation_runner.dart  Orchestrates nav -> type -> reconcile -> break -> save
      ui/
        theme.dart              Material 3 light + deep charcoal dark theme
        home_shell.dart         3-tab Material 3 navigation: Keyboard | Auto typer | Settings
        keyboard_view.dart      BT connection card, quick pills, soft QWERTY/123 keyboard
        autotyper_view.dart     ELAPSED/WPM/LEFT card, import card, humanize sliders, Start CTA
        file_tree_sheet.dart    Folder/file include-exclude tree & unsupported-char summary
        settings_view.dart      VS Code WS link, Appearance, Permissions, Background cards
        qr_scan_sheet.dart      Camera QR scanner for VS Code extension URL
    test/                       Pure Dart unit tests for lib/core/**
```

Dependency rule: `lib/core/` never imports `package:flutter/*`.

---

## 3. UI Structure (Inspired by Previous Koder App)

Three clean Material 3 bottom tabs — **Keyboard** | **Auto typer** | **Settings** — with light & deep-charcoal dark themes and **zero verbose raw/hex log consoles**.

1. **Keyboard Tab** (works immediately when BT HID is connected; VS Code WS not required)
   - **Connection Card:** `"Connected to <HOST>"` (or `"Not connected"`), chevron/menu to connect/disconnect/switch bonded devices.
   - **Quick Pill Row:** `[Bluetooth status]` · `[👤 Spoofed Name]` (tap to switch/edit spoofed keyboard name) · `[🌐 Make discoverable]`.
   - **Clean Workspace Area:** Instead of raw HID hex logs, shows a compact VS Code connection pill (`VS Code: Connected` / `Not linked`) + quick host shortcut chips (`Esc`, `Tab`, `Ctrl+S`, `Ctrl+Alt+J`) above the keyboard.
   - **Soft Keyboard:** Number row `1–0` with optional shifted symbol hints (`! @ # ...`), `Q–P`, `A–L` + Backspace, sticky `Shift` / `Ctrl` + `Z–M` + `Enter`, `123` symbol layer + `Space` + `← ↓ ↑ →` arrows. Respects key size (`Compact` / `Comfortable` / `Large`) and haptic feedback settings.

2. **Auto typer Tab** (disabled/locked until **both** BT HID and VS Code WS are connected)
   - **Header + VS Code Link Pill:** `"Auto typer — Types your code into the connected host, the way a person would."` + quick VS Code connection badge (tap to scan QR / enter URL).
   - **Live Metrics Card:** `ELAPSED` | `WPM` | `LEFT`, plus a single clean status banner when active (e.g., `Typing lib/main.dart · line 42/118`, `Opening via navigator…`, `Casual break · 1m 18s left`, `Paused · VS Code lost focus`).
   - **Project Import Card:** Replaces single-snippet paste box with:
     - **Import `.zip`** (local file picker) and **GitHub URL** (public repo)
     - Summary line (`14 / 22 files selected · 4,820 chars`), **Select files** button (folder/file exclusion tree), and **Clear**.
   - **Humanize Typing Card:**
     - Toggle (`Mistakes, bursts and thinking pauses`)
     - `Mistake rate` slider (0%–5%)
     - `Typing speed` range slider (e.g. `22–34 WPM` up to `120 WPM`)
     - `Burstiness` slider (%)
     - `Casual breaks` toggle + min/max (`1–2 min` default)
     - `Deep coding breaks` toggle (`5–10 min pauses on long sessions`)
   - **Session Time Limit Card:** `Off` | `1 h` | `5 h` | `10 h` | `Custom` (counts active typing time, excludes breaks).
   - **Floating Pill CTA:** `[ ▶ Start typing ]` (disabled with clear reason when BT or WS disconnected; becomes `[ ⏸ Pause ]` / `[ ⏹ Stop ]` while running).

3. **Settings Tab**
   - **VS Code Bridge Card:** Status, **Scan QR** button, URL text field, Auto-reconnect toggle, Host OS shortcut mode (`Windows/Linux Ctrl` vs `macOS Cmd`).
   - **Appearance Card:** `Dark theme` (deep charcoal keyboard surface), `Haptic feedback`, `Shifted symbol hints`, `Key size` (`Compact` / `Comfortable` / `Large`).
   - **Permissions Card:** `Nearby devices` status, `Bluetooth` status, `Camera` status, `App settings` shortcut.
   - **Background Card:** `Notifications` status, `Battery optimization` (`Exempt` / request exemption button) with helper text explaining long sessions stay alive in background.

---

## 4. Locked Decisions & Dependency Budget

| Topic | Decision | Why |
| --- | --- | --- |
| Platform | Android only (`minSdk = 28`) | `BluetoothHidDevice` requires Android 9+; iOS does not allow BT HID keyboard emulation |
| State management | Built-in `ChangeNotifier` / `ValueNotifier` | Zero framework overhead, modular, no overengineering |
| BT HID layer | Custom Kotlin plugin (~3 small files) | Full control over SDP descriptor, key-down/key-up timing, `BluetoothAdapter.setName` |
| Keyboard layout | US QWERTY table (`lib/core/keymap.dart`) | Clean data table; easily swappable for other layouts later |
| Host OS shortcuts | Setting: `Windows/Linux` (`Ctrl`) or `macOS` (`Cmd`) | Controls `Ctrl+Alt+J` vs `Cmd+Alt+J` and `Ctrl+S` vs `Cmd+S` |
| GitHub import | Public repo archive `.zip` via HTTP | Zero OAuth/API-token complexity; handles `HEAD` or `/tree/<branch>` |
| Mode gating | Keyboard works with BT only; Automation disabled until **both** BT HID & WS connected | Matches user workflow and prevents blind typing |
| UI logging | No scrolling log console | Clean single-status card showing phase, current file, progress, and break countdown |
| Code comments | Non-obvious "why" only | Keep codebase clean and concise |

**Flutter `pubspec.yaml` dependency budget (hard limit):**
- `web_socket_channel` — WS client
- `mobile_scanner` — Scan VS Code panel QR code
- `file_picker` — Pick local `.zip`
- `archive` — Extract `.zip` in Dart
- `http` — Fetch public GitHub archive `.zip`
- `shared_preferences` — Persist last BT device, spoofed name, last WS URL, humanization & appearance config

Nothing else (no Riverpod, Bloc, GetX, Freezed, Dio, etc.).

---

## 5. Bluetooth HID Bridge Spec (Android Kotlin)

### 5.1 HID Descriptor & Reports

- Standard 8-byte Keyboard Input Report (`Report ID 1` or single report):
  - Byte 0: Modifier bitmask (`LCtrl=0x01, LShift=0x02, LAlt=0x04, LGui=0x08`)
  - Byte 1: `0x00`
  - Bytes 2–7: Key usage IDs (single active key in byte 2, followed by release `[0,0,0,0,0,0,0,0]`)
- 1-byte LED Output Report (`NumLock`, `CapsLock`, `ScrollLock`) acknowledged via `onSetReport` and forwarded to Dart so CapsLock warnings can be surfaced if enabled on host.
- **Key tap timing:** `sendReport(down)` → 10–16 ms dwell → `sendReport(up)`. Mandatory release ensures consecutive duplicate chars (`ll`, `00`) never drop.

### 5.2 Spoofable Device Names & Pairing

- Presets: `Koder` / `Generic Bluetooth Keyboard`, `Logitech K380`, `Keychron K2`, `Dell KB216`, `Apple Magic Keyboard`, `Microsoft Bluetooth Keyboard`, plus custom text input.
- Applied via:
  1. `BluetoothAdapter.setName(spoofName)` (when `BLUETOOTH_CONNECT` granted)
  2. `BluetoothHidDeviceAppSdpSettings(spoofName, "Wireless Keyboard", "Generic", SUBCLASS1_COMBO, descriptor)`
- UI includes a brief 1-line note: host OS caches BT names from initial pairing, so changing the spoofed name affects new pairings (or after forgetting & re-pairing).

### 5.3 Connection, Auto-Connect & Keepalive

- States streamed to Dart: `bluetoothOff`, `missingPermissions`, `unregistered`, `disconnected`, `connecting`, `connected(name, address)`.
- Lists `adapter.bondedDevices` for one-tap manual connect/disconnect.
- "Make discoverable" triggers `ACTION_REQUEST_DISCOVERABLE` (120 s).
- Optional **Auto-connect on launch**: reconnects to last bonded device address when HID profile registers.
- **Foreground service (`HidKeepAliveService`):** Starts when automation begins and stops when automation stops/finishes, preventing Android Doze from killing BT HID or WS during 1–2 min / 5–10 min breaks.

---

## 6. Humanization & Closed-Loop Typing Engine

### 6.1 Humanization Parameters

| Parameter | Default / Range | Behavior |
| --- | --- | --- |
| Typing speed | 22–34 WPM default (range 15–120 WPM) | Randomized per-character delay derived from WPM range |
| Burstiness | 0%–100% (default 18%) | Controls burst length and speed variation with brief pauses between bursts/lines |
| Mistake rate | 0%–5% (default 1%) | Picks adjacent key on QWERTY map, pauses 140–320 ms, sends `Backspace`, pauses 90–180 ms, types right key |
| Casual breaks | Enabled, every 8–15 min, duration **1–2 min** (configurable) | Pauses cleanly at a safe line boundary with live countdown |
| Deep coding breaks | Toggle, every 35–55 min, duration **5–10 min** (configurable) | Simulates stepping away after long coding stretch with live countdown |
| Session time limit | `Off` / `1 h` / `5 h` / `10 h` / `Custom` | Counts active typing time only (excludes breaks) and stops cleanly at limit |

### 6.2 Closed-Loop Execution Steps

1. **Pre-check:** Require `btConnected && wsConnected && windowFocused`.
2. **Open / Create file (via custom VS Code Navigator):**
   - Call `nav.shortestQuery({ path })` over WS.
   - Send `Ctrl+Alt+J` (`Cmd+Alt+J` on macOS) via BT HID; await `nav.state { open: true }`.
   - Type query chars via BT HID at human speed.
   - Once `nav.state` shows `value == query` and `resolution` is `open` or `create`, press `Enter` via BT HID; await `editor.active.path == path`.
3. **Type & Reconcile:**
   - Track `writtenIndex` against `targetContent` (normalized `\n`, unsupported non-ASCII chars flagged at import).
   - Monitor live `EditorMirror` buffer (`doc.changed`, `cursor.changed`):
     - **Auto-indent:** After `\n`, if VS Code inserted matching leading spaces before cursor, advance `writtenIndex` past them automatically instead of typing double indent.
     - **Auto-close:** If VS Code inserted closing `)` / `]` / `}` / `"` / `'` after cursor, step over / overtype cleanly and verify resulting buffer matches `targetContent[0..writtenIndex]`.
     - **Focus / Drift guard:** If `window.focused` becomes `false` or active file changes unexpectedly, pause immediately (`"Paused — VS Code lost focus"`) and wait for resume.
4. **Save:** Send `Ctrl+S` (`Cmd+S` on macOS) via BT HID on file completion (await `doc.saved`).

---

## 7. Phased Execution Plan

### Phase 0: Monorepo Restructure & Extension Phase 5
1. Move current extension files into `badmoshi/extension/` (keep root `AGENTS.md`, `docs/`, `.git/`).
2. Implement Extension Phase 5:
   - Add `window.focused` event + `focused` in `state.snapshot` (`extension/src/editor/stateStreamer.ts`).
   - Add `nav.state` event from `extension/src/nav/navigator.ts`.
   - Update `docs/PROTOCOL.md` noting `edit.*` / `file.*` are optional when driving via BT HID.
3. Verify `extension/` `pnpm release` passes cleanly.

### Phase 1: Flutter Scaffold & Pure Core Logic (`app/lib/core/` + tests)
1. `flutter create --org com.remotecoder --platforms android app` (via `~/fvm/default/bin/flutter`).
2. Implement `keymap.dart`, `github_url.dart`, `zip_filter.dart`, `editor_mirror.dart`, `sync_reconciler.dart`, `humanizer.dart`, `config.dart`.
3. Write `flutter test` unit tests for all `lib/core/` modules (QWERTY scan codes, `doc.changed` delta application, auto-indent/auto-close reconciliation, GitHub URL normalization, zip binary filtering, humanizer break/typo/limit logic).

### Phase 2: Android Bluetooth HID Bridge + Keyboard Tab
1. Write Kotlin `HidDescriptor.kt`, `HidBridgePlugin.kt`, `HidKeepAliveService.kt` + `AndroidManifest.xml` permissions (`minSdk = 28`).
2. Wire `lib/hid/hid_bridge.dart` + Settings permissions/battery cards.
3. Build `home_shell.dart`, `theme.dart`, `keyboard_view.dart`, and `settings_view.dart` matching the Koder UI design (without raw HID hex logs), with spoofable keyboard name selector, bonded devices, and working soft QWERTY/123 keyboard.

### Phase 3: VS Code WebSocket Client + Zip/GitHub Importer
1. Implement `lib/ws/ws_client.dart` + `qr_scan_sheet.dart` + VS Code status integration.
2. Implement `lib/import/project_importer.dart` + `file_tree_sheet.dart` (local `.zip` + public GitHub archive + folder/file exclusion tree + non-ASCII check).
3. Gate Auto typer `Start typing` CTA cleanly behind `btConnected && wsConnected`.

### Phase 4: Automation Engine, Auto Typer Tab & Polish
1. Implement `lib/engine/automation_runner.dart` + full `autotyper_view.dart` (ELAPSED/WPM/LEFT card, import summary, humanize sliders, session limit, clean status banner).
2. End-to-end verification on physical Android device paired to PC running VS Code + Remote Coder extension.

---

## 8. Non-Goals (App v1)
- iOS support (no `BluetoothHidDevice` API on iOS).
- Private GitHub repo auth / OAuth flows.
- Non-US physical keyboard layouts (deferred to customizable keymap later).
- Verbose raw HID hex or debug log viewers in the UI.
- Cloud relay or account system.
