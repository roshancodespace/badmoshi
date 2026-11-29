import 'ai_models.dart';
import 'keymap.dart';

enum KeySizeOption { compact, comfortable, large }

class HumanizePreset {
  final String name;
  final int typingMinWpm;
  final int typingMaxWpm;
  final double mistakeRatePct;
  final int burstinessPct;
  final int thinkingPausePct;
  final bool warmupSlowdown;
  final bool casualBreaksEnabled;
  final int casualBreakIntervalMin;
  final int casualBreakMinSec;
  final int casualBreakMaxSec;
  final bool deepBreaksEnabled;
  final int deepBreakIntervalMin;
  final int deepBreakMinSec;
  final int deepBreakMaxSec;
  final int breakJitterPct;

  const HumanizePreset({
    required this.name,
    required this.typingMinWpm,
    required this.typingMaxWpm,
    required this.mistakeRatePct,
    required this.burstinessPct,
    required this.thinkingPausePct,
    required this.warmupSlowdown,
    required this.casualBreaksEnabled,
    required this.casualBreakIntervalMin,
    required this.casualBreakMinSec,
    required this.casualBreakMaxSec,
    required this.deepBreaksEnabled,
    required this.deepBreakIntervalMin,
    required this.deepBreakMinSec,
    required this.deepBreakMaxSec,
    required this.breakJitterPct,
  });
}

const List<HumanizePreset> humanizePresets = [
  HumanizePreset(
    name: 'Chill',
    typingMinWpm: 18,
    typingMaxWpm: 28,
    mistakeRatePct: 1.5,
    burstinessPct: 24,
    thinkingPausePct: 45,
    warmupSlowdown: true,
    casualBreaksEnabled: true,
    casualBreakIntervalMin: 8,
    casualBreakMinSec: 60,
    casualBreakMaxSec: 150,
    deepBreaksEnabled: false,
    deepBreakIntervalMin: 40,
    deepBreakMinSec: 300,
    deepBreakMaxSec: 600,
    breakJitterPct: 30,
  ),
  HumanizePreset(
    name: 'Balanced',
    typingMinWpm: 22,
    typingMaxWpm: 34,
    mistakeRatePct: 1.0,
    burstinessPct: 18,
    thinkingPausePct: 35,
    warmupSlowdown: true,
    casualBreaksEnabled: true,
    casualBreakIntervalMin: 10,
    casualBreakMinSec: 60,
    casualBreakMaxSec: 120,
    deepBreaksEnabled: false,
    deepBreakIntervalMin: 40,
    deepBreakMinSec: 300,
    deepBreakMaxSec: 600,
    breakJitterPct: 25,
  ),
  HumanizePreset(
    name: 'Focused',
    typingMinWpm: 42,
    typingMaxWpm: 58,
    mistakeRatePct: 0.5,
    burstinessPct: 15,
    thinkingPausePct: 20,
    warmupSlowdown: true,
    casualBreaksEnabled: true,
    casualBreakIntervalMin: 16,
    casualBreakMinSec: 45,
    casualBreakMaxSec: 90,
    deepBreaksEnabled: true,
    deepBreakIntervalMin: 45,
    deepBreakMinSec: 300,
    deepBreakMaxSec: 480,
    breakJitterPct: 25,
  ),
  HumanizePreset(
    name: 'Speed',
    typingMinWpm: 75,
    typingMaxWpm: 105,
    mistakeRatePct: 0.2,
    burstinessPct: 10,
    thinkingPausePct: 5,
    warmupSlowdown: false,
    casualBreaksEnabled: false,
    casualBreakIntervalMin: 15,
    casualBreakMinSec: 60,
    casualBreakMaxSec: 120,
    deepBreaksEnabled: false,
    deepBreakIntervalMin: 45,
    deepBreakMinSec: 300,
    deepBreakMaxSec: 600,
    breakJitterPct: 0,
  ),
];

