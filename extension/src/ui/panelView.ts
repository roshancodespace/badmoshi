import * as crypto from 'node:crypto';
import * as vscode from 'vscode';
import QRCode from 'qrcode';

export type ServerStatus = 'off' | 'waiting' | 'connected' | 'error';

export interface PanelState {
  status: ServerStatus;
  url: string;
  qrSvg: string;
  primaryAddress: string;
  otherAddresses: string[];
  preflight: {
    autoSave: boolean;
    formatOnSave: boolean;
    codeActionsOnSave: boolean;
  };
}

export function readPreflight(): PanelState['preflight'] {
  const filesCfg = vscode.workspace.getConfiguration('files');
  const editorCfg = vscode.workspace.getConfiguration('editor');
  const autoSave = filesCfg.get<string>('autoSave', 'off') !== 'off';
  const formatOnSave = editorCfg.get<boolean>('formatOnSave', false);
  const raw = editorCfg.get<Record<string, unknown>>('codeActionsOnSave', {});
  const codeActionsOnSave = Object.keys(raw).length > 0;
  return { autoSave, formatOnSave, codeActionsOnSave };
}

export async function buildQrSvg(url: string): Promise<string> {
  if (!url) {
    return '';
  }
  try {
    return await QRCode.toString(url, { type: 'svg', margin: 1 });
  } catch {
    return '';
  }
}

function nonce(): string {
  return crypto.randomBytes(16).toString('base64');
}

