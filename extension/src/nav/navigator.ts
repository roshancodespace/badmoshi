import * as vscode from 'vscode';
import { resolveNameMode } from '../core/matcher.js';
import { validatePath } from '../core/pathing.js';
import { protocolError } from '../core/protocol.js';
import type { NavState, Resolution } from '../core/protocol.js';
import { shortestQuery } from '../core/shortestQuery.js';
import { openFile, resolveAndActPathMode } from '../editor/fileOps.js';

interface PickerItem extends vscode.QuickPickItem {
  _resolution: Resolution;
}

interface ActiveSession {
  picker: vscode.QuickPick<PickerItem>;
  currentResolution: Resolution;
  currentAlternatives: string[];
}

type NavStateListener = (state: NavState) => void;

let session: ActiveSession | null = null;
let stateListener: NavStateListener | null = null;

export function setNavStateListener(listener: NavStateListener | null): void {
  stateListener = listener;
}

function emitNavState(state: NavState): void {
  stateListener?.(state);
}

function isPathMode(normalized: string): boolean {
  return normalized.includes('/');
}

function buildNameModeItems(
  files: string[],
  query: string,
): { items: PickerItem[]; resolution: Resolution; alternatives: string[] } {
  const { resolution, alternatives } = resolveNameMode(files, query);
  const tokens = query.trim().split(/\s+/).filter(Boolean);
  const exactMatches =
    resolution.status === 'open'
      ? [resolution.path]
      : resolution.status === 'ambiguous'
        ? resolution.candidates
        : [];

  const items: PickerItem[] = [];

  for (const p of exactMatches) {
    items.push({
      label: `$(file) ${p}`,
      alwaysShow: true,
      _resolution: { status: 'open', path: p },
    });
  }

  if (resolution.status === 'create') {
    items.push({
      label: `$(new-file) Create "${resolution.path}"`,
      alwaysShow: true,
      _resolution: resolution,
    });
  }

  for (const p of alternatives) {
    if (!exactMatches.includes(p)) {
      items.push({
        label: `$(file) ${p}`,
        description: 'fuzzy',
        alwaysShow: true,
        _resolution: { status: 'open', path: p },
      });
    }
  }

  if (items.length === 0 && tokens.length > 0) {
    items.push({
      label: '$(warning) No match',
      alwaysShow: true,
      _resolution: { status: 'none' },
    });
  }

  return { items, resolution, alternatives };
}

function buildPathModeItems(query: string): { items: PickerItem[]; resolution: Resolution } {
  const validated = validatePath(query, { allowLeadingSlash: true, allowTrailingSlash: true });
  if (!validated.ok) {
    const res: Resolution = { status: 'invalid', code: validated.code, message: validated.message };
    return {
      items: [{ label: `$(error) Invalid: ${validated.message}`, alwaysShow: true, _resolution: res }],
      resolution: res,
    };
  }
  const { path: cleanedPath, isFolder } = validated;
  const res: Resolution = { status: 'create', path: cleanedPath, kind: isFolder ? 'folder' : 'file' };
  return {
    items: [
      {
        label: `$(folder-opened) ${cleanedPath}`,
        description: isFolder ? 'create folder' : 'open or create',
        alwaysShow: true,
        _resolution: res,
      },
    ],
    resolution: res,
  };
}

function refreshPicker(files: string[], value: string): void {
  if (!session) {
    return;
  }
  const normalized = value.trim().replace(/\\/g, '/');

  if (normalized.length === 0) {
    session.currentResolution = { status: 'none' };
    session.currentAlternatives = [];
    session.picker.items = [];
    emitNavState({ open: true, value, resolution: session.currentResolution });
    return;
  }

  if (isPathMode(normalized)) {
    const { items, resolution } = buildPathModeItems(normalized);
    session.currentResolution = resolution;
    session.currentAlternatives = [];
    session.picker.items = items;
  } else {
    const { items, resolution, alternatives } = buildNameModeItems(files, normalized);
    session.currentResolution = resolution;
    session.currentAlternatives = alternatives;
    session.picker.items = items;
  }
  emitNavState({ open: true, value, resolution: session.currentResolution });
}

