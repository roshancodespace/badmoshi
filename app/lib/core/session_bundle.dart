import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'config.dart';
import 'zip_filter.dart';

class DecodedSessionBundle {
  final String label;
  final ZipImportResult projectResult;
  final AutomationProgress progress;
  final Map<String, dynamic> automationSettings;

  const DecodedSessionBundle({
    required this.label,
    required this.projectResult,
    required this.progress,
    required this.automationSettings,
  });
}

Map<String, dynamic> extractAutomationSettings(AppConfig cfg) => {
      'humanizeEnabled': cfg.humanizeEnabled,
      'typingMinWpm': cfg.typingMinWpm,
      'typingMaxWpm': cfg.typingMaxWpm,
      'burstinessPct': cfg.burstinessPct,
      'mistakeRatePct': cfg.mistakeRatePct,
      'casualBreaksEnabled': cfg.casualBreaksEnabled,
      'casualBreakIntervalMin': cfg.casualBreakIntervalMin,
      'casualBreakMinSec': cfg.casualBreakMinSec,
      'casualBreakMaxSec': cfg.casualBreakMaxSec,
      'deepBreaksEnabled': cfg.deepBreaksEnabled,
      'deepBreakIntervalMin': cfg.deepBreakIntervalMin,
      'deepBreakMinSec': cfg.deepBreakMinSec,
      'deepBreakMaxSec': cfg.deepBreakMaxSec,
      'sessionLimitMinutes': cfg.sessionLimitMinutes,
      'navSpeedWpm': cfg.navSpeedWpm,
      'selfHealEnabled': cfg.selfHealEnabled,
      'healIntervalSec': cfg.healIntervalSec,
      'healSpeedWpm': cfg.healSpeedWpm,
    };

AppConfig mergeAutomationSettings(
  AppConfig current,
  Map<String, dynamic> imported,
) {
  return current.copyWith(
    humanizeEnabled:
        imported['humanizeEnabled'] as bool? ?? current.humanizeEnabled,
    typingMinWpm: imported['typingMinWpm'] as int? ?? current.typingMinWpm,
    typingMaxWpm: imported['typingMaxWpm'] as int? ?? current.typingMaxWpm,
    burstinessPct: imported['burstinessPct'] as int? ?? current.burstinessPct,
    mistakeRatePct: (imported['mistakeRatePct'] as num?)?.toDouble() ??
        current.mistakeRatePct,
    casualBreaksEnabled: imported['casualBreaksEnabled'] as bool? ??
        current.casualBreaksEnabled,
    casualBreakIntervalMin: imported['casualBreakIntervalMin'] as int? ??
        current.casualBreakIntervalMin,
    casualBreakMinSec:
        imported['casualBreakMinSec'] as int? ?? current.casualBreakMinSec,
    casualBreakMaxSec:
        imported['casualBreakMaxSec'] as int? ?? current.casualBreakMaxSec,
    deepBreaksEnabled:
        imported['deepBreaksEnabled'] as bool? ?? current.deepBreaksEnabled,
    deepBreakIntervalMin: imported['deepBreakIntervalMin'] as int? ??
        current.deepBreakIntervalMin,
    deepBreakMinSec:
        imported['deepBreakMinSec'] as int? ?? current.deepBreakMinSec,
    deepBreakMaxSec:
        imported['deepBreakMaxSec'] as int? ?? current.deepBreakMaxSec,
    sessionLimitMinutes:
        imported['sessionLimitMinutes'] as int? ?? current.sessionLimitMinutes,
    navSpeedWpm: imported['navSpeedWpm'] as int? ?? current.navSpeedWpm,
    selfHealEnabled:
        imported['selfHealEnabled'] as bool? ?? current.selfHealEnabled,
    healIntervalSec:
        imported['healIntervalSec'] as int? ?? current.healIntervalSec,
    healSpeedWpm: imported['healSpeedWpm'] as int? ?? current.healSpeedWpm,
  );
}

Uint8List encodeSessionBundle({
  required String projectLabel,
  required ZipImportResult projectResult,
  required AutomationProgress progress,
  required AppConfig config,
}) {
  final payload = {
    'format': 'remote_coder_session_v1',
    'exportedAt': DateTime.now().toUtc().toIso8601String(),
    'project': {
      'label': projectLabel,
      'skippedBinaryCount': projectResult.skippedBinaryCount,
      'excludedByDefaultCount': projectResult.excludedByDefaultCount,
      'files': projectResult.files.map((f) => f.toJson()).toList(),
    },
    'progress': progress.toJson(),
    'settings': extractAutomationSettings(config),
  };
  final rawUtf8 = utf8.encode(jsonEncode(payload));
  return Uint8List.fromList(gzip.encode(rawUtf8));
}

DecodedSessionBundle decodeSessionBundle(List<int> rawBytes) {
  List<int> jsonBytes = rawBytes;
  if (rawBytes.length >= 2 && rawBytes[0] == 0x1f && rawBytes[1] == 0x8b) {
    jsonBytes = gzip.decode(rawBytes);
  }
  final decoded = jsonDecode(utf8.decode(jsonBytes));
  if (decoded is! Map<String, dynamic> ||
      decoded['format'] != 'remote_coder_session_v1') {
    throw const FormatException('Not a valid Remote Coder session file');
  }
  final rawProj = decoded['project'];
  if (rawProj is! Map<String, dynamic>) {
    throw const FormatException('Session file has no project data');
  }

  final label = rawProj['label'] as String? ?? 'Imported session';
  final rawFiles = rawProj['files'] as List<dynamic>? ?? const [];
  final files = rawFiles
      .whereType<Map<String, dynamic>>()
      .map(ProjectFile.fromJson)
      .where((f) => f.path.isNotEmpty)
      .toList();

  final rawProg = decoded['progress'] as Map<String, dynamic>? ?? const {};
  final rawSettings = decoded['settings'] as Map<String, dynamic>? ?? const {};

  return DecodedSessionBundle(
    label: label,
    projectResult: ZipImportResult(
      files: files,
      skippedBinaryCount: rawProj['skippedBinaryCount'] as int? ?? 0,
      excludedByDefaultCount: rawProj['excludedByDefaultCount'] as int? ?? 0,
    ),
    progress: AutomationProgress.fromJson(rawProg),
    automationSettings: rawSettings,
  );
}

