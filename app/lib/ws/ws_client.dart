import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../core/editor_mirror.dart';

enum WsStatus { disconnected, connecting, connected, error }

class WsRpcException implements Exception {
  final String code;
  final String message;
  final Map<String, dynamic>? data;

  const WsRpcException(this.code, this.message, [this.data]);

  @override
  String toString() => '[$code] $message';
}

class WsClient {
  final EditorMirror mirror;
  final void Function() onChanged;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _reconnectTimer;
  Timer? _heartbeatTimer;
  final Map<String, Completer<Map<String, dynamic>>> _pending = {};
  final StreamController<String> _eventStream = StreamController<String>.broadcast();

  WsStatus status = WsStatus.disconnected;
  String? errorMessage;
  String? currentUrl;
  bool _manualClose = false;
  bool _autoReconnect = true;
  int _nextId = 1;
  int _reconnectAttempt = 0;

  WsClient({required this.mirror, required this.onChanged});

  Stream<String> get events => _eventStream.stream;
  bool get isConnected => status == WsStatus.connected;

  Future<void> connect(String url, {bool autoReconnect = true}) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return;

    _reconnectTimer?.cancel();
    _manualClose = false;
    _autoReconnect = autoReconnect;
    currentUrl = trimmed;
    await _teardownSocket();

    Uri uri;
    try {
      uri = Uri.parse(trimmed);
      if (uri.scheme != 'ws' && uri.scheme != 'wss') {
        throw const FormatException('URL must start with ws:// or wss://');
      }
    } catch (e) {
      status = WsStatus.error;
      errorMessage = 'Invalid WebSocket URL';
      onChanged();
      return;
    }

    status = WsStatus.connecting;
    errorMessage = null;
    onChanged();

    try {
      final channel = WebSocketChannel.connect(uri);
      _channel = channel;
      await channel.ready;

      status = WsStatus.connected;
      _reconnectAttempt = 0;
      _startHeartbeat();
      onChanged();

      _sub = channel.stream.listen(
        _onMessage,
        onError: (Object err) => _handleDisconnect('Connection error: $err'),
        onDone: () => _handleDisconnect(null),
      );
    } catch (err) {
      final msg = err.toString();
      final isUnauthorized = msg.contains('401');
      if (isUnauthorized) {
        _autoReconnect = false;
        _handleDisconnect('Invalid token (401)');
      } else {
        _handleDisconnect('Could not reach VS Code');
      }
    }
  }

  Future<void> disconnect() async {
    _manualClose = true;
    _reconnectTimer?.cancel();
    await _teardownSocket();
    mirror.reset();
    status = WsStatus.disconnected;
    errorMessage = null;
    onChanged();
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 15), (_) async {
      if (status != WsStatus.connected) return;
      try {
        await call('state.get', null, const Duration(seconds: 6));
      } catch (_) {
        if (!_manualClose && status == WsStatus.connected) {
          _handleDisconnect('WebSocket keepalive timed out');
        }
      }
    });
  }

  Future<void> _teardownSocket() async {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    await _sub?.cancel();
    _sub = null;
    await _channel?.sink.close();
    _channel = null;
    for (final c in _pending.values) {
      if (!c.isCompleted) {
        c.completeError(const WsRpcException('disconnected', 'Socket closed'));
      }
    }
    _pending.clear();
  }

  void _handleDisconnect(String? err) {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _sub = null;
    _channel = null;
    for (final c in _pending.values) {
      if (!c.isCompleted) {
        c.completeError(const WsRpcException('disconnected', 'Socket closed'));
      }
    }
    _pending.clear();
    mirror.reset();

    if (_manualClose) {
      status = WsStatus.disconnected;
      errorMessage = null;
      onChanged();
      return;
    }

    status = err != null ? WsStatus.error : WsStatus.disconnected;
    errorMessage = err;
    onChanged();

    if (_autoReconnect && currentUrl != null) {
      _reconnectAttempt++;
      final secs = (_reconnectAttempt * 3).clamp(3, 12);
      _reconnectTimer?.cancel();
      _reconnectTimer = Timer(Duration(seconds: secs), () {
        if (!_manualClose && currentUrl != null) {
          connect(currentUrl!, autoReconnect: _autoReconnect);
        }
      });
    }
  }

  void _onMessage(dynamic raw) {
    if (raw is! String) return;
    Map<String, dynamic> msg;
    try {
      msg = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return;
    }

    if (msg.containsKey('id')) {
      final id = msg['id'] as String?;
      final completer = id == null ? null : _pending.remove(id);
      if (completer == null || completer.isCompleted) return;
      if (msg['ok'] == true) {
        final result = msg['result'];
        completer.complete(
          result is Map<String, dynamic> ? result : <String, dynamic>{'value': result},
        );
      } else {
        final err = msg['error'] as Map<String, dynamic>? ?? const {};
        completer.completeError(
          WsRpcException(
            err['code'] as String? ?? 'internal',
            err['message'] as String? ?? 'Unknown error',
            err['data'] as Map<String, dynamic>?,
          ),
        );
      }
      return;
    }

    final event = msg['event'] as String?;
    if (event != null) {
      final rawData = msg['data'];
      final data = rawData is Map<String, dynamic> ? rawData : <String, dynamic>{};
      mirror.applyEvent(event, data);
      if (event == 'hello') {
        unawaited(refreshFiles());
      }
      _eventStream.add(event);
      // Skip rebuilding the full UI tree on high-frequency editor/cursor deltas;
      // AutomationRunner throttles UI updates while typing.
      if (event != 'doc.changed' && event != 'cursor.changed') {
        onChanged();
      }
    }
  }

  Future<Map<String, dynamic>> call(
    String type, [
    Map<String, dynamic>? params,
    Duration timeout = const Duration(seconds: 8),
  ]) async {
    final channel = _channel;
    if (channel == null || status != WsStatus.connected) {
      throw const WsRpcException('disconnected', 'Not connected to VS Code');
    }
    final id = (_nextId++).toString();
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;

    channel.sink.add(jsonEncode({
      'id': id,
      'type': type,
      'params': ?params,
    }));

    return completer.future.timeout(timeout, onTimeout: () {
      _pending.remove(id);
      throw WsRpcException('timeout', '$type timed out');
    });
  }

  Future<void> refreshFiles() async {
    try {
      final res = await call('files.list');
      final list = (res['files'] as List<dynamic>? ?? const []).whereType<String>().toList();
      final truncated = res['truncated'] as bool? ?? false;
      mirror.setFileList(list, truncated: truncated);
      onChanged();
    } catch (_) {
      // Ignore if socket closed mid-request.
    }
  }

  Future<String> shortestQuery(String path, {int? minFragmentLength}) async {
    final res = await call('nav.shortestQuery', {
      'path': path,
      'minFragmentLength': ?minFragmentLength,
    });
    return res['query'] as String? ?? path;
  }

  Future<void> dispose() async {
    _manualClose = true;
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    await _teardownSocket();
    await _eventStream.close();
  }
}