function html(n: string): string {
  return `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta http-equiv="Content-Security-Policy"
  content="default-src 'none'; style-src 'nonce-${n}'; script-src 'nonce-${n}';">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Remote Coder</title>
<style nonce="${n}">
  *{box-sizing:border-box;margin:0;padding:0}
  body{
    font-family:var(--vscode-font-family);
    font-size:var(--vscode-font-size);
    color:var(--vscode-foreground);
    background:var(--vscode-sideBar-background);
    padding:16px;
    line-height:1.5;
  }
  section{
    margin-bottom:20px;
    padding-bottom:20px;
    border-bottom:1px solid var(--vscode-sideBarSectionHeader-border,rgba(255,255,255,.08));
  }
  section:last-child{border-bottom:none;margin-bottom:0;padding-bottom:0}
  /* status */
  #status-line{
    font-size:.95em;
    font-weight:600;
    padding:8px 10px;
    border-radius:4px;
    margin-bottom:20px;
    background:var(--vscode-badge-background,rgba(255,255,255,.07));
    letter-spacing:.01em;
  }
  /* section headings */
  h2{
    font-size:.7em;
    font-weight:600;
    text-transform:uppercase;
    letter-spacing:.08em;
    opacity:.5;
    margin-bottom:12px;
  }
  /* checklist */
  .checklist{list-style:none}
  .checklist li{
    display:grid;
    grid-template-columns:20px 1fr;
    gap:0 8px;
    padding:5px 0;
    opacity:.35;
    transition:opacity .25s;
    align-items:start;
  }
  .checklist li.done{opacity:1;color:var(--vscode-charts-green,#4ec9b0)}
  .checklist li.active{opacity:1}
  .check{padding-top:1px;font-size:.9em}
  .cl-label{display:flex;flex-direction:column;gap:2px}
  .cl-note{font-size:.78em;opacity:.55;line-height:1.3}
  /* connection */
  .url-box{
    font-family:var(--vscode-editor-font-family,monospace);
    font-size:.8em;
    word-break:break-all;
    padding:7px 10px;
    background:var(--vscode-input-background);
    border:1px solid var(--vscode-input-border,rgba(255,255,255,.12));
    border-radius:4px;
    margin-bottom:10px;
    line-height:1.4;
  }
  #qr-container{margin:4px 0 10px}
  #qr-container svg{display:block;width:152px;height:152px;border-radius:4px}
  .btn-row{display:flex;gap:8px;flex-wrap:wrap;margin-top:2px}
  button{
    font-family:var(--vscode-font-family);
    font-size:.85em;
    cursor:pointer;
    padding:5px 12px;
    border-radius:3px;
    border:1px solid var(--vscode-button-border,rgba(255,255,255,.12));
    background:var(--vscode-button-secondaryBackground);
    color:var(--vscode-button-secondaryForeground);
    white-space:nowrap;
  }
  button:hover{background:var(--vscode-button-secondaryHoverBackground)}
  .other-addr{
    font-size:.78em;
    opacity:.5;
    margin-top:10px;
    line-height:1.5;
    word-break:break-all;
  }
  /* shortcuts */
  .shortcut-line{display:flex;align-items:center;gap:10px;margin-bottom:10px}
  .kbd{
    font-family:var(--vscode-editor-font-family,monospace);
    font-size:.8em;
    background:var(--vscode-keybindingLabel-background,rgba(128,128,128,.17));
    border:1px solid var(--vscode-keybindingLabel-border,rgba(128,128,128,.4));
    padding:2px 7px;
    border-radius:3px;
    white-space:nowrap;
  }
  .mac-hint{font-size:.8em;opacity:.5}
  .grammar{
    display:table;
    width:100%;
    font-size:.82em;
    line-height:1;
  }
  .grammar-row{
    display:table-row;
  }
  .grammar-row>span{
    display:table-cell;
    padding:3px 0;
    vertical-align:top;
  }
  .grammar-row>.gc{
    font-family:var(--vscode-editor-font-family,monospace);
    white-space:nowrap;
    padding-right:12px;
  }
  .grammar-row>.gd{opacity:.55}
  /* preflight */
  .warn{
    display:flex;
    gap:8px;
    align-items:flex-start;
    font-size:.82em;
    padding:5px 0;
    color:var(--vscode-editorWarning-foreground,#cca700);
    line-height:1.4;
  }
  .warn-icon{flex-shrink:0;padding-top:1px}
  .hidden{display:none}
</style>
</head>
<body>

<div id="status-line">Stopped</div>

<section>
  <h2>Setup</h2>
  <ul class="checklist">
    <li id="cl-start">
      <span class="check">○</span>
      <span class="cl-label"><span>Start the server</span></span>
    </li>
    <li id="cl-wifi">
      <span class="check">○</span>
      <span class="cl-label">
        <span>Phone on the same Wi-Fi</span>
        <span class="cl-note">Home network only — connection is unencrypted</span>
      </span>
    </li>
    <li id="cl-scan">
      <span class="check">○</span>
      <span class="cl-label"><span>Scan QR or enter URL + token in the app</span></span>
    </li>
    <li id="cl-conn">
      <span class="check">○</span>
      <span class="cl-label"><span>Connected</span></span>
    </li>
  </ul>
</section>

<section id="server-section" class="hidden">
  <h2>Connection</h2>
  <div id="url-display" class="url-box">—</div>
  <div id="qr-container"></div>
  <div class="btn-row">
    <button id="btn-copy">Copy URL</button>
    <button id="btn-regen">Regenerate token</button>
  </div>
  <div id="other-addr" class="other-addr"></div>
</section>

<section>
  <h2>Navigator shortcut</h2>
  <div class="shortcut-line">
    <span class="kbd">Ctrl+Alt+J</span>
    <span class="mac-hint">Mac: ⌘⌥J</span>
  </div>
  <div class="grammar">
    <div class="grammar-row"><span class="gc">file.txt</span><span class="gd">open or create by name</span></div>
    <div class="grammar-row"><span class="gc">frag name.ext</span><span class="gd">folder fragment + name</span></div>
    <div class="grammar-row"><span class="gc">folder/file.txt</span><span class="gd">exact path from root</span></div>
  </div>
</section>

<section id="preflight-section" class="hidden">
  <h2>Preflight warnings</h2>
  <div id="warn-autosave" class="warn hidden">
    <span class="warn-icon">⚠</span>
    <span><b>files.autoSave</b> is not <code>off</code> — may save mid-typing</span>
  </div>
  <div id="warn-format" class="warn hidden">
    <span class="warn-icon">⚠</span>
    <span><b>editor.formatOnSave</b> is true — rewrites content on save</span>
  </div>
  <div id="warn-actions" class="warn hidden">
    <span class="warn-icon">⚠</span>
    <span><b>editor.codeActionsOnSave</b> is set — may alter content on save</span>
  </div>
</section>

<script nonce="${n}">
(function(){
  const vscode = acquireVsCodeApi();

  const $ = id => document.getElementById(id);
  const statusLine = $('status-line');
  const serverSection = $('server-section');
  const urlDisplay = $('url-display');
  const qrContainer = $('qr-container');
  const otherAddr = $('other-addr');
  const preflightSection = $('preflight-section');

  function setChecklist(status){
    const items = {
      'cl-start': status !== 'off',
      'cl-wifi':  status !== 'off',
      'cl-scan':  status === 'connected',
      'cl-conn':  status === 'connected',
    };
    for(const [id, done] of Object.entries(items)){
      const el = $(id);
      el.classList.toggle('done', done);
      el.classList.toggle('active', !done && status !== 'off');
      el.querySelector('.check').textContent = done ? '✓' : '○';
    }
  }

  window.addEventListener('message', e => {
    const s = e.data;
    // status line
    const labels = {
      off: 'Stopped',
      waiting: 'Waiting for phone…',
      connected: 'Phone connected ✓',
      error: 'Error — port busy',
    };
    statusLine.textContent = labels[s.status] ?? s.status;

    setChecklist(s.status);

    // server section
    const running = s.status !== 'off';
    serverSection.classList.toggle('hidden', !running);
    if(running){
      urlDisplay.textContent = s.url || '—';
      qrContainer.innerHTML = s.qrSvg || '';
      otherAddr.textContent = s.otherAddresses && s.otherAddresses.length
        ? 'Also reachable at: ' + s.otherAddresses.join(', ')
        : '';
    }

    // preflight
    const pf = s.preflight || {};
    const anyWarn = pf.autoSave || pf.formatOnSave || pf.codeActionsOnSave;
    preflightSection.classList.toggle('hidden', !anyWarn);
    $('warn-autosave').classList.toggle('hidden', !pf.autoSave);
    $('warn-format').classList.toggle('hidden', !pf.formatOnSave);
    $('warn-actions').classList.toggle('hidden', !pf.codeActionsOnSave);
  });

  $('btn-copy').addEventListener('click', () => vscode.postMessage({ command: 'copyUrl' }));
  $('btn-regen').addEventListener('click', () => vscode.postMessage({ command: 'regenerateToken' }));
  $('btn-update').addEventListener('click', () => vscode.postMessage({ command: 'checkUpdate' }));
})();
</script>
</body>
</html>`;
}

