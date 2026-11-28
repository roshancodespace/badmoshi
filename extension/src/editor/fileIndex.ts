import * as vscode from 'vscode';
import { toWorkspaceRelative } from '../core/pathing.js';

const MAX_FILES = 50_000;

export interface FileIndex {
  getFiles(): string[];
  isTruncated(): boolean;
  dispose(): void;
}

export function createFileIndex(
  excludeGlob: string,
  onFilesChanged: (added: string[], removed: string[]) => void,
): FileIndex {
  let files: Set<string> = new Set();
  let truncated = false;

  function getRoot(): vscode.Uri | null {
    return vscode.workspace.workspaceFolders?.[0]?.uri ?? null;
  }

  function toRelPath(uri: vscode.Uri): string | null {
    const root = getRoot();
    if (!root) {
      return null;
    }
    return toWorkspaceRelative(uri.fsPath, root.fsPath);
  }

  async function refresh(): Promise<void> {
    const root = getRoot();
    if (!root) {
      return;
    }
    const uris = await vscode.workspace.findFiles('**/*', excludeGlob);
    const next = new Set<string>();
    truncated = uris.length > MAX_FILES;
    const slice = truncated ? uris.slice(0, MAX_FILES) : uris;
    for (const uri of slice) {
      const rel = toWorkspaceRelative(uri.fsPath, root.fsPath);
      if (rel) {
        next.add(rel);
      }
    }

    const added = [...next].filter((f) => !files.has(f));
    const removed = [...files].filter((f) => !next.has(f));
    files = next;

    if (added.length > 0 || removed.length > 0) {
      onFilesChanged(added, removed);
    }
  }

  // Fire initial refresh without blocking
  void refresh();

  // Watch for filesystem changes
  const watcher = vscode.workspace.createFileSystemWatcher('**/*', false, true, false);

  watcher.onDidCreate((uri) => {
    const rel = toRelPath(uri);
    if (rel && !files.has(rel)) {
      if (files.size < MAX_FILES) {
        files.add(rel);
        onFilesChanged([rel], []);
      } else {
        truncated = true;
      }
    }
  });

  watcher.onDidDelete((uri) => {
    const rel = toRelPath(uri);
    if (rel && files.has(rel)) {
      files.delete(rel);
      onFilesChanged([], [rel]);
    }
  });

  return {
    getFiles: () => [...files],
    isTruncated: () => truncated,
    dispose: () => watcher.dispose(),
  };
}

