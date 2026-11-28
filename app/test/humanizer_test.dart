import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:remote_coder/core/config.dart';
import 'package:remote_coder/core/humanizer.dart';

void main() {
  group('Humanizer & AppConfig', () {
    test('config round-trips JSON cleanly', () {
      const cfg = AppConfig(
        typingMinWpm: 30,
        typingMaxWpm: 50,
        thinkingPausePct: 45,
        warmupSlowdown: false,
        breakJitterPct: 35,
        notifySoundEnabled: false,
        navSpeedWpm: 25,
        selfHealEnabled: false,
        healIntervalSec: 5,
        healSpeedWpm: 45,
        deepBreaksEnabled: true,
        sessionLimitMinutes: 60,
        spoofedName: 'Logitech K380',
      );
      final restored = AppConfig.fromJson(cfg.toJson());
      expect(restored.typingMinWpm, 30);
      expect(restored.typingMaxWpm, 50);
      expect(restored.thinkingPausePct, 45);
      expect(restored.warmupSlowdown, isFalse);
      expect(restored.breakJitterPct, 35);
      expect(restored.notifySoundEnabled, isFalse);
      expect(restored.navSpeedWpm, 25);
      expect(restored.selfHealEnabled, isFalse);
      expect(restored.healIntervalSec, 5);
      expect(restored.healSpeedWpm, 45);
      expect(restored.deepBreaksEnabled, isTrue);
      expect(restored.sessionLimitMinutes, 60);
      expect(restored.spoofedName, 'Logitech K380');
    });

    test('presets apply and match cleanly', () {
      const base = AppConfig();
      expect(base.matchingPresetName(), 'Balanced');

      final chill = base.applyPreset(humanizePresets.first);
      expect(chill.matchingPresetName(), 'Chill');
      expect(chill.typingMinWpm, 18);

      final custom = chill.copyWith(typingMinWpm: 19);
      expect(custom.matchingPresetName(), isNull);
    });

    test('casual break triggers at line boundary after interval', () {
      final h = Humanizer(Random(42));
      const cfg = AppConfig(
        casualBreaksEnabled: true,
        casualBreakIntervalMin: 1,
        casualBreakMinSec: 60,
        casualBreakMaxSec: 120,
        breakJitterPct: 0,
      );
      h.recordActiveTime(60 * 1000);
      expect(h.checkBreakDue(cfg, atLineBoundary: false), isNull);

      final plan = h.checkBreakDue(cfg, atLineBoundary: true);
      expect(plan?.kind, BreakKind.casual);
      expect(plan!.durationSeconds, inInclusiveRange(60, 120));
    });

    test('deep break takes priority and resets casual timer', () {
      final h = Humanizer(Random(7));
      const cfg = AppConfig(
        casualBreaksEnabled: true,
        casualBreakIntervalMin: 1,
        deepBreaksEnabled: true,
        deepBreakIntervalMin: 2,
        deepBreakMinSec: 300,
        deepBreakMaxSec: 600,
        breakJitterPct: 0,
      );
      h.recordActiveTime(120 * 1000);
      final plan = h.checkBreakDue(cfg, atLineBoundary: true);
      expect(plan?.kind, BreakKind.deep);
      expect(plan!.durationSeconds, inInclusiveRange(300, 600));
      expect(h.msSinceCasualBreak, 0);
    });

    test('irregular break jitter schedules breaks within expected bounds', () {
      final h = Humanizer(Random(99));
      const cfg = AppConfig(
        casualBreaksEnabled: true,
        casualBreakIntervalMin: 10,
        casualBreakMinSec: 60,
        casualBreakMaxSec: 60,
        breakJitterPct: 40,
      );
      // Max possible jittered threshold is 14 minutes; checkBreakDue must fire by then.
      var triggered = false;
      for (var m = 1; m <= 15; m++) {
        h.recordActiveTime(60 * 1000);
        if (h.checkBreakDue(cfg, atLineBoundary: true) != null) {
          triggered = true;
          break;
        }
      }
      expect(triggered, isTrue);
    });

    test('session limit excludes break time because only active time is recorded', () {
      final h = Humanizer(Random(1));
      const cfg = AppConfig(sessionLimitMinutes: 1);
      h.recordActiveTime(59 * 1000);
      expect(h.isSessionLimitReached(cfg), isFalse);
      h.recordActiveTime(1000);
      expect(h.isSessionLimitReached(cfg), isTrue);
    });
  });
}
