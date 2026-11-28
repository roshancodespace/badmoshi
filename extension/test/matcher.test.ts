import { describe, expect, it } from 'vitest';
import { exact, fuzzy, resolveNameMode } from '../src/core/matcher.js';

// Section 6.5 test index
const FILES = [
  'a.txt',
  'fake_folder/a.txt',
  'nested_1/file.txt',
  'src/lib/util.ts',
  'src/app/util.ts',
  'my docs/my file.txt',
];

describe('exact', () => {
  it('single token: matches by basename only', () => {
    expect(exact(FILES, ['file.txt'])).toEqual(['nested_1/file.txt']);
  });

  it('single token: returns multiple when basename is shared', () => {
    expect(exact(FILES, ['a.txt'])).toEqual(['a.txt', 'fake_folder/a.txt']);
  });

  it('two tokens: folder fragment filters by dir substring', () => {
    expect(exact(FILES, ['der', 'a.txt'])).toEqual(['fake_folder/a.txt']);
  });

  it('two tokens: "lib util.ts" matches only src/lib', () => {
    expect(exact(FILES, ['lib', 'util.ts'])).toEqual(['src/lib/util.ts']);
  });

  it('two tokens: "app util.ts" matches only src/app', () => {
    expect(exact(FILES, ['app', 'util.ts'])).toEqual(['src/app/util.ts']);
  });

  it('two tokens: unmatched folder fragment returns empty', () => {
    expect(exact(FILES, ['zzz', 'util.ts'])).toEqual([]);
  });

  it('case-insensitive on both name and folder', () => {
    expect(exact(FILES, ['FILE.TXT'])).toEqual(['nested_1/file.txt']);
    expect(exact(FILES, ['LIB', 'UTIL.TS'])).toEqual(['src/lib/util.ts']);
  });

  it('root files have empty dir, so a folder fragment never matches them', () => {
    expect(exact(FILES, ['lib', 'a.txt'])).toEqual([]);
  });
});

describe('fuzzy', () => {
  it('basename starts-with before contains', () => {
    // fuzzy skips exact-basename hits; query "uti" is a prefix of "util.ts"
    const result = fuzzy(FILES, ['uti']);
    expect(result).toContain('src/lib/util.ts');
    expect(result).toContain('src/app/util.ts');
    // starts-with entries come before contains entries
    const idxStart = result.findIndex((f) => f === 'src/lib/util.ts');
    const idxCont = result.findIndex((f) => f === 'my docs/my file.txt');
    if (idxCont !== -1) {
      expect(idxStart).toBeLessThan(idxCont);
    }
  });

  it('respects folder fragment filter', () => {
    const result = fuzzy(FILES, ['lib', 'uti']);
    expect(result).toContain('src/lib/util.ts');
    expect(result).not.toContain('src/app/util.ts');
  });

  it('caps at 20 by default', () => {
    const big = Array.from({ length: 50 }, (_, i) => `dir${i}/file.ts`);
    expect(fuzzy(big, ['file']).length).toBeLessThanOrEqual(20);
  });
});

describe('resolveNameMode – truth table rows', () => {
  it('test.txt → create at root (no exact match, single token)', () => {
    const { resolution } = resolveNameMode(FILES, 'test.txt');
    expect(resolution).toEqual({ status: 'create', path: 'test.txt', kind: 'file' });
  });

  it('file.txt → open nested_1/file.txt (unique exact match)', () => {
    const { resolution } = resolveNameMode(FILES, 'file.txt');
    expect(resolution).toEqual({ status: 'open', path: 'nested_1/file.txt' });
  });

  it('a.txt → ambiguous (two exact matches)', () => {
    const { resolution } = resolveNameMode(FILES, 'a.txt');
    expect(resolution).toMatchObject({ status: 'ambiguous', candidates: expect.arrayContaining(['a.txt', 'fake_folder/a.txt']) });
  });

  it('der a.txt → open fake_folder/a.txt', () => {
    const { resolution } = resolveNameMode(FILES, 'der a.txt');
    expect(resolution).toEqual({ status: 'open', path: 'fake_folder/a.txt' });
  });

  it('util.ts → ambiguous', () => {
    const { resolution } = resolveNameMode(FILES, 'util.ts');
    expect(resolution).toMatchObject({
      status: 'ambiguous',
      candidates: expect.arrayContaining(['src/lib/util.ts', 'src/app/util.ts']),
    });
  });

  it('lib util.ts → open src/lib/util.ts', () => {
    const { resolution } = resolveNameMode(FILES, 'lib util.ts');
    expect(resolution).toEqual({ status: 'open', path: 'src/lib/util.ts' });
  });

  it('zzz util.ts → none (multi-token, no match, never creates)', () => {
    const { resolution } = resolveNameMode(FILES, 'zzz util.ts');
    expect(resolution).toEqual({ status: 'none' });
  });
});
