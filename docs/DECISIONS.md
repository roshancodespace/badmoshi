# Design Decisions

1. **Keybinding `when` clause (`remoteCoder.navigate`)**: Used `"editorFocus || !inputFocus"` so `ctrl+alt+j` / `cmd+alt+j` works in editors and general workbench views without hijacking text inputs like QuickPick or terminal prompts.
2. **Scaffold**: `yo code -q` generated the `tsc` template instead of `esbuild`, so `esbuild.js` and `package.json` were aligned directly with Section 3 of `docs/PLAN.md`.
3. **Phase 1 panel placeholder**: `remoteCoder.panel` is registered in `package.json` per Section 3; its full webview implementation is deferred to Phase 3 (a minimal placeholder or `showPanel` fallback is used if needed in Phase 1).
4. **VS Code engine version**: Lowered `engines.vscode` and `@types/vscode` from `^1.146.0` to `^1.138.0` so the VSIX installs in VS Code / Antigravity `1.138.0`.
5. **v2 Hybrid Architecture (`APP_PLAN.md`)**: Companion app is Android-only using `BluetoothHidDevice` (`minSdk 28`, US QWERTY keymap, spoofable keyboard names) for all keystrokes/shortcuts, while the VS Code extension WebSocket serves as the read-only live context sensor (with two small additions planned in Phase 5: `window.focused` and `nav.state`). Existing `edit.*` / `file.*` WS handlers remain intact. Monorepo layout will split into `extension/` and `app/`.

