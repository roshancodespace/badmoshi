import * as vscode from 'vscode';
import { validatePath } from '../core/pathing.js';
import { protocolError } from '../core/protocol.js';

function getRoot(): vscode.Uri {
  const root = vscode.workspace.workspaceFolders?.[0]?.uri;
  if (!root) {
    throw protocolError('outside_workspace', 'No workspace folder is open.');
  }
  return root;
}

// Open an existing file and show it. Returns the doc path and version.
export async function openFile(relPath: string): Promise<{ path: string; version: number }> {
  const root = getRoot();
  const uri = vscode.Uri.joinPath(root, relPath);

  let stat: vscode.FileStat;
  try {
    stat = await vscode.workspace.fs.stat(uri);
  } catch {
    throw protocolError('not_found', `File not found: ${relPath}`);
  }

  if (stat.type === vscode.FileType.Directory) {
    throw protocolError('is_directory', `Path is a directory: ${relPath}`);
  }

  const doc = await vscode.workspace.openTextDocument(uri);
  await vscode.window.showTextDocument(doc, { preview: false });
  return { path: relPath, version: doc.version };
}

// Resolve a path-mode query string to an action, then execute it.
export async function resolveAndActPathMode(
  rawQuery: string,
): Promise<{
  path: string;
  kind: 'file' | 'folder';
  created: boolean;
  opened: boolean;
}> {
  const validated = validatePath(rawQuery, { allowLeadingSlash: true, allowTrailingSlash: true });
  if (!validated.ok) {
    throw protocolError(validated.code, validated.message);
  }

  const root = getRoot();
  const { path: cleanedPath, isFolder } = validated;
  const uri = vscode.Uri.joinPath(root, cleanedPath);

  let statResult: vscode.FileStat | null = null;
  try {
    statResult = await vscode.workspace.fs.stat(uri);
  } catch {
    // doesn't exist yet
  }

  if (isFolder) {
    if (!statResult) {
      await vscode.workspace.fs.createDirectory(uri);
    }
    return { path: cleanedPath, kind: 'folder', created: !statResult, opened: false };
  }

  if (statResult?.type === vscode.FileType.Directory) {
    throw protocolError('is_directory', `Path is a directory: ${cleanedPath}`);
  }

  let created = false;
  if (!statResult) {
    // Create parent dirs, then write empty file if still missing
    const parentUri = vscode.Uri.joinPath(root, cleanedPath, '..');
    await vscode.workspace.fs.createDirectory(parentUri);
    // Double-check it still doesn't exist before writing
    let stillMissing = false;
    try {
      await vscode.workspace.fs.stat(uri);
    } catch {
      stillMissing = true;
    }
    if (stillMissing) {
      await vscode.workspace.fs.writeFile(uri, new Uint8Array());
      created = true;
    }
  }

  const doc = await vscode.workspace.openTextDocument(uri);
  await vscode.window.showTextDocument(doc, { preview: false });

  return { path: cleanedPath, kind: 'file', created, opened: true };
}

