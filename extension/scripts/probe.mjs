import * as readline from 'node:readline';
import { WebSocket } from 'ws';

const url = process.argv[2];
if (!url) {
  console.error('Usage: node scripts/probe.mjs <ws://host:port/ws?token=...>');
  process.exit(1);
}

const ws = new WebSocket(url);

ws.on('open', () => {
  console.log('[probe] connected');
});

ws.on('message', (data) => {
  console.log(data.toString());
});

ws.on('close', (code, reason) => {
  console.log(`[probe] closed (${code}): ${reason.toString()}`);
  process.exit(0);
});

ws.on('error', (err) => {
  console.error('[probe] error:', err.message);
  process.exit(1);
});

const rl = readline.createInterface({ input: process.stdin, crlfDelay: Infinity });
rl.on('line', (line) => {
  const trimmed = line.trim();
  if (!trimmed) {
    return;
  }
  if (ws.readyState === WebSocket.OPEN) {
    ws.send(trimmed);
  }
});
rl.on('close', () => ws.close());

