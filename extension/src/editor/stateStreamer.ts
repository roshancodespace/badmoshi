import * as vscode from 'vscode';
import { toWorkspaceRelative } from '../core/pathing.js';
import type {
  DocChange,
  EditorState,
  Pos,
  Selection,
  StateSnapshot,
  TabInfo,
} from '../core/protocol.js';

const MAX_CONTENT_CHARS = 2_000_000;
const CURSOR_DEBOUNCE_MS = 40;

export function getWorkspaceRoot(): vscode.Uri | null {
  return vscode.workspace.workspaceFolders?.[0]?.uri ?? null;
}

export function docToRelativePath(doc: vscode.TextDocument): string | null {
  if (doc.uri.scheme !== 'file') {
    return null;
  }
  const root = getWorkspaceRoot();
  if (!root) {
    return null;
  }
  return toWorkspaceRelative(doc.uri.fsPath, root.fsPath);
}

export function toPos(pos: vscode.Position): Pos {
  return { line: pos.line, character: pos.character };
}

export function toSelection(sel: vscode.Selection): Selection {
  return { anchor: toPos(sel.anchor), active: toPos(sel.active) };
}

export function buildEditorState(
  doc: vscode.TextDocument,
  selections: readonly vscode.Selection[],
): EditorState | null {
  const relPath = docToRelativePath(doc);
  if (!relPath) {
    return null;
  }
  const text = doc.getText();
  const tooLarge = text.length > MAX_CONTENT_CHARS;
  return {
    path: relPath,
    languageId: doc.languageId,
    version: doc.version,
    isDirty: doc.isDirty,
    eol: doc.eol === vscode.EndOfLine.CRLF ? '\r\n' : '\n',
    content: tooLarge ? null : text,
    ...(tooLarge ? { tooLarge: true } : {}),
    selections: selections.map(toSelection),
  };
}

export function getOpenTabs(): TabInfo[] {
  const root = getWorkspaceRoot();
  if (!root) {
    return [];
  }
  const tabs: TabInfo[] = [];
  for (const group of vscode.window.tabGroups.all) {
    for (const tab of group.tabs) {
      if (!(tab.input instanceof vscode.TabInputText)) {
        continue;
      }
      if (tab.input.uri.scheme !== 'file') {
        continue;
      }
      const relPath = toWorkspaceRelative(tab.input.uri.fsPath, root.fsPath);
      if (!relPath) {
        continue;
      }
      tabs.push({
        path: relPath,
        isActive: tab.isActive && group.isActive,
        isDirty: tab.isDirty,
      });
    }
  }
  return tabs;
}

export function getStateSnapshot(): StateSnapshot {
  const editor = vscode.window.activeTextEditor;
  const active = editor ? buildEditorState(editor.document, editor.selections) : null;
  return {
    active,
    tabs: getOpenTabs(),
    focused: vscode.window.state.focused,
  };
}

export function registerStateStreamer(
  sendEvent: (event: string, data: unknown) => void,
): vscode.Disposable {
  let cursorTimer: NodeJS.Timeout | null = null;

  const disposables: vscode.Disposable[] = [
    vscode.window.onDidChangeActiveTextEditor((editor) => {
      const state = editor ? buildEditorState(editor.document, editor.selections) : null;
      sendEvent('editor.active', state);
    }),

    vscode.workspace.onDidChangeTextDocument((event) => {
      const relPath = docToRelativePath(event.document);
      if (!relPath) {
        return;
      }
      const changes: DocChange[] = event.contentChanges.map((c) => ({
        range: { start: toPos(c.range.start), end: toPos(c.range.end) },
        rangeOffset: c.rangeOffset,
        rangeLength: c.rangeLength,
        text: c.text,
      }));
      sendEvent('doc.changed', {
        path: relPath,
        version: event.document.version,
        isDirty: event.document.isDirty,
        changes,
      });
    }),

    vscode.window.onDidChangeTextEditorSelection((event) => {
      const relPath = docToRelativePath(event.textEditor.document);
      if (!relPath) {
        return;
      }
      const selections = event.selections.map(toSelection);
      if (cursorTimer) {
        clearTimeout(cursorTimer);
      }
      cursorTimer = setTimeout(() => {
        cursorTimer = null;
        sendEvent('cursor.changed', { path: relPath, selections });
      }, CURSOR_DEBOUNCE_MS);
    }),

    vscode.workspace.onDidSaveTextDocument((doc) => {
      const relPath = docToRelativePath(doc);
      if (!relPath) {
        return;
      }
      sendEvent('doc.saved', { path: relPath, version: doc.version });
    }),

    vscode.window.tabGroups.onDidChangeTabs(() => {
      sendEvent('tabs.changed', { tabs: getOpenTabs() });
    }),

    vscode.window.onDidChangeWindowState((state) => {
      sendEvent('window.focused', { focused: state.focused });
    }),

    // diagnostics.changed
    vscode.languages.onDidChangeDiagnostics((event) => {
      const root = getWorkspaceRoot();
      if (!root) {
        return;
      }
      for (const uri of event.uris) {
        if (uri.scheme !== 'file') {
          continue;
        }
        const relPath = toWorkspaceRelative(uri.fsPath, root.fsPath);
        if (!relPath) {
          continue;
        }
        const severityName = ['error', 'warning', 'info', 'hint'] as const;
        const items = vscode.languages.getDiagnostics(uri).map((d) => ({
          range: { start: toPos(d.range.start), end: toPos(d.range.end) },
          severity: severityName[d.severity] ?? 'hint',
          message: d.message,
        }));
        sendEvent('diagnostics.changed', { path: relPath, items });
      }
    }),

    {
      dispose: () => {
        if (cursorTimer) {
          clearTimeout(cursorTimer);
          cursorTimer = null;
        }
      },
    },
  ];

  return vscode.Disposable.from(...disposables);
}

