import { isProtocolFailure, type RequestMessage, type ResponseMessage } from '../core/protocol.js';

export type CommandHandler = (params: Record<string, unknown>) => Promise<unknown> | unknown;

export interface Router {
  handleRaw(raw: string): Promise<ResponseMessage>;
}

function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

export function createRouter(handlers: Record<string, CommandHandler>): Router {
  return {
    async handleRaw(raw: string): Promise<ResponseMessage> {
      let parsed: unknown;
      try {
        parsed = JSON.parse(raw);
      } catch {
        return {
          id: '',
          ok: false,
          error: { code: 'bad_request', message: 'Malformed JSON.' },
        };
      }

      if (!isPlainObject(parsed)) {
        return {
          id: '',
          ok: false,
          error: { code: 'bad_request', message: 'Message must be a JSON object.' },
        };
      }

      const id = typeof parsed.id === 'string' ? parsed.id : '';
      if (typeof parsed.id !== 'string' || typeof parsed.type !== 'string' || parsed.type.length === 0) {
        return {
          id,
          ok: false,
          error: { code: 'bad_request', message: 'Message must include string "id" and "type".' },
        };
      }

      const msg: RequestMessage = {
        id,
        type: parsed.type,
        params: isPlainObject(parsed.params) ? parsed.params : {},
      };

      const handler = handlers[msg.type];
      if (!handler) {
        return {
          id,
          ok: false,
          error: { code: 'bad_request', message: `Unknown command: ${msg.type}` },
        };
      }

      try {
        const result = await handler(msg.params ?? {});
        return { id, ok: true, result };
      } catch (err) {
        if (isProtocolFailure(err)) {
          return { id, ok: false, error: err.error };
        }
        const message = err instanceof Error ? err.message : 'Internal error';
        return { id, ok: false, error: { code: 'internal', message } };
      }
    },
  };
}

