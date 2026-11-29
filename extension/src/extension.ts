import * as fs from 'node:fs';
import * as os from 'node:os';
import * as path from 'node:path';
import { GITHUB_LATEST_RELEASE_URL, compareSemver, parseLatestVsixRelease } from './core/updater';
import * as vscode from 'vscode';
import { getOrCreateToken, readConfig, regenerateToken } from './config.js';
import { getLanAddresses } from './core/network.js';
import { protocolError } from './core/protocol.js';
import { createEditingHandlers } from './editor/editing.js';
import { createFileIndex } from './editor/fileIndex.js';
import { openFile, resolveAndActPathMode } from './editor/fileOps.js';
import { getStateSnapshot, registerStateStreamer } from './editor/stateStreamer.js';
import {
  navAccept,
  navCancel,
  navOpen,
  navResolve,
  navSetValue,
  navShortestQuery,
  openNavigatorForHuman,
  setNavStateListener,
} from './nav/navigator.js';
import { createRouter } from './server/router.js';
import { createWsServer } from './server/wsServer.js';
import { buildQrSvg, createPanelProvider, readPreflight } from './ui/panelView.js';
import { createStatusBar } from './ui/statusBar.js';

export async function activate(context: vscode.ExtensionContext): Promise<void> {
  let token = await getOrCreateToken(context);
  const statusBar = createStatusBar();
  const extensionVersion = String(context.extension.packageJSON.version ?? '0.0.1');
  const { provider: panelProvider, push: pushPanel } = createPanelProvider();

  function buildUrl(): string {
    const cfg = readConfig();
    const ip = getLanAddresses()[0] ?? '127.0.0.1';
    return `ws://${ip}:${cfg.port}/ws?token=${token}`;
  }

  async function pushPanelState(status: Parameters<typeof statusBar.update>[0]): Promise<void> {
    const cfg = readConfig();
    const addrs = getLanAddresses();
    const primary = addrs[0] ?? '127.0.0.1';
    const url = server.isRunning() ? `ws://${primary}:${cfg.port}/ws?token=${token}` : '';
    const qrSvg = url ? await buildQrSvg(url) : '';
    pushPanel({
      status,
      url,
      qrSvg,
      primaryAddress: primary,
      otherAddresses: addrs.slice(1),
      preflight: readPreflight(),
    });
  }

  const fileIndex = createFileIndex(
    readConfig().excludeGlobs.join(','),
    (added, removed) => {
      server.sendEvent('files.changed', { added, removed });
    },
  );

  const router = createRouter({
    ...createEditingHandlers(),

    'files.list': () => ({
      files: fileIndex.getFiles(),
      truncated: fileIndex.isTruncated(),
    }),

    'nav.open': (params) => {
      const value = typeof params.value === 'string' ? params.value : undefined;
      return navOpen(() => fileIndex.getFiles(), value);
    },

    'nav.setValue': (params) => {
      if (typeof params.value !== 'string') {
        throw protocolError('bad_request', '"value" must be a string.');
      }
      return navSetValue(() => fileIndex.getFiles(), params.value);
    },

    'nav.accept': () => navAccept(),

    'nav.cancel': () => navCancel(),

    'nav.resolve': (params) => {
      if (typeof params.query !== 'string') {
        throw protocolError('bad_request', '"query" must be a string.');
      }
      return navResolve(() => fileIndex.getFiles(), params.query);
    },

    'nav.shortestQuery': (params) => {
      if (typeof params.path !== 'string') {
        throw protocolError('bad_request', '"path" must be a string.');
      }
      const minFL = typeof params.minFragmentLength === 'number' ? params.minFragmentLength : undefined;
      return navShortestQuery(() => fileIndex.getFiles(), params.path, minFL);
    },

    'file.open': async (params) => {
      if (typeof params.path !== 'string') {
        throw protocolError('bad_request', '"path" must be a string.');
      }
      return openFile(params.path);
    },

    'file.create': async (params) => {
      if (typeof params.path !== 'string') {
        throw protocolError('bad_request', '"path" must be a string.');
      }
      return resolveAndActPathMode(params.path);
    },
  });

  const server = createWsServer({
    router,
    getToken: () => token,
    onClientConnected: () => {
      const workspaceName = vscode.workspace.workspaceFolders?.[0]?.name ?? 'workspace';
      server.sendEvent('hello', {
        protocol: 1,
        workspace: { name: workspaceName },
        extensionVersion,
      });
      server.sendEvent('state.snapshot', getStateSnapshot());
    },
    onConnectionChange: (connected) => {
      const st = !server.isRunning() ? 'off' : connected ? 'connected' : 'waiting';
      statusBar.update(st, buildUrl());
      void pushPanelState(st);
    },
  });

  async function startServer(): Promise<void> {
    if (server.isRunning()) {
      return;
    }
    const cfg = readConfig();
    try {
      await server.start(cfg.host, cfg.port);
      statusBar.update('waiting', buildUrl());
      void pushPanelState('waiting');
    } catch (err) {
      const isInUse =
        err instanceof Error && 'code' in err &&
        (err as NodeJS.ErrnoException).code === 'EADDRINUSE';
      statusBar.update('error');
      void pushPanelState('error');
      const msg = isInUse
        ? `Port ${cfg.port} is already in use. Change remoteCoder.port or stop the other process.`
        : `Remote Coder failed to start: ${err instanceof Error ? err.message : String(err)}`;
      vscode.window.showErrorMessage(`Remote Coder: ${msg}`);
    }
  }

  async function stopServer(): Promise<void> {
    if (!server.isRunning()) {
      return;
    }
    await server.stop();
    statusBar.update('off');
    void pushPanelState('off');
  }

  const streamer = registerStateStreamer((event, data) => {
    server.sendEvent(event, data);
  });
  setNavStateListener((state) => {
    server.sendEvent('nav.state', state);
  });

  // Re-push panel state when VS Code settings change (preflight)
  const onConfigChange = vscode.workspace.onDidChangeConfiguration((e) => {
    if (
      e.affectsConfiguration('files.autoSave') ||
      e.affectsConfiguration('editor.formatOnSave') ||
      e.affectsConfiguration('editor.codeActionsOnSave')
    ) {
      const st: Parameters<typeof statusBar.update>[0] =
        !server.isRunning() ? 'off' : server.isConnected() ? 'connected' : 'waiting';
      void pushPanelState(st);
    }
  });

  context.subscriptions.push(
    statusBar,
    streamer,
    fileIndex,
    onConfigChange,
    vscode.window.registerWebviewViewProvider('remoteCoder.panel', panelProvider),
    vscode.commands.registerCommand('remoteCoder.start', startServer),
    vscode.commands.registerCommand('remoteCoder.stop', stopServer),
    vscode.commands.registerCommand('remoteCoder.copyUrl', async () => {
      const url = buildUrl();
      await vscode.env.clipboard.writeText(url);
      vscode.window.setStatusBarMessage('Remote Coder URL copied to clipboard', 3000);
    }),
    vscode.commands.registerCommand('remoteCoder.regenerateToken', async () => {
      token = await regenerateToken(context);
      server.disconnectAll(4001, 'token_regenerated');
      if (server.isRunning()) {
        statusBar.update('waiting', buildUrl());
        void pushPanelState('waiting');
      }
    }),
    vscode.commands.registerCommand('remoteCoder.navigate', () => {
      openNavigatorForHuman(() => fileIndex.getFiles());
    }),
    vscode.commands.registerCommand('remoteCoder.checkUpdate', async () => {
      const current = String(context.extension.packageJSON?.version ?? '0.0.0');
      await vscode.window.withProgress(
        { location: vscode.ProgressLocation.Notification, title: 'Checking for updates...' },
        async () => {
          try {
            const res = await fetch(GITHUB_LATEST_RELEASE_URL, {
              headers: { Accept: 'application/vnd.github+json' },
            });
            if (!res.ok) {
              void vscode.window.showErrorMessage(`Update check failed (HTTP ${res.status})`);
              return;
            }
            const release = parseLatestVsixRelease(await res.text());
            if (!release || compareSemver(release.version, current) <= 0) {
              void vscode.window.showInformationMessage(`Already on the latest version (v${current}).`);
              return;
            }
            if (!release.vsixUrl) {
              void vscode.window.showWarningMessage(`Update v${release.version} found, but no .vsix asset is attached.`);
              return;
            }
            const choice = await vscode.window.showInformationMessage(
              `Update available: v${release.version} (current v${current}). Install now?`,
              'Install & Reload',
              'Later',
            );
            if (choice !== 'Install & Reload') return;

            const vsixRes = await fetch(release.vsixUrl);
            if (!vsixRes.ok) {
              void vscode.window.showErrorMessage(`Failed to download VSIX (HTTP ${vsixRes.status})`);
              return;
            }
            const vsixPath = path.join(os.tmpdir(), `remote-coder-${release.version}.vsix`);
            fs.writeFileSync(vsixPath, Buffer.from(await vsixRes.arrayBuffer()));
            await vscode.commands.executeCommand(
              'workbench.extensions.installExtension',
              vscode.Uri.file(vsixPath),
            );
            const reload = await vscode.window.showInformationMessage(
              `Installed v${release.version}. Reload window to apply.`,
              'Reload Window',
            );
            if (reload === 'Reload Window') {
              await vscode.commands.executeCommand('workbench.action.reloadWindow');
            }
          } catch (err) {
            void vscode.window.showErrorMessage(
              `Update check failed: ${err instanceof Error ? err.message : String(err)}`,
            );
          }
        },
      );
    }),
    vscode.commands.registerCommand('remoteCoder.showPanel', async () => {
      await vscode.commands.executeCommand('remoteCoder.panel.focus');
    }),
    {
      dispose: () => {
        setNavStateListener(null);
        void server.stop();
      },
    },
  );

  if (readConfig().autoStart) {
    void startServer();
  }
}

export function deactivate(): void {}
