export type Path = string;

export interface Pos {
  line: number;
  character: number;
}

export interface Range {
  start: Pos;
  end: Pos;
}

export interface Selection {
  anchor: Pos;
  active: Pos;
}

export interface EditorState {
  path: Path;
  languageId: string;
  version: number;
  isDirty: boolean;
  eol: '\n' | '\r\n';
  content: string | null;
  tooLarge?: boolean;
  selections: Selection[];
}

export interface TabInfo {
  path: Path;
  isActive: boolean;
  isDirty: boolean;
}

export interface StateSnapshot {
  active: EditorState | null;
  tabs: TabInfo[];
  focused: boolean;
}

export interface NavState {
  open: boolean;
  value: string;
  resolution: Resolution | null;
}

export interface DocChange {
  range: Range;
  rangeOffset: number;
  rangeLength: number;
  text: string;
}

export type ErrorCode =
  | 'unauthorized'
  | 'bad_request'
  | 'no_active_editor'
  | 'wrong_file'
  | 'version_mismatch'
  | 'not_found'
  | 'exists'
  | 'is_directory'
  | 'outside_workspace'
  | 'forbidden'
  | 'no_picker'
  | 'internal';

export type Resolution =
  | { status: 'open'; path: Path }
  | { status: 'create'; path: Path; kind: 'file' | 'folder' }
  | { status: 'ambiguous'; candidates: Path[] }
  | { status: 'none' }
  | { status: 'invalid'; code: ErrorCode; message: string };

export interface RpcError {
  code: ErrorCode;
  message: string;
  data?: Record<string, unknown>;
}

export interface RequestMessage {
  id: string;
  type: string;
  params?: Record<string, unknown>;
}

export type ResponseMessage =
  | { id: string; ok: true; result: unknown }
  | { id: string; ok: false; error: RpcError };

export interface EventMessage {
  event: string;
  data: unknown;
}

export interface ProtocolFailure {
  readonly isProtocolFailure: true;
  readonly error: RpcError;
}

export function protocolError(
  code: ErrorCode,
  message: string,
  data?: Record<string, unknown>,
): ProtocolFailure {
  return {
    isProtocolFailure: true,
    error: data ? { code, message, data } : { code, message },
  };
}

export function isProtocolFailure(value: unknown): value is ProtocolFailure {
  return (
    typeof value === 'object' &&
    value !== null &&
    'isProtocolFailure' in value &&
    (value as ProtocolFailure).isProtocolFailure === true
  );
}

