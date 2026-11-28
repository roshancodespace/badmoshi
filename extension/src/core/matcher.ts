import type { Resolution } from './protocol.js';

export function splitFilePath(filePath: string): { dir: string; name: string } {
  const idx = filePath.lastIndexOf('/');
  if (idx === -1) {
    return { dir: '', name: filePath };
  }
  return { dir: filePath.slice(0, idx), name: filePath.slice(idx + 1) };
}

// tokens[0..n-2] are folder fragments, tokens[n-1] is the basename.
export function exact(files: string[], tokens: string[]): string[] {
  if (tokens.length === 0) {
    return [];
  }
  const nameLower = tokens[tokens.length - 1].toLowerCase();
  const folderFrags = tokens.slice(0, -1).map((t) => t.toLowerCase());

  return files.filter((f) => {
    const { dir, name } = splitFilePath(f);
    if (name.toLowerCase() !== nameLower) {
      return false;
    }
    if (folderFrags.length === 0) {
      return true;
    }
    const dirLower = dir.toLowerCase();
    return folderFrags.every((frag) => dirLower.includes(frag));
  });
}

// fuzzy: same folder filter, basename starts-with then contains. Excludes exact hits.
export function fuzzy(files: string[], tokens: string[], cap = 20): string[] {
  if (tokens.length === 0) {
    return [];
  }
  const nameLower = tokens[tokens.length - 1].toLowerCase();
  const folderFrags = tokens.slice(0, -1).map((t) => t.toLowerCase());

  const starts: string[] = [];
  const contains: string[] = [];

  for (const f of files) {
    const { dir, name } = splitFilePath(f);
    const fNameLower = name.toLowerCase();
    if (fNameLower === nameLower) {
      continue; // exact hit; handled separately
    }
    if (folderFrags.length > 0) {
      const dirLower = dir.toLowerCase();
      if (!folderFrags.every((frag) => dirLower.includes(frag))) {
        continue;
      }
    }
    if (fNameLower.startsWith(nameLower)) {
      starts.push(f);
    } else if (fNameLower.includes(nameLower)) {
      contains.push(f);
    }
  }

  return [...starts, ...contains].slice(0, cap);
}

// Resolve a name-mode query (no `/`) against the file index.
export function resolveNameMode(
  files: string[],
  query: string,
): { resolution: Resolution; alternatives: string[] } {
  const tokens = query.trim().split(/\s+/).filter(Boolean);
  if (tokens.length === 0) {
    return { resolution: { status: 'none' }, alternatives: [] };
  }

  const exactMatches = exact(files, tokens);
  const fuzzyMatches = fuzzy(files, tokens);

  if (tokens.length === 1) {
    if (exactMatches.length === 1) {
      return { resolution: { status: 'open', path: exactMatches[0] }, alternatives: fuzzyMatches };
    }
    if (exactMatches.length > 1) {
      return {
        resolution: { status: 'ambiguous', candidates: exactMatches },
        alternatives: fuzzyMatches,
      };
    }
    // No exact match → create at root
    const name = tokens[0];
    return {
      resolution: { status: 'create', path: name, kind: 'file' },
      alternatives: fuzzyMatches,
    };
  }

  // Multi-token: never creates
  if (exactMatches.length === 1) {
    return { resolution: { status: 'open', path: exactMatches[0] }, alternatives: fuzzyMatches };
  }
  if (exactMatches.length > 1) {
    return {
      resolution: { status: 'ambiguous', candidates: exactMatches },
      alternatives: fuzzyMatches,
    };
  }
  return { resolution: { status: 'none' }, alternatives: fuzzyMatches };
}

