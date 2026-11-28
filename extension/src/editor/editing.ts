import * as vscode from 'vscode';
import { validatePath } from '../core/pathing.js';
import { protocolError } from '../core/protocol.js';
import type { CommandHandler } from '../server/router.js';
import {
  buildEditorState,
  docToRelativePath,
  getStateSnapshot,
  getWorkspaceRoot,
  toPos,
} from './stateStreamer.js';

function requireValidatedPath(raw: unknown): string {
  if (typeof raw !== 'string') {
    throw protocolError('bad_request', '"path" must be a string.');
  }
  const res = validatePath(raw);
  if (!res.ok) {
    throw protocolError(res.code, res.message);
  }
  return res.path;
}

function requireActiveEditorForPath(
  params: Record<string, unknown>,
  checkVersion: boolean,
): { editor: vscode.TextEditor; path: string } {
  const targetPath = requireValidatedPath(params.path);
  const editor = vscode.window.activeTextEditor;
  if (!editor) {
    throw protocolError('no_active_editor', 'No active text editor.');
  }
  const activePath = docToRelativePath(editor.document);
  if (activePath !== targetPath) {
    throw protocolError('wrong_file', `Active editor is "${activePath ?? 'none'}", expected "${targetPath}".`);
  }
  if (checkVersion && params.ifVersion !== undefined) {
    if (typeof params.ifVersion !== 'number') {
      throw protocolError('bad_request', '"ifVersion" must be a number.');
    }
    if (editor.document.version !== params.ifVersion) {
      throw protocolError('version_mismatch', 'Document version mismatch.', {
        version: editor.document.version,
      });
    }
  }
  return { editor, path: targetPath };
}

function isPosObject(value: unknown): value is { line: number; character: number } {
  return (
    typeof value === 'object' &&
    value !== null &&
    typeof (value as { line?: unknown }).line === 'number' &&
    typeof (value as { character?: unknown }).character === 'number'
  );
}

export function createEditingHandlers(): Record<string, CommandHandler> {
  return {
    'state.get': () => getStateSnapshot(),

    'doc.get': async (params) => {
      if (params.path === undefined) {
        const editor = vscode.window.activeTextEditor;
        if (!editor) {
          throw protocolError('no_active_editor', 'No active text editor.');
        }
        const state = buildEditorState(editor.document, editor.selections);
        if (!state) {
          throw protocolError('outside_workspace', 'Active editor is outside the workspace.');
        }
        return state;
      }

      const relPath = requireValidatedPath(params.path);
      const root = getWorkspaceRoot();
      if (!root) {
        throw protocolError('outside_workspace', 'No workspace folder is open.');
      }
      const uri = vscode.Uri.joinPath(root, relPath);
      let doc: vscode.TextDocument;
      try {
        doc = await vscode.workspace.openTextDocument(uri);
      } catch {
        throw protocolError('not_found', `File not found: ${relPath}`);
      }
      const visible = vscode.window.visibleTextEditors.find(
        (ed) => ed.document.uri.toString() === doc.uri.toString(),
      );
      const state = buildEditorState(doc, visible ? visible.selections : []);
      if (!state) {
        throw protocolError('outside_workspace', 'File is outside the workspace.');
      }
      return state;
    },

    'edit.insert': async (params) => {
      if (typeof params.text !== 'string') {
        throw protocolError('bad_request', '"text" must be a string.');
      }
      const { editor } = requireActiveEditorForPath(params, true);
      const doc = editor.document;
      const selection = editor.selection;
      const startOffset = doc.offsetAt(selection.start);
      const eolString = doc.eol === vscode.EndOfLine.CRLF ? '\r\n' : '\n';
      const normalized = params.text.replace(/\r\n|\n/g, eolString);

      const applied = await editor.edit((eb) => eb.replace(selection, params.text as string));
      if (!applied) {
        throw protocolError('internal', 'Failed to apply edit.');
      }

      const end = editor.document.positionAt(startOffset + normalized.length);
      editor.selection = new vscode.Selection(end, end);
      editor.revealRange(new vscode.Range(end, end), vscode.TextEditorRevealType.Default);

      return { version: editor.document.version, cursor: toPos(end) };
    },

    'edit.backspace': async (params) => {
      if (typeof params.count !== 'number' || !Number.isInteger(params.count) || params.count < 0) {
        throw protocolError('bad_request', '"count" must be a non-negative integer.');
      }
      const { editor } = requireActiveEditorForPath(params, true);
      const doc = editor.document;
      const selection = editor.selection;

      let targetPos: vscode.Position;
      if (!selection.isEmpty) {
        targetPos = selection.start;
        const applied = await editor.edit((eb) => eb.delete(selection));
        if (!applied) {
          throw protocolError('internal', 'Failed to apply backspace.');
        }
      } else if (params.count === 0) {
        targetPos = selection.active;
      } else {
        const textBefore = doc.getText(new vscode.Range(new vscode.Position(0, 0), selection.active));
        let pos = textBefore.length;
        let remaining = params.count;
        while (remaining > 0 && pos > 0) {
          if (pos >= 2 && textBefore[pos - 2] === '\r' && textBefore[pos - 1] === '\n') {
            pos -= 2;
          } else {
            pos -= 1;
          }
          remaining -= 1;
        }
        targetPos = doc.positionAt(pos);
        const delRange = new vscode.Range(targetPos, selection.active);
        const applied = await editor.edit((eb) => eb.delete(delRange));
        if (!applied) {
          throw protocolError('internal', 'Failed to apply backspace.');
        }
      }

      editor.selection = new vscode.Selection(targetPos, targetPos);
      editor.revealRange(new vscode.Range(targetPos, targetPos), vscode.TextEditorRevealType.Default);

      return { version: editor.document.version, cursor: toPos(targetPos) };
    },

    'cursor.set': (params) => {
      if (typeof params.line !== 'number' || typeof params.character !== 'number') {
        throw protocolError('bad_request', '"line" and "character" must be numbers.');
      }
      const { editor } = requireActiveEditorForPath(params, false);
      const doc = editor.document;
      const active = doc.validatePosition(new vscode.Position(params.line, params.character));
      const anchor = isPosObject(params.anchor)
        ? doc.validatePosition(new vscode.Position(params.anchor.line, params.anchor.character))
        : active;

      editor.selection = new vscode.Selection(anchor, active);
      editor.revealRange(new vscode.Range(active, active), vscode.TextEditorRevealType.Default);

      return { cursor: toPos(active) };
    },

    'file.save': async (params) => {
      const relPath = requireValidatedPath(params.path);
      const doc = vscode.workspace.textDocuments.find((d) => docToRelativePath(d) === relPath);
      if (!doc) {
        throw protocolError('not_found', `Document is not open: ${relPath}`);
      }
      await doc.save();
      return { version: doc.version };
    },
  };
}

