import * as crypto from 'node:crypto';
import * as vscode from 'vscode';

const TOKEN_KEY = 'remoteCoder.authToken';

export interface ExtensionConfig {
  port: number;
  host: string;
  autoStart: boolean;
  excludeGlobs: string[];
}

export function readConfig(): ExtensionConfig {
  const cfg = vscode.workspace.getConfiguration('remoteCoder');
  return {
    port: cfg.get<number>('port', 7337),
    host: cfg.get<string>('host', '0.0.0.0'),
    autoStart: cfg.get<boolean>('autoStart', false),
    excludeGlobs: cfg.get<string[]>('excludeGlobs', [
      '**/node_modules/**',
      '**/.git/**',
      '**/dist/**',
      '**/build/**',
      '**/out/**',
      '**/.dart_tool/**',
    ]),
  };
}

export async function getOrCreateToken(context: vscode.ExtensionContext): Promise<string> {
  const existing = context.globalState.get<string>(TOKEN_KEY);
  if (existing && /^[0-9a-f]{32}$/.test(existing)) {
    return existing;
  }
  return regenerateToken(context);
}

export async function regenerateToken(context: vscode.ExtensionContext): Promise<string> {
  const token = crypto.randomBytes(16).toString('hex');
  await context.globalState.update(TOKEN_KEY, token);
  return token;
}

