import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import '../core/updater.dart';

const _channel = MethodChannel('com.remotecoder.remote_coder/updater');

Future<String> getAppVersion() async {
  try {
    final v = await _channel.invokeMethod<String>('getAppVersion');
    return v ?? '0.0.0';
  } catch (_) {
    return '0.0.0';
  }
}

Future<({ReleaseInfo? update, String currentVersion, String? error})>
    checkForAppUpdate() async {
  final current = await getAppVersion();
  try {
    final res = await http
        .get(
          Uri.parse(kLatestReleaseUrl),
          headers: const {'Accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      return (
        update: null,
        currentVersion: current,
        error: 'GitHub returned ${res.statusCode}',
      );
    }
    final release = parseLatestRelease(res.body);
    if (release == null || compareSemver(release.version, current) <= 0) {
      return (update: null, currentVersion: current, error: null);
    }
    return (update: release, currentVersion: current, error: null);
  } catch (e) {
    return (update: null, currentVersion: current, error: e.toString());
  }
}

Future<void> checkAndNotifyOnStartup(BuildContext context) async {
  final res = await checkForAppUpdate();
  if (!context.mounted || res.update == null) return;
  final release = res.update!;

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 8),
      content: Text('Update available: v${release.version}'),
      action: SnackBarAction(
        label: 'Update',
        onPressed: () {
          if (context.mounted) {
            showUpdateDialog(context, release, res.currentVersion);
          }
        },
      ),
    ),
  );
}

Future<void> showUpdateDialog(
  BuildContext context,
  ReleaseInfo release,
  String currentVersion,
) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => _UpdateDialog(
      release: release,
      currentVersion: currentVersion,
    ),
  );
}

class _UpdateDialog extends StatefulWidget {
  final ReleaseInfo release;
  final String currentVersion;

  const _UpdateDialog({
    required this.release,
    required this.currentVersion,
  });

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _downloading = false;
  double _progress = 0;
  String? _error;

  Future<void> _downloadAndInstall() async {
    final url = widget.release.apkUrl;
    if (url == null || url.isEmpty) {
      setState(() => _error = 'No APK asset found in this release.');
      return;
    }

    setState(() {
      _downloading = true;
      _progress = 0;
      _error = null;
    });

    try {
      final client = http.Client();
      try {
        final req = http.Request('GET', Uri.parse(url));
        final streamed = await client.send(req);
        if (streamed.statusCode != 200) {
          throw Exception('Download failed (${streamed.statusCode})');
        }
        final total = streamed.contentLength ?? 0;
        final file = File('${Directory.systemTemp.path}/remote-coder-update.apk');
        final sink = file.openWrite();
        var received = 0;

        await for (final chunk in streamed.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0 && mounted) {
            setState(() => _progress = received / total);
          }
        }
        await sink.close();

        await _channel.invokeMethod('installApk', {'path': file.path});
        if (mounted) Navigator.of(context).pop();
      } finally {
        client.close();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _downloading = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Update v${widget.release.version}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Current: v${widget.currentVersion} → New: v${widget.release.version}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (widget.release.notes.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 160),
              child: SingleChildScrollView(
                child: Text(
                  widget.release.notes.trim(),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ),
          ],
          if (_downloading) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(value: _progress > 0 ? _progress : null),
            const SizedBox(height: 6),
            Text(
              _progress > 0
                  ? 'Downloading ${(100 * _progress).toStringAsFixed(0)}%...'
                  : 'Downloading...',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
      actions: [
        if (!_downloading)
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Later'),
          ),
        FilledButton(
          onPressed: _downloading ? null : _downloadAndInstall,
          child: Text(_downloading ? 'Downloading...' : 'Download & Install'),
        ),
      ],
    );
  }
}
