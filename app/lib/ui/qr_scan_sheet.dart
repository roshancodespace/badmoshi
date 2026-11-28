// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../app_state.dart';
import '../ws/ws_client.dart';
import 'widgets/m3e_button.dart';

String buildWsUrlFromParts({
  required String host,
  String port = '7337',
  String token = '',
}) {
  final cleanHost = host.trim();
  if (cleanHost.isEmpty) return '';
  if (cleanHost.startsWith('ws://') || cleanHost.startsWith('wss://')) {
    return cleanHost;
  }
  final cleanPort = port.trim().isEmpty ? '7337' : port.trim();
  final cleanToken = token.trim();
  final base = 'ws://$cleanHost:$cleanPort/ws';
  if (cleanToken.isEmpty) return base;
  return '$base?token=${Uri.encodeQueryComponent(cleanToken)}';
}

({String host, String port, String token}) parseWsUrlParts(String rawUrl) {
  final uri = Uri.tryParse(rawUrl.trim());
  if (uri == null || uri.host.isEmpty) {
    return (host: '', port: '7337', token: '');
  }
  return (
    host: uri.host,
    port: uri.hasPort ? '${uri.port}' : '7337',
    token: uri.queryParameters['token'] ?? '',
  );
}

Future<String?> showQrScannerDialog(BuildContext context) {
  return Navigator.of(context).push<String>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => const _QrScannerScreen(),
    ),
  );
}

class _QrScannerScreen extends StatefulWidget {
  const _QrScannerScreen();

  @override
  State<_QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<_QrScannerScreen> {
  final MobileScannerController _controller = MobileScannerController();
  bool _handled = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    for (final b in capture.barcodes) {
      final raw = b.rawValue?.trim();
      if (raw != null &&
          (raw.startsWith('ws://') || raw.startsWith('wss://'))) {
        _handled = true;
        Navigator.of(context).pop(raw);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan VS Code QR'),
        actions: [
          IconButton(
            icon: const Icon(Icons.flash_on),
            onPressed: () => _controller.toggleTorch(),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(controller: _controller, onDetect: _onDetect),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text(
                'Point camera at the QR in VS Code Remote Coder panel',
                style: TextStyle(color: Colors.white),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

void showWsConnectSheet(
  BuildContext context,
  AppState state, {
  bool startWithUrlMode = false,
}) {
  final initialParts = parseWsUrlParts(state.config.wsUrl);
  final hostCtrl = TextEditingController(text: initialParts.host);
  final portCtrl = TextEditingController(text: initialParts.port);
  final tokenCtrl = TextEditingController(text: initialParts.token);
  final urlCtrl = TextEditingController(text: state.config.wsUrl);
  var urlMode = startWithUrlMode;

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) => ListenableBuilder(
        listenable: state,
        builder: (context, _) {
          final cs = Theme.of(context).colorScheme;
          final wsStatus = state.wsStatus;
          final err = state.ws.errorMessage;
          final isConnected = wsStatus == WsStatus.connected;

          Future<void> connectNow() async {
            final targetUrl = urlMode
                ? urlCtrl.text.trim()
                : buildWsUrlFromParts(
                    host: hostCtrl.text,
                    port: portCtrl.text,
                    token: tokenCtrl.text,
                  );
            if (targetUrl.isEmpty) return;
            urlCtrl.text = targetUrl;
            await state.connectWs(targetUrl);
          }

          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                18,
                0,
                18,
                MediaQuery.of(ctx).viewInsets.bottom + 18,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Link VS Code',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        M3eButton.tonal(
                          size: M3eButtonSize.small,
                          icon: CupertinoIcons.qrcode_viewfinder,
                          label: 'Scan QR',
                          onPressed: () async {
                            final scanned = await showQrScannerDialog(context);
                            if (scanned != null) {
                              urlCtrl.text = scanned;
                              final parts = parseWsUrlParts(scanned);
                              hostCtrl.text = parts.host;
                              portCtrl.text = parts.port;
                              tokenCtrl.text = parts.token;
                              await state.connectWs(scanned);
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      switch (wsStatus) {
                        WsStatus.connected =>
                          'Connected to ${state.mirror.workspaceName ?? "workspace"}',
                        WsStatus.connecting => 'Connecting…',
                        WsStatus.error => err ?? 'Connection failed',
                        WsStatus.disconnected => 'Scan the QR in VS Code, enter IP + port + token, or paste the ws:// URL.',
                      },
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 12.5,
                        color: wsStatus == WsStatus.error
                            ? cs.error
                            : isConnected
                            ? cs.primary
                            : cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('IP, Port & Token'),
                          showCheckmark: false,
                          selected: !urlMode,
                          onSelected: (_) =>
                              setModalState(() => urlMode = false),
                        ),
                        ChoiceChip(
                          label: const Text('Full ws:// URL'),
                          showCheckmark: false,
                          selected: urlMode,
                          onSelected: (_) =>
                              setModalState(() => urlMode = true),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (!urlMode) ...[
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: hostCtrl,
                              keyboardType: TextInputType.url,
                              decoration: const InputDecoration(
                                labelText: 'Local IP / Host',
                                hintText: '192.168.1.10',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 1,
                            child: TextField(
                              controller: portCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Port',
                                hintText: '7337',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: tokenCtrl,
                        decoration: InputDecoration(
                          labelText: 'Token',
                          hintText: 'Paste pairing token',
                          suffixIcon: IconButton(
                            icon: const Icon(
                              CupertinoIcons.doc_on_clipboard,
                              size: 18,
                            ),
                            onPressed: () async {
                              final clip = await Clipboard.getData(
                                Clipboard.kTextPlain,
                              );
                              if (clip?.text != null) {
                                final raw = clip!.text!.trim();
                                if (raw.startsWith('ws://') ||
                                    raw.startsWith('wss://')) {
                                  final parts = parseWsUrlParts(raw);
                                  setModalState(() {
                                    hostCtrl.text = parts.host;
                                    portCtrl.text = parts.port;
                                    tokenCtrl.text = parts.token;
                                    urlCtrl.text = raw;
                                  });
                                } else {
                                  setModalState(() => tokenCtrl.text = raw);
                                }
                              }
                            },
                          ),
                        ),
                      ),
                    ] else ...[
                      TextField(
                        controller: urlCtrl,
                        keyboardType: TextInputType.url,
                        decoration: InputDecoration(
                          labelText: 'WebSocket URL',
                          hintText: 'ws://192.168.1.10:7337/ws?token=...',
                          suffixIcon: IconButton(
                            icon: const Icon(
                              CupertinoIcons.doc_on_clipboard,
                              size: 18,
                            ),
                            onPressed: () async {
                              final clip = await Clipboard.getData(
                                Clipboard.kTextPlain,
                              );
                              if (clip?.text != null) {
                                setModalState(
                                  () => urlCtrl.text = clip!.text!.trim(),
                                );
                              }
                            },
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        if (isConnected)
                          Expanded(
                            child: M3eButton.outlined(
                              icon: Icons.link_off_rounded,
                              label: 'Disconnect',
                              onPressed: () => state.disconnectWs(),
                            ),
                          )
                        else
                          Expanded(
                            child: M3eButton.filled(
                              icon: CupertinoIcons.bolt_fill,
                              label: wsStatus == WsStatus.connecting
                                  ? 'Connecting…'
                                  : 'Connect',
                              onPressed: wsStatus == WsStatus.connecting
                                  ? null
                                  : connectNow,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}
