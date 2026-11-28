import * as vscode from 'vscode';

export type ServerStatus = 'off' | 'waiting' | 'connected' | 'error';

export interface StatusBarController {
  update(status: ServerStatus, url?: string): void;
  dispose(): void;
}

export function createStatusBar(): StatusBarController {
  const item = vscode.window.createStatusBarItem(vscode.StatusBarAlignment.Left, 100);
  item.show();

  function update(status: ServerStatus, url?: string): void {
    switch (status) {
      case 'off':
        item.text = '$(debug-disconnect) Remote Coder: Off';
        item.tooltip = 'Click to start Remote Coder server';
        item.command = 'remoteCoder.start';
        break;
      case 'waiting':
        item.text = '$(broadcast) Remote Coder: Waiting for phone';
        item.tooltip = url ? `Listening at ${url} (click to copy URL)` : 'Waiting for phone';
        item.command = 'remoteCoder.copyUrl';
        break;
      case 'connected':
        item.text = '$(check) Remote Coder: Phone connected';
        item.tooltip = url ? `Connected at ${url}` : 'Phone connected';
        item.command = 'remoteCoder.copyUrl';
        break;
      case 'error':
        item.text = '$(error) Remote Coder: Port busy';
        item.tooltip = 'Port is already in use. Click to retry';
        item.command = 'remoteCoder.start';
        break;
    }
  }

  update('off');

  return {
    update,
    dispose: () => item.dispose(),
  };
}