class AppConfig {
  final bool humanizeEnabled;
  final int typingMinWpm;
  final int typingMaxWpm;
  final int burstinessPct;
  final double mistakeRatePct;
  final int thinkingPausePct;
  final bool warmupSlowdown;
  final bool casualBreaksEnabled;
  final int casualBreakIntervalMin;
  final int casualBreakMinSec;
  final int casualBreakMaxSec;
  final bool deepBreaksEnabled;
  final int deepBreakIntervalMin;
  final int deepBreakMinSec;
  final int deepBreakMaxSec;
  final int breakJitterPct;
  final int sessionLimitMinutes; // 0 = off
  final int navSpeedWpm;
  final bool selfHealEnabled;
  final int healIntervalSec;
  final int healSpeedWpm;
  final bool interleaveFiles;

  final HostOs hostOs;
  final String spoofedName;
  final bool autoConnectBt;
  final String? lastBtAddress;
  final String wsUrl;
  final bool autoReconnectWs;

  final bool darkTheme;
  final bool amoledBlack;
  final int seedColorValue;
  final bool hapticsEnabled;
  final bool shiftedHints;
  final bool notifySoundEnabled;
  final KeySizeOption keySize;
  final AiProvider aiProvider;
  final String geminiApiKeys;
  final String groqApiKeys;
  final String geminiModel;
  final String groqModel;
  final bool autoExtendQueue;
  final bool falseStartsEnabled;

  const AppConfig({
    this.humanizeEnabled = true,
    this.typingMinWpm = 22,
    this.typingMaxWpm = 34,
    this.burstinessPct = 18,
    this.mistakeRatePct = 1.0,
    this.thinkingPausePct = 35,
    this.warmupSlowdown = true,
    this.casualBreaksEnabled = true,
    this.casualBreakIntervalMin = 10,
    this.casualBreakMinSec = 60,
    this.casualBreakMaxSec = 120,
    this.deepBreaksEnabled = false,
    this.deepBreakIntervalMin = 40,
    this.deepBreakMinSec = 300,
    this.deepBreakMaxSec = 600,
    this.breakJitterPct = 25,
    this.sessionLimitMinutes = 0,
    this.navSpeedWpm = 32,
    this.selfHealEnabled = true,
    this.healIntervalSec = 3,
    this.healSpeedWpm = 36,
    this.interleaveFiles = false,
    this.hostOs = HostOs.windowsLinux,
    this.spoofedName = 'Koder',
    this.autoConnectBt = true,
    this.lastBtAddress,
    this.wsUrl = '',
    this.autoReconnectWs = true,
    this.darkTheme = true,
    this.amoledBlack = false,
    this.seedColorValue = 0xFF5B449C,
    this.hapticsEnabled = true,
    this.shiftedHints = true,
    this.notifySoundEnabled = true,
    this.keySize = KeySizeOption.comfortable,
    this.aiProvider = AiProvider.gemini,
    this.geminiApiKeys = '',
    this.groqApiKeys = '',
    this.geminiModel = 'gemini-3.5-flash-lite',
    this.groqModel = 'llama-3.3-70b-versatile',
    this.autoExtendQueue = false,
    this.falseStartsEnabled = false,
  });

  String? matchingPresetName() {
    if (!humanizeEnabled) return null;
    for (final p in humanizePresets) {
      if (typingMinWpm == p.typingMinWpm &&
          typingMaxWpm == p.typingMaxWpm &&
          (mistakeRatePct - p.mistakeRatePct).abs() < 0.05 &&
          burstinessPct == p.burstinessPct &&
          thinkingPausePct == p.thinkingPausePct &&
          warmupSlowdown == p.warmupSlowdown &&
          casualBreaksEnabled == p.casualBreaksEnabled &&
          deepBreaksEnabled == p.deepBreaksEnabled &&
          breakJitterPct == p.breakJitterPct) {
        return p.name;
      }
    }
    return null;
  }

