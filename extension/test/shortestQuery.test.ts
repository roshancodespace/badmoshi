import { describe, expect, it } from 'vitest';
import { shortestQuery } from '../src/core/shortestQuery.js';

// Section 6.5 test index
const FILES = [
  'a.txt',
  'fake_folder/a.txt',
  'nested_1/file.txt',
  'src/lib/util.ts',
  'src/app/util.ts',
  'my docs/my file.txt',
];

describe('shortestQuery – truth table', () => {
  it('nested_1/file.txt → "file.txt" (unique basename)', () => {
    expect(shortestQuery(FILES, 'nested_1/file.txt')).toBe('file.txt');
  });

  it('fake_folder/a.txt → "der a.txt" (3-char suffix of fake_folder)', () => {
    expect(shortestQuery(FILES, 'fake_folder/a.txt')).toBe('der a.txt');
  });

  it('a.txt (root) → "./a.txt" (step 4: root-relative)', () => {
    expect(shortestQuery(FILES, 'a.txt')).toBe('./a.txt');
  });

  it('src/lib/util.ts → "lib util.ts"', () => {
    expect(shortestQuery(FILES, 'src/lib/util.ts')).toBe('lib util.ts');
  });

  it('src/app/util.ts → "app util.ts"', () => {
    expect(shortestQuery(FILES, 'src/app/util.ts')).toBe('app util.ts');
  });

  it('my docs/my file.txt → "my docs/my file.txt" (step 4: path with whitespace folder)', () => {
    expect(shortestQuery(FILES, 'my docs/my file.txt')).toBe('my docs/my file.txt');
  });
});

describe('shortestQuery – edge cases', () => {
  it('folder shorter than minFragmentLength is used whole', () => {
    // "li" is shorter than 3, so it should be used whole (len 2)
    const files = ['li/util.ts', 'src/app/util.ts'];
    // basename "util.ts" is ambiguous, step 2: folder "li" (len 2 < 3), use whole → "li util.ts"
    expect(shortestQuery(files, 'li/util.ts', 3)).toBe('li util.ts');
  });

  it('folder name containing a space is skipped in steps 2 and 3', () => {
    // "my docs" has a space, so steps 2 and 3 skip it → step 4
    const files = ['my docs/readme.txt', 'other/readme.txt'];
    // basename "readme.txt" is ambiguous.
    // step 2: "my docs" has space → skip
    // step 3: "my docs" has space → skip
    // step 4: "my docs/readme.txt" (path form)
    expect(shortestQuery(files, 'my docs/readme.txt', 3)).toBe('my docs/readme.txt');
  });

  it('unique basename → returned directly in step 1', () => {
    const files = ['src/main.ts', 'lib/util.ts'];
    expect(shortestQuery(files, 'src/main.ts')).toBe('main.ts');
  });

  it('minFragmentLength=1 produces minimal suffix', () => {
    // With minFragmentLength=1, "r" is the 1-char suffix of "fake_folder"
    // Need to check if "r a.txt" resolves uniquely
    const result = shortestQuery(FILES, 'fake_folder/a.txt', 1);
    // "r a.txt": dir of a.txt='' (no 'r'), dir of fake_folder/a.txt=fake_folder (has 'r'). Unique.
    expect(result).toBe('r a.txt');
  });
});

