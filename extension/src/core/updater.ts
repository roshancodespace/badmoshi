export const GITHUB_LATEST_RELEASE_URL =
  'https://api.github.com/repos/roshancodespace/badmoshi/releases/latest';

export interface VsCodeReleaseInfo {
  version: string;
  tagName: string;
  vsixUrl: string | null;
  htmlUrl: string;
}

export function compareSemver(a: string, b: string): number {
  const parse = (v: string): [number, number, number] => {
    const clean = v.trim().replace(/^v/, '').split('+')[0].split('-')[0];
    const parts = clean.split('.').map((n) => Number.parseInt(n, 10) || 0);
    return [parts[0] ?? 0, parts[1] ?? 0, parts[2] ?? 0];
  };
  const pa = parse(a);
  const pb = parse(b);
  for (let i = 0; i < 3; i++) {
    if (pa[i] !== pb[i]) return pa[i] < pb[i] ? -1 : 1;
  }
  return 0;
}

export function parseLatestVsixRelease(jsonBody: string): VsCodeReleaseInfo | null {
  let decoded: unknown;
  try {
    decoded = JSON.parse(jsonBody);
  } catch {
    return null;
  }
  if (!decoded || typeof decoded !== 'object') return null;
  const obj = decoded as Record<string, unknown>;
  const tagName = typeof obj.tag_name === 'string' ? obj.tag_name.trim() : '';
  if (!tagName) return null;

  const version = tagName.replace(/^v/, '');
  const htmlUrl = typeof obj.html_url === 'string' ? obj.html_url : '';

  let vsixUrl: string | null = null;
  if (Array.isArray(obj.assets)) {
    for (const asset of obj.assets) {
      if (asset && typeof asset === 'object') {
        const a = asset as Record<string, unknown>;
        const name = typeof a.name === 'string' ? a.name : '';
        if (name.toLowerCase().endsWith('.vsix') && typeof a.browser_download_url === 'string') {
          vsixUrl = a.browser_download_url;
          break;
        }
      }
    }
  }

  return { version, tagName, vsixUrl, htmlUrl };
}
