import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:remote_coder/core/config.dart';
import 'package:remote_coder/core/session_bundle.dart';
import 'package:remote_coder/core/zip_filter.dart';

void main() {
  group('session_bundle', () {
    test('encodes and decodes gzipped session preserving files, progress, and tuning', () {
      final projectResult = processZipEntries([
        RawZipEntry(path: 'demo/app.py', bytes: utf8.encode('print("ok")\n')),
        RawZipEntry(path: 'demo/README.md', bytes: utf8.encode('# Readme\n')),
      ]);
      const progress = AutomationProgress(
        completedPaths: {'README.md'},
        fileOffsets: {'app.py': 6},
        elapsedActiveSec: 95,
      );
      const sourceCfg = AppConfig(
        typingMinWpm: 45,
        typingMaxWpm: 65,
        navSpeedWpm: 28,
        healIntervalSec: 4,
        spoofedName: 'SourceKeyboard',
        wsUrl: 'ws://192.168.1.99:7337/ws',
      );

      final bytes = encodeSessionBundle(
        projectLabel: 'demo-repo',
        projectResult: projectResult,
        progress: progress,
        config: sourceCfg,
      );
      final decoded = decodeSessionBundle(bytes);

      expect(decoded.label, 'demo-repo');
      expect(decoded.projectResult.files.length, 2);
      expect(decoded.progress.completedPaths, {'README.md'});
      expect(decoded.progress.fileOffsets['app.py'], 6);
      expect(decoded.progress.elapsedActiveSec, 95);

      const targetDeviceCfg = AppConfig(
        spoofedName: 'TargetPhoneKey',
        wsUrl: 'ws://10.0.0.5:7337/ws',
      );
      final merged = mergeAutomationSettings(
        targetDeviceCfg,
        decoded.automationSettings,
      );
      expect(merged.typingMinWpm, 45);
      expect(merged.typingMaxWpm, 65);
      expect(merged.navSpeedWpm, 28);
      expect(merged.healIntervalSec, 4);
      // Local device pairings stay untouched.
      expect(merged.spoofedName, 'TargetPhoneKey');
      expect(merged.wsUrl, 'ws://10.0.0.5:7337/ws');
    });

    test('rejects invalid or foreign session payloads cleanly', () {
      expect(
        () => decodeSessionBundle(utf8.encode('{"format":"unknown"}')),
        throwsFormatException,
      );
    });
  });
}

