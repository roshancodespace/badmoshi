import * as path from 'node:path';
import type { ErrorCode } from './protocol.js';

const FORBIDDEN_CHARS_RE = /[<>:"|?*\0]/;
const WINDOWS_DRIVE_RE = /^[a-zA-Z]:(?:\/|$)/;

export type PathValidationResult =
  | { ok: true; path: string; isFolder: boolean }
  | { ok: false; code: ErrorCode; message: string };

export function normalizeSlashes(raw: string): string {
  return raw.trim().replace(/\\/g, '/');
}

export function validatePath(
  raw: string,
  options: { allowLeadingSlash?: boolean; allowTrailingSlash?: boolean } = {},
): PathValidationResult {
  const { allowLeadingSlash = false, allowTrailingSlash = false } = options;
  let cleaned = normalizeSlashes(raw);

  if (WINDOWS_DRIVE_RE.test(cleaned)) {
    return { ok: false, code: 'outside_workspace', message: 'Absolute paths are not allowed.' };
  }

  if (allowLeadingSlash) {
    if (cleaned.startsWith('./')) {
      cleaned = cleaned.slice(2);
    } else if (cleaned.startsWith('/')) {
      cleaned = cleaned.slice(1);
    }
  } else if (cleaned.startsWith('/')) {
    return { ok: false, code: 'outside_workspace', message: 'Absolute paths are not allowed.' };
  }

  const isFolder = cleaned.endsWith('/');
  if (isFolder) {
    if (!allowTrailingSlash) {
      return { ok: false, code: 'bad_request', message: 'Trailing slash is not allowed here.' };
    }
    cleaned = cleaned.slice(0, -1);
  }

  if (cleaned.length === 0) {
    return { ok: false, code: 'bad_request', message: 'Path cannot be empty.' };
  }

  if (FORBIDDEN_CHARS_RE.test(cleaned)) {
    return { ok: false, code: 'forbidden', message: 'Path contains forbidden characters.' };
  }

  const segments = cleaned.split('/');
  for (const seg of segments) {
    if (seg.length === 0 || seg === '.') {
      return { ok: false, code: 'bad_request', message: 'Path contains empty or "." segments.' };
    }
    if (seg === '..') {
      return { ok: false, code: 'outside_workspace', message: 'Path traversal ("..") is not allowed.' };
    }
  }

  if (segments[0] === '.git') {
    return { ok: false, code: 'forbidden', message: 'Access to .git is forbidden.' };
  }

  return { ok: true, path: cleaned, isFolder };
}

export function splitDirName(posixPath: string): { dir: string; name: string } {
  const idx = posixPath.lastIndexOf('/');
  if (idx === -1) {
    return { dir: '', name: posixPath };
  }
  return {
    dir: posixPath.slice(0, idx),
    name: posixPath.slice(idx + 1),
  };
}

export function toWorkspaceRelative(fsPath: string, rootPath: string): string | null {
  const rel = path.relative(rootPath, fsPath);
  if (!rel || rel === '.' || rel.startsWith('..') || path.isAbsolute(rel)) {
    return null;
  }
  return rel.replace(/\\/g, '/');
}
