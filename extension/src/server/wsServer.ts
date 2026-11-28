import * as crypto from 'node:crypto';
import * as http from 'node:http';
import { WebSocket, WebSocketServer } from 'ws';
import type { Router } from './router.js';

const MAX_PAYLOAD_BYTES = 1024 * 1024;
const HEARTBEAT_MS = 15_000;

export interface WsServerOptions {
  router: Router;
  getToken: () => string;
  onClientConnected: () => void;
  onConnectionChange: (connected: boolean) => void;
}

export interface WsServer {
  start(host: string, port: number): Promise<void>;
  stop(): Promise<void>;
  disconnectAll(code?: number, reason?: string): void;
  sendEvent(event: string, data: unknown): void;
  isConnected(): boolean;
  isRunning(): boolean;
}

function tokensEqual(provided: string | null, expected: string): boolean {
  if (!provided) {
    return false;
  }
  const a = Buffer.from(provided, 'utf8');
  const b = Buffer.from(expected, 'utf8');
  if (a.length !== b.length) {
    return false;
  }
  return crypto.timingSafeEqual(a, b);
}

export function createWsServer(options: WsServerOptions): WsServer {
  let httpServer: http.Server | null = null;
  let wss: WebSocketServer | null = null;
  let activeSocket: WebSocket | null = null;
  let isAlive = false;
  let heartbeatTimer: NodeJS.Timeout | null = null;

  function clearActiveSocket(notify: boolean): void {
    if (activeSocket) {
      activeSocket = null;
      if (notify) {
        options.onConnectionChange(false);
      }
    }
  }

  function startHeartbeat(): void {
    stopHeartbeat();
    heartbeatTimer = setInterval(() => {
      if (!activeSocket) {
        return;
      }
      if (!isAlive) {
        const dead = activeSocket;
        clearActiveSocket(true);
        dead.terminate();
        return;
      }
      isAlive = false;
      activeSocket.ping();
    }, HEARTBEAT_MS);
  }

  function stopHeartbeat(): void {
    if (heartbeatTimer) {
      clearInterval(heartbeatTimer);
      heartbeatTimer = null;
    }
  }

  function sendEvent(event: string, data: unknown): void {
    if (activeSocket && activeSocket.readyState === WebSocket.OPEN) {
      activeSocket.send(JSON.stringify({ event, data }));
    }
  }

  async function start(host: string, port: number): Promise<void> {
    if (httpServer) {
      return;
    }

    const server = http.createServer((_req, res) => {
      res.writeHead(404);
      res.end();
    });

    const wsServer = new WebSocketServer({
      noServer: true,
      maxPayload: MAX_PAYLOAD_BYTES,
    });

    server.on('upgrade', (req, socket, head) => {
      const url = new URL(req.url ?? '/', 'http://localhost');
      if (url.pathname !== '/ws') {
        socket.write('HTTP/1.1 404 Not Found\r\nConnection: close\r\n\r\n');
        socket.destroy();
        return;
      }

      const providedToken = url.searchParams.get('token');
      if (!tokensEqual(providedToken, options.getToken())) {
        socket.write('HTTP/1.1 401 Unauthorized\r\nConnection: close\r\n\r\n');
        socket.destroy();
        return;
      }

      wsServer.handleUpgrade(req, socket, head, (ws) => {
        if (activeSocket && activeSocket !== ws) {
          const old = activeSocket;
          activeSocket = null;
          old.close(4001, 'replaced');
        }

        activeSocket = ws;
        isAlive = true;

        ws.on('pong', () => {
          isAlive = true;
        });

        ws.on('message', async (raw) => {
          const text = typeof raw === 'string' ? raw : raw.toString('utf8');
          const response = await options.router.handleRaw(text);
          if (ws.readyState === WebSocket.OPEN) {
            ws.send(JSON.stringify(response));
          }
        });

        ws.on('close', () => {
          if (activeSocket === ws) {
            clearActiveSocket(true);
          }
        });

        ws.on('error', () => {
          if (activeSocket === ws) {
            clearActiveSocket(true);
          }
        });

        options.onConnectionChange(true);
        options.onClientConnected();
      });
    });

    await new Promise<void>((resolve, reject) => {
      const onError = (err: Error) => {
        server.off('listening', onListening);
        reject(err);
      };
      const onListening = () => {
        server.off('error', onError);
        resolve();
      };
      server.once('error', onError);
      server.once('listening', onListening);
      server.listen(port, host);
    });

    httpServer = server;
    wss = wsServer;
    startHeartbeat();
  }

  function disconnectAll(code = 1000, reason = 'closed'): void {
    if (activeSocket) {
      const sock = activeSocket;
      clearActiveSocket(true);
      sock.close(code, reason);
    }
  }

  async function stop(): Promise<void> {
    stopHeartbeat();
    disconnectAll(1000, 'server stopped');

    const currentWss = wss;
    const currentHttp = httpServer;
    wss = null;
    httpServer = null;

    if (currentWss) {
      await new Promise<void>((resolve) => currentWss.close(() => resolve()));
    }
    if (currentHttp) {
      await new Promise<void>((resolve) => currentHttp.close(() => resolve()));
    }
  }

  return {
    start,
    stop,
    disconnectAll,
    sendEvent,
    isConnected: () => activeSocket !== null && activeSocket.readyState === WebSocket.OPEN,
    isRunning: () => httpServer !== null,
  };
}

