import { describe, expect, it } from 'vitest';
import { splitDirName, toWorkspaceRelative, validatePath } from '../src/core/pathing.js';

describe('validatePath', () => {
  it('accepts normal relative POSIX paths', () => {
    expect(validatePath('src/a.ts')).toEqual({
      ok: true,
      path: 'src/a.ts',
      isFolder: false,
    });
  });

  it('normalizes backslashes and whitespace', () => {
    expect(validatePath('  src\\lib\\util.ts  ')).toEqual({
      ok: true,
      path: 'src/lib/util.ts',
      isFolder: false,
    });
  });

  it('rejects traversal segments', () => {
    const res = validatePath('../x');
    expect(res.ok).toBe(false);
    if (!res.ok) {
      expect(res.code).toBe('outside_workspace');
    }

    const nested = validatePath('src/../../x');
    expect(nested.ok).toBe(false);
    if (!nested.ok) {
      expect(nested.code).toBe('outside_workspace');
    }
  });

  it('rejects .git as first segment', () => {
    const res = validatePath('.git/config');
    expect(res.ok).toBe(false);
    if (!res.ok) {
      expect(res.code).toBe('forbidden');
    }
  });

  it('rejects forbidden characters', () => {
    for (const bad of ['a<b', 'a>b', 'a:b', 'a"b', 'a|b', 'a?b', 'a*b', 'a\0b']) {
      const res = validatePath(bad);
      expect(res.ok).toBe(false);
      if (!res.ok) {
        expect(res.code).toBe('forbidden');
      }
    }
  });

  it('handles leading and trailing slashes based on options', () => {
    expect(validatePath('/a.txt').ok).toBe(false);
    expect(validatePath('./a.txt', { allowLeadingSlash: true })).toEqual({
      ok: true,
      path: 'a.txt',
      isFolder: false,
    });
    expect(validatePath('/a.txt', { allowLeadingSlash: true })).toEqual({
      ok: true,
      path: 'a.txt',
      isFolder: false,
    });
    expect(validatePath('utils/').ok).toBe(false);
    expect(validatePath('utils/', { allowTrailingSlash: true })).toEqual({
      ok: true,
      path: 'utils',
      isFolder: true,
    });
  });

  it('rejects empty segments', () => {
    expect(validatePath('a//b.txt').ok).toBe(false);
    expect(validatePath('').ok).toBe(false);
  });
});

describe('splitDirName', () => {
  it('splits directory and basename', () => {
    expect(splitDirName('a.txt')).toEqual({ dir: '', name: 'a.txt' });
    expect(splitDirName('src/lib/util.ts')).toEqual({ dir: 'src/lib', name: 'util.ts' });
  });
});

describe('toWorkspaceRelative', () => {
  it('returns relative POSIX path for files inside root', () => {
    expect(toWorkspaceRelative('/repo/src/a.ts', '/repo')).toBe('src/a.ts');
  });

  it('returns null for files outside root or equal to root', () => {
    expect(toWorkspaceRelative('/other/a.ts', '/repo')).toBeNull();
    expect(toWorkspaceRelative('/repo', '/repo')).toBeNull();
  });
});