async function executeResolution(
  resolution: Resolution,
  rawQuery: string,
): Promise<{ done: true; action: string; path: string } | null> {
  if (resolution.status === 'open') {
    await openFile(resolution.path);
    return { done: true, action: 'opened', path: resolution.path };
  }

  if (resolution.status === 'create') {
    if (resolution.kind === 'folder') {
      const result = await resolveAndActPathMode(`${rawQuery}/`);
      return { done: true, action: 'created_folder', path: result.path };
    }
    const result = await resolveAndActPathMode(rawQuery);
    return { done: true, action: 'created_file', path: result.path };
  }

  return null;
}

function closeActiveSession(emitClosed: boolean): void {
  if (!session) {
    return;
  }
  const old = session;
  // Clear session before dispose so onDidHide does not emit a duplicate closed event.
  session = null;
  old.picker.dispose();
  if (emitClosed) {
    emitNavState({ open: false, value: '', resolution: null });
  }
}

function startPickerSession(getFiles: () => string[], initialValue?: string): void {
  closeActiveSession(false);

  const picker = vscode.window.createQuickPick<PickerItem>();
  picker.ignoreFocusOut = true;
  picker.placeholder = 'file.txt · folder/file.txt · frag name.ext · folder/';

  session = { picker, currentResolution: { status: 'none' }, currentAlternatives: [] };

  picker.onDidChangeValue((value) => {
    refreshPicker(getFiles(), value);
  });

  picker.onDidAccept(async () => {
    if (!session) {
      return;
    }
    const highlighted = picker.activeItems[0];
    if (!highlighted) {
      return;
    }
    const result = await executeResolution(
      highlighted._resolution,
      picker.value.trim().replace(/\\/g, '/'),
    );
    if (result) {
      closeActiveSession(true);
    }
  });

  picker.onDidHide(() => {
    if (session?.picker === picker) {
      session = null;
      emitNavState({ open: false, value: '', resolution: null });
    }
  });

  if (initialValue !== undefined) {
    picker.value = initialValue;
    refreshPicker(getFiles(), initialValue);
  } else {
    emitNavState({ open: true, value: '', resolution: session.currentResolution });
  }

  picker.show();
}

export function openNavigatorForHuman(getFiles: () => string[]): void {
  startPickerSession(getFiles);
}

export function navOpen(getFiles: () => string[], value?: string): { open: true } {
  startPickerSession(getFiles, value);
  return { open: true };
}

export function navSetValue(
  getFiles: () => string[],
  value: string,
): { resolution: Resolution; alternatives: string[] } {
  if (!session) {
    throw protocolError('no_picker', 'No picker is open.');
  }
  session.picker.value = value;
  refreshPicker(getFiles(), value);
  return {
    resolution: session.currentResolution,
    alternatives: session.currentAlternatives,
  };
}

export async function navAccept(): Promise<
  { done: true; action: string; path: string } | { done: false; resolution: Resolution }
> {
  if (!session) {
    throw protocolError('no_picker', 'No picker is open.');
  }

  const { currentResolution } = session;
  const rawQuery = session.picker.value.trim().replace(/\\/g, '/');

  if (
    currentResolution.status !== 'open' &&
    currentResolution.status !== 'create'
  ) {
    return { done: false, resolution: currentResolution };
  }

  const result = await executeResolution(currentResolution, rawQuery);
  if (!result) {
    return { done: false, resolution: currentResolution };
  }

  closeActiveSession(true);
  return result;
}

export function navCancel(): Record<string, never> {
  if (!session) {
    throw protocolError('no_picker', 'No picker is open.');
  }
  closeActiveSession(true);
  return {};
}

export function navResolve(
  getFiles: () => string[],
  query: string,
): { resolution: Resolution; alternatives: string[] } {
  const normalized = query.trim().replace(/\\/g, '/');
  if (normalized.length === 0) {
    return { resolution: { status: 'none' }, alternatives: [] };
  }
  if (isPathMode(normalized)) {
    const { resolution } = buildPathModeItems(normalized);
    return { resolution, alternatives: [] };
  }
  return resolveNameMode(getFiles(), normalized);
}

export function navShortestQuery(
  getFiles: () => string[],
  targetPath: string,
  minFragmentLength?: number,
): { query: string } {
  const files = getFiles();
  const query = shortestQuery(
    files,
    targetPath,
    minFragmentLength !== undefined ? minFragmentLength : 3,
  );
  return { query };
}