export function createPanelProvider(): {
  provider: vscode.WebviewViewProvider;
  push(state: PanelState): void;
} {
  let view: vscode.WebviewView | null = null;
  let latestState: PanelState | null = null;

  const provider: vscode.WebviewViewProvider = {
    resolveWebviewView(webviewView) {
      view = webviewView;
      webviewView.webview.options = { enableScripts: true };
      const n = nonce();
      webviewView.webview.html = html(n);
      // Handle messages from the webview (button clicks)
      webviewView.webview.onDidReceiveMessage((msg: { command: string }) => {
        if (msg.command === 'copyUrl') {
          void vscode.commands.executeCommand('remoteCoder.copyUrl');
        } else if (msg.command === 'regenerateToken') {
          void vscode.commands.executeCommand('remoteCoder.regenerateToken');
        } else if (msg.command === 'checkUpdate') {
          void vscode.commands.executeCommand('remoteCoder.checkUpdate');
        }
      });
      webviewView.onDidChangeVisibility(() => {
        if (webviewView.visible && latestState) {
          void webviewView.webview.postMessage(latestState);
        }
      });
      if (latestState) {
        void webviewView.webview.postMessage(latestState);
      }
    },
  };

  return {
    provider,
    push(state: PanelState) {
      latestState = state;
      if (view && view.visible) {
        void view.webview.postMessage(state);
      }
    },
  };
}