  AppConfig applyPreset(HumanizePreset p) => copyWith(
        humanizeEnabled: true,
        typingMinWpm: p.typingMinWpm,
        typingMaxWpm: p.typingMaxWpm,
        mistakeRatePct: p.mistakeRatePct,
        burstinessPct: p.burstinessPct,
        thinkingPausePct: p.thinkingPausePct,
        warmupSlowdown: p.warmupSlowdown,
        casualBreaksEnabled: p.casualBreaksEnabled,
        casualBreakIntervalMin: p.casualBreakIntervalMin,
        casualBreakMinSec: p.casualBreakMinSec,
        casualBreakMaxSec: p.casualBreakMaxSec,
        deepBreaksEnabled: p.deepBreaksEnabled,
        deepBreakIntervalMin: p.deepBreakIntervalMin,
        deepBreakMinSec: p.deepBreakMinSec,
        deepBreakMaxSec: p.deepBreakMaxSec,
        breakJitterPct: p.breakJitterPct,
      );

  AppConfig copyWith({
    bool? humanizeEnabled,
    int? typingMinWpm,
    int? typingMaxWpm,
    int? burstinessPct,
    double? mistakeRatePct,
    int? thinkingPausePct,
    bool? warmupSlowdown,
    bool? casualBreaksEnabled,
    int? casualBreakIntervalMin,
    int? casualBreakMinSec,
    int? casualBreakMaxSec,
    bool? deepBreaksEnabled,
    int? deepBreakIntervalMin,
    int? deepBreakMinSec,
    int? deepBreakMaxSec,
    int? breakJitterPct,
    int? sessionLimitMinutes,
    int? navSpeedWpm,
    bool? selfHealEnabled,
    int? healIntervalSec,
    int? healSpeedWpm,
    bool? interleaveFiles,
    HostOs? hostOs,
    String? spoofedName,
    bool? autoConnectBt,
    String? lastBtAddress,
    bool clearLastBtAddress = false,
    String? wsUrl,
    bool? autoReconnectWs,
    bool? darkTheme,
    bool? amoledBlack,
    int? seedColorValue,
    bool? hapticsEnabled,
    bool? shiftedHints,
    bool? notifySoundEnabled,
    KeySizeOption? keySize,
    AiProvider? aiProvider,
    String? geminiApiKeys,
    String? groqApiKeys,
    String? geminiModel,
    String? groqModel,
    bool? autoExtendQueue,
    bool? falseStartsEnabled,
  }) {
    return AppConfig(
      humanizeEnabled: humanizeEnabled ?? this.humanizeEnabled,
      typingMinWpm: typingMinWpm ?? this.typingMinWpm,
      typingMaxWpm: typingMaxWpm ?? this.typingMaxWpm,
      burstinessPct: burstinessPct ?? this.burstinessPct,
      mistakeRatePct: mistakeRatePct ?? this.mistakeRatePct,
      thinkingPausePct: thinkingPausePct ?? this.thinkingPausePct,
      warmupSlowdown: warmupSlowdown ?? this.warmupSlowdown,
      casualBreaksEnabled: casualBreaksEnabled ?? this.casualBreaksEnabled,
      casualBreakIntervalMin:
          casualBreakIntervalMin ?? this.casualBreakIntervalMin,
      casualBreakMinSec: casualBreakMinSec ?? this.casualBreakMinSec,
      casualBreakMaxSec: casualBreakMaxSec ?? this.casualBreakMaxSec,
      deepBreaksEnabled: deepBreaksEnabled ?? this.deepBreaksEnabled,
      deepBreakIntervalMin: deepBreakIntervalMin ?? this.deepBreakIntervalMin,
      deepBreakMinSec: deepBreakMinSec ?? this.deepBreakMinSec,
      deepBreakMaxSec: deepBreakMaxSec ?? this.deepBreakMaxSec,
      breakJitterPct: breakJitterPct ?? this.breakJitterPct,
      sessionLimitMinutes: sessionLimitMinutes ?? this.sessionLimitMinutes,
      navSpeedWpm: navSpeedWpm ?? this.navSpeedWpm,
      selfHealEnabled: selfHealEnabled ?? this.selfHealEnabled,
      healIntervalSec: healIntervalSec ?? this.healIntervalSec,
      healSpeedWpm: healSpeedWpm ?? this.healSpeedWpm,
      interleaveFiles: interleaveFiles ?? this.interleaveFiles,
      hostOs: hostOs ?? this.hostOs,
      spoofedName: spoofedName ?? this.spoofedName,
      autoConnectBt: autoConnectBt ?? this.autoConnectBt,
      lastBtAddress:
          clearLastBtAddress ? null : (lastBtAddress ?? this.lastBtAddress),
      wsUrl: wsUrl ?? this.wsUrl,
      autoReconnectWs: autoReconnectWs ?? this.autoReconnectWs,
      darkTheme: darkTheme ?? this.darkTheme,
      amoledBlack: amoledBlack ?? this.amoledBlack,
      seedColorValue: seedColorValue ?? this.seedColorValue,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      shiftedHints: shiftedHints ?? this.shiftedHints,
      notifySoundEnabled: notifySoundEnabled ?? this.notifySoundEnabled,
      keySize: keySize ?? this.keySize,
      aiProvider: aiProvider ?? this.aiProvider,
      geminiApiKeys: geminiApiKeys ?? this.geminiApiKeys,
      groqApiKeys: groqApiKeys ?? this.groqApiKeys,
      geminiModel: geminiModel ?? this.geminiModel,
      groqModel: groqModel ?? this.groqModel,
      autoExtendQueue: autoExtendQueue ?? this.autoExtendQueue,
      falseStartsEnabled: falseStartsEnabled ?? this.falseStartsEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'humanizeEnabled': humanizeEnabled,
        'typingMinWpm': typingMinWpm,
        'typingMaxWpm': typingMaxWpm,
        'burstinessPct': burstinessPct,
        'mistakeRatePct': mistakeRatePct,
        'thinkingPausePct': thinkingPausePct,
        'warmupSlowdown': warmupSlowdown,
        'casualBreaksEnabled': casualBreaksEnabled,
        'casualBreakIntervalMin': casualBreakIntervalMin,
        'casualBreakMinSec': casualBreakMinSec,
        'casualBreakMaxSec': casualBreakMaxSec,
        'deepBreaksEnabled': deepBreaksEnabled,
        'deepBreakIntervalMin': deepBreakIntervalMin,
        'deepBreakMinSec': deepBreakMinSec,
        'deepBreakMaxSec': deepBreakMaxSec,
        'breakJitterPct': breakJitterPct,
        'sessionLimitMinutes': sessionLimitMinutes,
        'navSpeedWpm': navSpeedWpm,
        'selfHealEnabled': selfHealEnabled,
        'healIntervalSec': healIntervalSec,
        'healSpeedWpm': healSpeedWpm,
        'interleaveFiles': interleaveFiles,
        'hostOs': hostOs.name,
        'spoofedName': spoofedName,
        'autoConnectBt': autoConnectBt,
        'lastBtAddress': lastBtAddress,
        'wsUrl': wsUrl,
        'autoReconnectWs': autoReconnectWs,
        'darkTheme': darkTheme,
        'amoledBlack': amoledBlack,
        'seedColorValue': seedColorValue,
        'hapticsEnabled': hapticsEnabled,
        'shiftedHints': shiftedHints,
        'notifySoundEnabled': notifySoundEnabled,
        'keySize': keySize.name,
        'aiProvider': aiProvider.name,
        'geminiApiKeys': geminiApiKeys,
        'groqApiKeys': groqApiKeys,
        'geminiModel': geminiModel,
        'groqModel': groqModel,
        'autoExtendQueue': autoExtendQueue,
        'falseStartsEnabled': falseStartsEnabled,
      };

  static AppConfig fromJson(Map<String, dynamic> json) {
    return AppConfig(
      humanizeEnabled: json['humanizeEnabled'] as bool? ?? true,
      typingMinWpm: json['typingMinWpm'] as int? ?? 22,
      typingMaxWpm: json['typingMaxWpm'] as int? ?? 34,
      burstinessPct: json['burstinessPct'] as int? ?? 18,
      mistakeRatePct: (json['mistakeRatePct'] as num?)?.toDouble() ?? 1.0,
      thinkingPausePct: json['thinkingPausePct'] as int? ?? 35,
      warmupSlowdown: json['warmupSlowdown'] as bool? ?? true,
      casualBreaksEnabled: json['casualBreaksEnabled'] as bool? ?? true,
      casualBreakIntervalMin: json['casualBreakIntervalMin'] as int? ?? 10,
      casualBreakMinSec: json['casualBreakMinSec'] as int? ?? 60,
      casualBreakMaxSec: json['casualBreakMaxSec'] as int? ?? 120,
      deepBreaksEnabled: json['deepBreaksEnabled'] as bool? ?? false,
      deepBreakIntervalMin: json['deepBreakIntervalMin'] as int? ?? 40,
      deepBreakMinSec: json['deepBreakMinSec'] as int? ?? 300,
      deepBreakMaxSec: json['deepBreakMaxSec'] as int? ?? 600,
      breakJitterPct: json['breakJitterPct'] as int? ?? 25,
      sessionLimitMinutes: json['sessionLimitMinutes'] as int? ?? 0,
      navSpeedWpm: json['navSpeedWpm'] as int? ?? 32,
      selfHealEnabled: json['selfHealEnabled'] as bool? ?? true,
      healIntervalSec: json['healIntervalSec'] as int? ?? 3,
      healSpeedWpm: json['healSpeedWpm'] as int? ?? 36,
      interleaveFiles: json['interleaveFiles'] as bool? ?? false,
      hostOs: HostOs.values.firstWhere(
        (e) => e.name == json['hostOs'],
        orElse: () => HostOs.windowsLinux,
      ),
      spoofedName: json['spoofedName'] as String? ?? 'Koder',
      autoConnectBt: json['autoConnectBt'] as bool? ?? true,
      lastBtAddress: json['lastBtAddress'] as String?,
      wsUrl: json['wsUrl'] as String? ?? '',
      autoReconnectWs: json['autoReconnectWs'] as bool? ?? true,
      darkTheme: json['darkTheme'] as bool? ?? true,
      amoledBlack: json['amoledBlack'] as bool? ?? false,
      seedColorValue: json['seedColorValue'] as int? ?? 0xFF5B449C,
      hapticsEnabled: json['hapticsEnabled'] as bool? ?? true,
      shiftedHints: json['shiftedHints'] as bool? ?? true,
      notifySoundEnabled: json['notifySoundEnabled'] as bool? ?? true,
      keySize: KeySizeOption.values.firstWhere(
        (e) => e.name == json['keySize'],
        orElse: () => KeySizeOption.comfortable,
      ),
      aiProvider: AiProvider.values.firstWhere(
        (e) => e.name == json['aiProvider'],
        orElse: () => AiProvider.gemini,
      ),
      geminiApiKeys: json['geminiApiKeys'] as String? ?? '',
      groqApiKeys: json['groqApiKeys'] as String? ?? '',
      geminiModel: normalizeGeminiModel(
        json['geminiModel'] as String? ?? 'gemini-3.5-flash-lite',
      ),
      groqModel: normalizeGroqModel(
        json['groqModel'] as String? ?? 'llama-3.3-70b-versatile',
      ),
      autoExtendQueue: json['autoExtendQueue'] as bool? ?? false,
      falseStartsEnabled: json['falseStartsEnabled'] as bool? ?? false,
    );
  }
}
