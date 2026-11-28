import 'dart:math';
import 'config.dart';
import 'keymap.dart';

enum BreakKind { casual, deep }

class BreakPlan {
  final BreakKind kind;
  final int durationSeconds;

  const BreakPlan(this.kind, this.durationSeconds);
}

class Humanizer {
  final Random _rng;
  int _burstRemaining = 0;
  bool _inBurst = false;
  int _fileCharsTyped = 0;

  int activeTypingMs = 0;
  int msSinceCasualBreak = 0;
  int msSinceDeepBreak = 0;
  int? _nextCasualThresholdMs;
  int? _nextDeepThresholdMs;

  Humanizer([Random? rng]) : _rng = rng ?? Random();

  void resetFileWarmup() {
    _fileCharsTyped = 0;
  }

  bool isSessionLimitReached(AppConfig cfg) {
    if (cfg.sessionLimitMinutes <= 0) return false;
    return activeTypingMs >= cfg.sessionLimitMinutes * 60 * 1000;
  }

  int nextDelayMs(AppConfig cfg, String ch) {
    if (!cfg.humanizeEnabled) {
      return 35;
    }

    _fileCharsTyped++;
    final minWpm = cfg.typingMinWpm.clamp(10, 140);
    final maxWpm = cfg.typingMaxWpm.clamp(minWpm, 160);
    final wpm = minWpm == maxWpm
        ? minWpm.toDouble()
        : minWpm + _rng.nextDouble() * (maxWpm - minWpm);
    // Standard 5 chars per word.
    var baseMs = (60000.0 / (wpm * 5.0));

    if (cfg.warmupSlowdown && _fileCharsTyped <= 24) {
      final progress = _fileCharsTyped / 24.0;
      baseMs *= 1.28 - (0.28 * progress);
    }

    if (_burstRemaining <= 0) {
      final burstProb = cfg.burstinessPct.clamp(0, 100) / 100.0;
      _inBurst = _rng.nextDouble() < burstProb;
      _burstRemaining = _inBurst ? 4 + _rng.nextInt(10) : 3 + _rng.nextInt(5);
      if (!_inBurst && burstProb > 0.05) {
        return (baseMs * (1.4 + _rng.nextDouble() * 1.2)).round().clamp(30, 1200);
      }
    }
    _burstRemaining--;

    var delay = _inBurst
        ? baseMs * (0.55 + _rng.nextDouble() * 0.25)
        : baseMs * (0.85 + _rng.nextDouble() * 0.45);

    if (ch == '\n') {
      delay += 120 + _rng.nextInt(260);
    } else if (ch == ' ' && _rng.nextDouble() < 0.15) {
      delay += 60 + _rng.nextInt(140);
    } else if (cfg.thinkingPausePct > 0 &&
        (ch == '{' || ch == ';' || ch == '=' || ch == ':' || ch == '(') &&
        _rng.nextDouble() * 100.0 < cfg.thinkingPausePct) {
      delay += 140 + _rng.nextInt(280);
    }

    return delay.round().clamp(18, 2500);
  }

  String? maybeTypoChar(AppConfig cfg, String ch) {
    if (!cfg.humanizeEnabled || cfg.mistakeRatePct <= 0) return null;
    if (ch == '\n' || ch == '\t' || ch == ' ') return null;
    if (_rng.nextDouble() * 100.0 >= cfg.mistakeRatePct) return null;
    return adjacentTypoChar(ch, _rng.nextInt(100));
  }

  int typoReactionPauseMs() => 140 + _rng.nextInt(180);
  int postBackspacePauseMs() => 80 + _rng.nextInt(110);

  int nextNavDelayMs(AppConfig cfg) {
    if (!cfg.humanizeEnabled) return 35;
    final wpm = cfg.navSpeedWpm.clamp(15, 90);
    final baseMs = 60000.0 / (wpm * 5.0);
    return (baseMs * (0.75 + _rng.nextDouble() * 0.6)).round().clamp(55, 420);
  }

  int navThinkPauseMs(AppConfig cfg) =>
      cfg.humanizeEnabled ? 240 + _rng.nextInt(240) : 90;

  int nextHealKeyDelayMs(AppConfig cfg, {bool isNav = false}) {
    if (!cfg.humanizeEnabled) return isNav ? 24 : 30;
    final wpm = cfg.healSpeedWpm.clamp(15, 100);
    final baseMs = 60000.0 / (wpm * 5.0);
    final scale = isNav
        ? (0.45 + _rng.nextDouble() * 0.3)
        : (0.75 + _rng.nextDouble() * 0.5);
    return (baseMs * scale).round().clamp(isNav ? 35 : 50, 380);
  }

  int healReactionPauseMs(AppConfig cfg) =>
      cfg.humanizeEnabled ? 260 + _rng.nextInt(240) : 70;

  void recordActiveTime(int ms) {
    if (ms <= 0) return;
    activeTypingMs += ms;
    msSinceCasualBreak += ms;
    msSinceDeepBreak += ms;
  }

  int _computeThresholdMs(int intervalMin, int jitterPct) {
    final baseMs = intervalMin * 60 * 1000;
    final clampedJitter = jitterPct.clamp(0, 50);
    if (clampedJitter == 0) return baseMs;
    final frac = (clampedJitter / 100.0) * (_rng.nextDouble() * 2.0 - 1.0);
    return (baseMs * (1.0 + frac)).round().clamp(60 * 1000, baseMs * 2);
  }

  BreakPlan? checkBreakDue(AppConfig cfg, {required bool atLineBoundary}) {
    if (!atLineBoundary) return null;

    if (cfg.deepBreaksEnabled) {
      _nextDeepThresholdMs ??=
          _computeThresholdMs(cfg.deepBreakIntervalMin, cfg.breakJitterPct);
      if (msSinceDeepBreak >= _nextDeepThresholdMs!) {
        msSinceDeepBreak = 0;
        msSinceCasualBreak = 0;
        _nextDeepThresholdMs =
            _computeThresholdMs(cfg.deepBreakIntervalMin, cfg.breakJitterPct);
        _nextCasualThresholdMs =
            _computeThresholdMs(cfg.casualBreakIntervalMin, cfg.breakJitterPct);
        final minS = cfg.deepBreakMinSec.clamp(30, 1800);
        final maxS = cfg.deepBreakMaxSec.clamp(minS, 3600);
        final dur = minS == maxS ? minS : minS + _rng.nextInt(maxS - minS + 1);
        return BreakPlan(BreakKind.deep, dur);
      }
    }

    if (cfg.casualBreaksEnabled) {
      _nextCasualThresholdMs ??=
          _computeThresholdMs(cfg.casualBreakIntervalMin, cfg.breakJitterPct);
      if (msSinceCasualBreak >= _nextCasualThresholdMs!) {
        msSinceCasualBreak = 0;
        _nextCasualThresholdMs =
            _computeThresholdMs(cfg.casualBreakIntervalMin, cfg.breakJitterPct);
        final minS = cfg.casualBreakMinSec.clamp(10, 600);
        final maxS = cfg.casualBreakMaxSec.clamp(minS, 900);
        final dur = minS == maxS ? minS : minS + _rng.nextInt(maxS - minS + 1);
        return BreakPlan(BreakKind.casual, dur);
      }
    }

    return null;
  }
}
