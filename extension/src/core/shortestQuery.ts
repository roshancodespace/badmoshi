import { exact, splitFilePath } from './matcher.js';

// 4-step ladder to find the shortest query that uniquely resolves to `target`.
// Verification uses exact() so the query must work with the real matcher.
export function shortestQuery(
  files: string[],
  target: string,
  minFragmentLength = 3,
): string {
  const { dir, name: basename } = splitFilePath(target);

  // Step 1: basename alone, if it has no whitespace
  if (!basename.includes(' ')) {
    if (exact(files, [basename]).length === 1) {
      return basename;
    }
  }

  // Step 2: <suffix-of-parent-folder> <basename>
  if (!basename.includes(' ') && dir.length > 0) {
    const folders = dir.split('/').filter(Boolean).reverse(); // nearest first
    for (const folder of folders) {
      if (folder.includes(' ')) {
        continue; // skip folder names with whitespace
      }
      const minLen = Math.min(minFragmentLength, folder.length);
      for (let len = minLen; len <= folder.length; len++) {
        const fragment = folder.slice(folder.length - len);
        const tokens = [fragment, basename];
        const matches = exact(files, tokens);
        if (matches.length === 1 && matches[0] === target) {
          return `${fragment} ${basename}`;
        }
      }
    }
  }

  // Step 3: whole folder names, nearest first, adding one more each attempt
  if (!basename.includes(' ') && dir.length > 0) {
    const folders = dir.split('/').filter(Boolean).reverse();
    const validFolders = folders.filter((f) => !f.includes(' '));
    for (let count = 1; count <= validFolders.length; count++) {
      const folderFrags = validFolders.slice(0, count);
      const tokens = [...folderFrags, basename];
      const matches = exact(files, tokens);
      if (matches.length === 1 && matches[0] === target) {
        return tokens.join(' ');
      }
    }
  }

  // Step 4: root-relative path (always unique because path mode is exact)
  if (dir === '') {
    return `./${target}`;
  }
  return target; // e.g. "my docs/my file.txt" – the slash makes it path mode
}

