import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import '../core/config.dart';
import '../core/editor_mirror.dart';
import '../core/humanizer.dart';
import '../core/keymap.dart';
import '../core/sync_reconciler.dart';
import '../core/zip_filter.dart';
import '../hid/hid_bridge.dart';
import '../ws/ws_client.dart';

enum _FileVisitOutcome { completed, switched, aborted }

enum RunnerPhase {
  idle,
  navigating,
  typing,
  casualBreak,
  deepBreak,
  paused,
  completed,
  stopped,
  error,
}

class AutomationRunner extends ChangeNotifier {
  final HidBridge hid;
  final WsClient ws;
  final EditorMirror mirror;
  final AppConfig Function() getConfig;
  final bool Function() isHidConnected;
  final void Function(AutomationProgress progress)? onProgressChanged;
  final Future<List<ProjectFile>> Function()? onRequestExtendQueue;

  AutomationRunner({
    required this.hid,
    required this.ws,
    required this.mirror,
    required this.getConfig,
    required this.isHidConnected,
    this.onProgressChanged,
    this.onRequestExtendQueue,
  });

  RunnerPhase phase = RunnerPhase.idle;
  String statusText = 'Ready';
  int currentFileIndex = 0;
  int totalFiles = 0;
  String? currentFilePath;
  int currentFileCharsTyped = 0;
  int currentFileTotalChars = 0;
  int totalCharsTyped = 0;
  int totalCharsTarget = 0;
  int elapsedActiveSec = 0;
  int breakRemainingSec = 0;

  bool _stopRequested = false;
  bool _userPaused = false;
  bool _skipFileRequested = false;
  bool _running = false;
  bool _extendingQueue = false;
  List<ProjectFile> _activeFiles = const [];
  Timer? _uiTimer;
  DateTime _lastUiNotify = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastNotifSync = DateTime.fromMillisecondsSinceEpoch(0);

  String _fmtNotifDuration(int secs) {
    if (secs <= 0) return '0s';
    final h = secs ~/ 3600;
    final m = (secs % 3600) ~/ 60;
    final s = secs % 60;
    if (h > 0) return '${h}h ${m}m';
    if (m > 0) return '${m}m ${s.toString().padLeft(2, '0')}s';
    return '${s}s';
  }

  void _syncNotification({bool force = false}) {
    if (!_running) return;
    final now = DateTime.now();
    if (!force && now.difference(_lastNotifSync).inMilliseconds < 2000) return;
    _lastNotifSync = now;

    final pct = totalCharsTarget > 0
        ? (totalCharsTyped * 100 ~/ totalCharsTarget).clamp(0, 100)
        : 0;
    final fileName = currentFilePath == null
        ? 'session'
        : currentFilePath!.split('/').last;
    final filePos = totalFiles > 0
        ? 'File ${currentFileIndex + 1}/$totalFiles'
        : '';
    final wpmStr = liveWpm > 0 ? '$liveWpm WPM' : '';
    final etaStr = estimatedSecondsLeft > 0
        ? 'ETA ${_fmtNotifDuration(estimatedSecondsLeft)}'
        : '';
    final elapsedStr = 'Elapsed ${_fmtNotifDuration(elapsedActiveSec)}';

    final String title = switch (phase) {
      RunnerPhase.paused => 'Paused ($pct%) · $fileName',
      RunnerPhase.casualBreak =>
        'Casual break · ${_fmtNotifDuration(breakRemainingSec)} left ($pct%)',
      RunnerPhase.deepBreak =>
        'Deep break · ${_fmtNotifDuration(breakRemainingSec)} left ($pct%)',
      RunnerPhase.navigating => 'Opening $fileName · $pct%',
      _ => statusText.startsWith('Healing') || statusText.startsWith('Restoring')
          ? 'Healing $fileName · $pct%'
          : 'Typing $pct% · $fileName',
    };

    final parts = [
      if (filePos.isNotEmpty) filePos,
      if (wpmStr.isNotEmpty) wpmStr,
      if (etaStr.isNotEmpty) etaStr,
      elapsedStr,
    ];
    final body = parts.isEmpty ? statusText : parts.join(' · ');

    unawaited(
      hid.updateKeepAlive(
        title: title,
        body: body,
        progress: pct,
        max: 100,
        indeterminate: phase == RunnerPhase.navigating,
      ),
    );
  }

  final Map<String, String> _sanitizedCache = {};
  Set<String> _completedPaths = {};
  Map<String, int> _fileOffsets = {};

  bool get isRunning => _running;
  bool get isPaused => phase == RunnerPhase.paused;

  int get liveWpm {
    if (elapsedActiveSec < 3 || totalCharsTyped == 0) return 0;
    return ((totalCharsTyped / 5.0) / (elapsedActiveSec / 60.0)).round();
  }

  int get estimatedSecondsLeft {
    final wpm = liveWpm > 0
        ? liveWpm
        : ((getConfig().typingMinWpm + getConfig().typingMaxWpm) / 2)
            .round()
            .clamp(15, 120);
    final remainingChars =
        (totalCharsTarget - totalCharsTyped).clamp(0, totalCharsTarget);
    if (remainingChars == 0) return 0;
    return ((remainingChars / 5.0) / wpm * 60).round();
  }

  void _notifyThrottled({bool force = false}) {
    final now = DateTime.now();
    if (force || now.difference(_lastUiNotify).inMilliseconds >= 180) {
      _lastUiNotify = now;
      notifyListeners();
    }
    if (force && _running) {
      _syncNotification();
    }
  }

  void _buildCache(List<ProjectFile> files) {
    _sanitizedCache.clear();
    var targetSum = 0;
    for (final f in files) {
      final clean = sanitizeTextForHid(f.content);
      _sanitizedCache[f.path] = clean;
      targetSum += clean.length;
    }
    totalFiles = files.length;
    totalCharsTarget = targetSum;
  }

  void _recomputeTotalTyped(List<ProjectFile> files) {
    var typed = 0;
    for (final f in files) {
      final len = (_sanitizedCache[f.path] ?? '').length;
      if (_completedPaths.contains(f.path)) {
        typed += len;
      } else {
        typed += (_fileOffsets[f.path] ?? 0).clamp(0, len);
      }
    }
    totalCharsTyped = typed;
  }

  void restoreProgress(AutomationProgress progress, List<ProjectFile> files) {
    _completedPaths = Set<String>.from(progress.completedPaths);
    _fileOffsets = Map<String, int>.from(progress.fileOffsets);
    elapsedActiveSec = progress.elapsedActiveSec;

    _buildCache(files);
    _recomputeTotalTyped(files);

    if (!_running && totalCharsTyped > 0 && phase == RunnerPhase.idle) {
      statusText = '${_completedPaths.length}/$totalFiles completed (saved)';
    }
    _notifyThrottled(force: true);
  }

  void _saveProgress() {
    onProgressChanged?.call(
      AutomationProgress(
        completedPaths: Set<String>.from(_completedPaths),
        fileOffsets: Map<String, int>.from(_fileOffsets),
        elapsedActiveSec: elapsedActiveSec,
      ),
    );
  }

  Future<void> start(
    List<ProjectFile> files, {
    AutomationProgress? initialProgress,
  }) async {
    if (_running || files.isEmpty) return;

    _stopRequested = false;
    _userPaused = false;
    _skipFileRequested = false;
    _extendingQueue = false;
    _running = true;
    _activeFiles = List<ProjectFile>.from(files);

    if (initialProgress != null) {
      _completedPaths = Set<String>.from(initialProgress.completedPaths);
      _fileOffsets = Map<String, int>.from(initialProgress.fileOffsets);
      elapsedActiveSec = initialProgress.elapsedActiveSec;
    }

    _buildCache(_activeFiles);
    final humanizer = Humanizer();
    humanizer.activeTypingMs = elapsedActiveSec * 1000;
    _recomputeTotalTyped(_activeFiles);

    _uiTimer?.cancel();
    _uiTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (phase == RunnerPhase.typing || phase == RunnerPhase.navigating) {
        elapsedActiveSec = (humanizer.activeTypingMs / 1000).round();
      }
      _notifyThrottled(force: true);
    });

    final initPct = totalCharsTarget > 0
        ? (totalCharsTyped * 100 ~/ totalCharsTarget).clamp(0, 100)
        : 0;
    await hid.startKeepAlive(
      title: 'Remote Coder active · $initPct%',
      body: 'Starting ${files.length} files via Bluetooth HID',
      progress: initPct,
      max: 100,
    );

    final rng = Random();
    String? lastVisitedPath;
    try {
      while (!_stopRequested && !humanizer.isSessionLimitReached(getConfig())) {
        final pending = _activeFiles
            .where((f) => !_completedPaths.contains(f.path))
            .toList();
        if (pending.isEmpty) break;

        final cfg = getConfig();
        if (cfg.autoExtendQueue &&
            pending.length <= 1 &&
            onRequestExtendQueue != null &&
            !_extendingQueue) {
          unawaited(_triggerAutoExtend());
        }

        ProjectFile file;
        if (cfg.interleaveFiles && pending.length > 1) {
          final candidates =
              pending.where((f) => f.path != lastVisitedPath).toList();
          file = candidates[rng.nextInt(candidates.length)];
        } else if (lastVisitedPath != null && pending.length > 1) {
          final prevIdx = pending.indexWhere((f) => f.path == lastVisitedPath);
          file = prevIdx >= 0
              ? pending[(prevIdx + 1) % pending.length]
              : pending.first;
        } else {
          file = pending.first;
        }

        _skipFileRequested = false;
        currentFileIndex = _activeFiles.indexOf(file);
        currentFilePath = file.path;
        lastVisitedPath = file.path;

        final maxChars = (cfg.interleaveFiles && pending.length > 1)
            ? 280 + rng.nextInt(520)
            : null;

        final outcome = await _processFile(
          file,
          _activeFiles,
          humanizer,
          maxCharsThisVisit: maxChars,
        );
        if (outcome == _FileVisitOutcome.aborted || _stopRequested) break;
      }

      _saveProgress();

      if (_stopRequested) {
        phase = RunnerPhase.stopped;
        statusText = 'Stopped (progress saved)';
      } else if (humanizer.isSessionLimitReached(getConfig())) {
        phase = RunnerPhase.completed;
        statusText = 'Session time limit reached';
        if (getConfig().notifySoundEnabled) {
          unawaited(hid.playAlertSound());
        }
      } else if (phase != RunnerPhase.error) {
        phase = RunnerPhase.completed;
        statusText = 'Completed $totalFiles files';
        if (getConfig().notifySoundEnabled) {
          unawaited(hid.playAlertSound());
        }
      }
    } catch (e) {
      phase = RunnerPhase.error;
      statusText = e.toString().replaceFirst('Exception: ', '');
      _saveProgress();
      if (getConfig().notifySoundEnabled) {
        unawaited(hid.playAlertSound());
      }
    } finally {
      _running = false;
      _uiTimer?.cancel();
      _uiTimer = null;
      await hid.stopKeepAlive();
      _notifyThrottled(force: true);
    }
  }

  void pause() {
    if (!_running) return;
    _userPaused = true;
    phase = RunnerPhase.paused;
    statusText = 'Paused';
    _saveProgress();
    _notifyThrottled(force: true);
  }

  void resume() {
    if (!_running) return;
    _userPaused = false;
    phase = RunnerPhase.typing;
    statusText = 'Resuming…';
    _notifyThrottled(force: true);
  }

  void stop() {
    if (!_running) return;
    _stopRequested = true;
    _userPaused = false;
    _saveProgress();
    _notifyThrottled(force: true);
  }

  /// Yields the current file at the next clean line boundary and jumps to
  /// another incomplete file, just like a mini-player skip button.
  void skipCurrentFile() {
    if (!_running || totalFiles <= 1) return;
    _skipFileRequested = true;
    statusText = 'Switching file…';
    _notifyThrottled(force: true);
  }

  Future<void> _refreshSnapshot() async {
    if (!ws.isConnected) return;
    try {
      final snap = await ws.call('state.get');
      mirror.applyEvent('state.snapshot', snap);
    } catch (_) {
      // Ignore transient WS errors.
    }
  }

  Future<bool> _waitUntilReady(Humanizer humanizer) async {
    var pollCounter = 0;
    while (!_stopRequested) {
      final cfg = getConfig();
      if (humanizer.isSessionLimitReached(cfg)) {
        return false;
      }
      if (_userPaused) {
        if (phase != RunnerPhase.paused) {
          phase = RunnerPhase.paused;
          statusText = 'Paused';
          _notifyThrottled(force: true);
        }
        await Future<void>.delayed(const Duration(milliseconds: 120));
        continue;
      }
      if (!isHidConnected()) {
        if (phase != RunnerPhase.paused) {
          phase = RunnerPhase.paused;
          statusText = 'Paused — Bluetooth HID disconnected';
          _notifyThrottled(force: true);
        }
        await Future<void>.delayed(const Duration(milliseconds: 250));
        continue;
      }
      if (!ws.isConnected) {
        if (phase != RunnerPhase.paused) {
          phase = RunnerPhase.paused;
          statusText = 'Paused — VS Code disconnected';
          _notifyThrottled(force: true);
        }
        await Future<void>.delayed(const Duration(milliseconds: 250));
        continue;
      }
      if (!mirror.focused) {
        if (phase != RunnerPhase.paused) {
          phase = RunnerPhase.paused;
          statusText = 'Paused — VS Code lost focus';
          _notifyThrottled(force: true);
        }
        if (pollCounter % 4 == 0) {
          await _refreshSnapshot();
        }
        pollCounter++;
        await Future<void>.delayed(const Duration(milliseconds: 200));
        continue;
      }
      if (phase == RunnerPhase.paused) {
        phase = RunnerPhase.typing;
        _notifyThrottled(force: true);
      }
      return true;
    }
    return false;
  }

  String _normPath(String? raw) {
    if (raw == null) return '';
    var p = raw.trim().replaceAll('\\', '/');
    while (p.startsWith('./')) {
      p = p.substring(2);
    }
    return p;
  }

  Future<String> _buildNavQuery(String targetPath) async {
    if (mirror.files.contains(targetPath)) {
      try {
        return await ws.shortestQuery(targetPath, minFragmentLength: 3);
      } catch (_) {
        return targetPath;
      }
    }
    if (targetPath.contains('/')) {
      return targetPath;
    }
    final hasSameBasename =
        mirror.files.any((f) => f.split('/').last == targetPath);
    return hasSameBasename ? './$targetPath' : targetPath;
  }

  Future<bool> _openOrCreateViaNavigator(
      String targetPath, Humanizer humanizer) async {
    await _refreshSnapshot();
    final wantPath = _normPath(targetPath);
    if (_normPath(mirror.active?.path) == wantPath) return true;

    phase = RunnerPhase.navigating;
    statusText = 'Opening $targetPath';
    _notifyThrottled(force: true);

    final shortQuery = await _buildNavQuery(targetPath);

    for (var attempt = 0; attempt < 2; attempt++) {
      if (!await _waitUntilReady(humanizer)) return false;

      // Second attempt falls back to explicit path mode to bypass ambiguous/conflicting names.
      final query = attempt == 0
          ? shortQuery
          : (targetPath.contains('/') ? targetPath : './$targetPath');

      final shortcut = navigateShortcut(getConfig().hostOs);
      await hid.sendKeyTap(shortcut.usage, modifiers: shortcut.modifiers);

      final opened = await _waitForCondition(
        () => mirror.navState.open,
        const Duration(milliseconds: 2500),
      );
      if (!opened) continue;

      for (var i = 0; i < query.length; i++) {
        if (!await _waitUntilReady(humanizer)) return false;
        if (i == 0) {
          // Natural human pause after QuickPick opens before typing filename/path.
          await Future<void>.delayed(
            Duration(milliseconds: humanizer.navThinkPauseMs(getConfig())),
          );
        }
        final stroke = charToHid(query[i]);
        if (stroke == null) continue;
        await hid.sendKeyTap(stroke.usage, modifiers: stroke.modifiers);
        await Future<void>.delayed(
          Duration(milliseconds: humanizer.nextNavDelayMs(getConfig())),
        );
      }

      final resolved = await _waitForCondition(
        () =>
            _normPath(mirror.active?.path) == wantPath ||
            (mirror.navState.value.trim() == query.trim() &&
                (mirror.navState.resolutionStatus == 'open' ||
                    mirror.navState.resolutionStatus == 'create')),
        const Duration(milliseconds: 2200),
      );

      if (_normPath(mirror.active?.path) == wantPath) {
        return true;
      }

      if (!resolved) {
        await hid.sendKeyTap(HidSpecialKey.escape);
        await Future<void>.delayed(const Duration(milliseconds: 220));
        continue;
      }

      // Brief human glance pause before confirming file open/create with Enter.
      await Future<void>.delayed(
        Duration(milliseconds: humanizer.navThinkPauseMs(getConfig())),
      );
      await hid.sendKeyTap(HidSpecialKey.enter);
      final activeOk = await _waitForCondition(
        () => _normPath(mirror.active?.path) == wantPath,
        const Duration(milliseconds: 4000),
      );
      if (activeOk) {
        await Future<void>.delayed(
          Duration(milliseconds: humanizer.navThinkPauseMs(getConfig())),
        );
        return true;
      }
    }

    phase = RunnerPhase.error;
    statusText = 'Could not open $targetPath via navigator';
    return false;
  }

  int _charsUpTo(List<String> lines, int lineIdx, int colIdx) {
    var total = 0;
    for (var i = 0; i < lineIdx && i < lines.length; i++) {
      total += lines[i].length + 1;
    }
    if (lineIdx < lines.length) {
      total += colIdx.clamp(0, lines[lineIdx].length);
    }
    return total;
  }

  Future<void> _moveCursorTo(
    String filePath,
    int targetLine,
    int targetCol,
    Humanizer humanizer,
  ) async {
    final isMac = getConfig().hostOs == HostOs.macOs;

    for (var pass = 0; pass < 3; pass++) {
      await _syncDocFromServer(filePath);
      final active = mirror.active;
      if (active == null || _normPath(active.path) != _normPath(filePath)) return;

      final norm = normalizeBufferWithCursor(
        active.content ?? '',
        active.cursorOffset,
      );
      final curPos = offsetToLineCol(norm.content, norm.cursorOffset);
      if (curPos.line == targetLine && curPos.col == targetCol) return;

      final liveLines = norm.content.split('\n');
      final lastLine = liveLines.length - 1;
      final lastCol = liveLines.last.length;

      if (targetLine == 0 && targetCol == 0) {
        await hid.sendKeyTap(
          isMac ? HidSpecialKey.up : HidSpecialKey.home,
          modifiers: isMac ? HidModifiers.lGui : HidModifiers.lCtrl,
        );
        await _waitForEvent('cursor.changed', const Duration(milliseconds: 120));
        continue;
      }

      if (targetLine == lastLine && targetCol == lastCol) {
        await hid.sendKeyTap(
          isMac ? HidSpecialKey.down : HidSpecialKey.end,
          modifiers: isMac ? HidModifiers.lGui : HidModifiers.lCtrl,
        );
        await _waitForEvent('cursor.changed', const Duration(milliseconds: 120));
        continue;
      }

      final dLine = targetLine - curPos.line;
      if (dLine != 0) {
        final key = dLine > 0 ? HidSpecialKey.down : HidSpecialKey.up;
        for (var i = 0; i < dLine.abs(); i++) {
          await hid.sendKeyTap(key);
          await Future<void>.delayed(
            Duration(
              milliseconds:
                  humanizer.nextHealKeyDelayMs(getConfig(), isNav: true),
            ),
          );
        }

        // Jump to End (or col 0 via Home/Cmd+Left) to avoid smart-Home indent ambiguity.
        final targetLineLen =
            targetLine >= 0 && targetLine < liveLines.length
                ? liveLines[targetLine].length
                : 0;
        if (targetCol == 0 && targetLineLen > 8) {
          if (isMac) {
            await hid.sendKeyTap(HidSpecialKey.left, modifiers: HidModifiers.lGui);
          } else {
            await hid.sendKeyTap(HidSpecialKey.home);
            await Future<void>.delayed(const Duration(milliseconds: 35));
            await hid.sendKeyTap(HidSpecialKey.home);
          }
        } else {
          await hid.sendKeyTap(
            isMac ? HidSpecialKey.right : HidSpecialKey.end,
            modifiers: isMac ? HidModifiers.lGui : HidModifiers.none,
          );
        }
        await _waitForEvent('cursor.changed', const Duration(milliseconds: 110));
        await _syncDocFromServer(filePath);
      }

      final updated = mirror.active;
      if (updated == null) return;
      final uNorm = normalizeBufferWithCursor(
        updated.content ?? '',
        updated.cursorOffset,
      );
      final uPos = offsetToLineCol(uNorm.content, uNorm.cursorOffset);
      final dCol = targetCol - uPos.col;
      if (dCol != 0) {
        final colKey = dCol > 0 ? HidSpecialKey.right : HidSpecialKey.left;
        for (var i = 0; i < dCol.abs(); i++) {
          await hid.sendKeyTap(colKey);
          await Future<void>.delayed(
            Duration(
              milliseconds:
                  humanizer.nextHealKeyDelayMs(getConfig(), isNav: true),
            ),
          );
        }
        await _waitForEvent('cursor.changed', const Duration(milliseconds: 110));
      }
    }
  }

  int _mismatchScore(String expected, String live) {
    final minLen = expected.length < live.length ? expected.length : live.length;
    var common = 0;
    while (common < minLen && expected[common] == live[common]) {
      common++;
    }
    return (expected.length - common) + (live.length - common);
  }

  /// Sends backspaces carefully when inside indentation where VS Code's
  /// `editor.useTabStops` deletes multiple spaces per press, stopping as soon
  /// as [targetCol] is reached so backspaces never cross onto the previous line.
  Future<int> _backspaceToCol(
    String filePath,
    int expectedLine,
    int targetCol,
    int maxPresses,
    Humanizer humanizer,
  ) async {
    var currentCol = targetCol;
    for (var k = 0; k < maxPresses; k++) {
      if (_stopRequested) break;
      await _syncDocFromServer(filePath);
      final active = mirror.active;
      if (active == null) break;
      final norm = normalizeBufferWithCursor(
        active.content ?? '',
        active.cursorOffset,
      );
      final pos = offsetToLineCol(norm.content, norm.cursorOffset);
      currentCol = pos.col;
      if (pos.line != expectedLine || pos.col <= targetCol) break;

      await hid.sendKeyTap(HidSpecialKey.backspace);
      await Future<void>.delayed(
        Duration(
          milliseconds: humanizer.nextHealKeyDelayMs(getConfig(), isNav: true) + 35,
        ),
      );
    }
    await _syncDocFromServer(filePath);
    final updated = mirror.active;
    if (updated == null) return currentCol;
    final norm = normalizeBufferWithCursor(
      updated.content ?? '',
      updated.cursorOffset,
    );
    return offsetToLineCol(norm.content, norm.cursorOffset).col;
  }

  ({int line, int col}) _cursorLineCol(ActiveDocState doc) {
    final norm = normalizeBufferWithCursor(doc.content ?? '', doc.cursorOffset);
    return offsetToLineCol(norm.content, norm.cursorOffset);
  }

  Future<bool> _healActiveBuffer({
    required String filePath,
    required String target,
    required int frontierOffset,
    required Humanizer humanizer,
    bool settleFirst = false,
  }) async {
    if (settleFirst) {
      // Let any just-sent BT HID keystrokes settle in VS Code before inspecting doc.get.
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }

    final expected = target.substring(0, frontierOffset.clamp(0, target.length));
    var reacted = false;
    var prevScore = 1 << 30;
    var stalledPasses = 0;
    String? lastMoveSig;
    var repeatedMoveCount = 0;
    final seenStates = <String>{};

    for (var attempt = 0; attempt < 12; attempt++) {
      if (_stopRequested) return false;
      if (!await _waitUntilReady(humanizer)) return false;

      await _syncDocFromServer(filePath);
      final active = mirror.active;
      if (active == null || _normPath(active.path) != _normPath(filePath)) {
        return false;
      }

      final lang = LanguageProfile.resolve(
        path: filePath,
        languageId: active.languageId,
      );
      final step = planHealStep(
        target: target,
        frontierOffset: frontierOffset,
        rawLiveContent: active.content ?? '',
        rawLiveCursorOffset: active.cursorOffset,
        language: lang,
      );

      if (step is HealDone) {
        return true;
      }

      // First actual repair triggers a clean popup-dismiss Escape + natural human reaction pause.
      if (!reacted) {
        reacted = true;
        await hid.sendKeyTap(HidSpecialKey.escape);
        await Future<void>.delayed(
          Duration(milliseconds: humanizer.healReactionPauseMs(getConfig())),
        );
      }

      final liveNorm = normalizeEol(active.content ?? '');
      final score = _mismatchScore(expected, liveNorm);
      final stateKey = '${liveNorm.hashCode}:${active.cursorOffset}:${step.runtimeType}:$score';
      if (!seenStates.add(stateKey)) {
        phase = RunnerPhase.paused;
        statusText = 'Paused — heal loop detected ($filePath)';
        _notifyThrottled(force: true);
        return false;
      }
      if (step is HealMoveCursor) {
        final sig = '${step.line}:${step.col}';
        repeatedMoveCount = sig == lastMoveSig ? repeatedMoveCount + 1 : 1;
        lastMoveSig = sig;
        if (repeatedMoveCount >= 3) {
          phase = RunnerPhase.paused;
          statusText = 'Paused — cursor alignment stalled ($filePath)';
          _notifyThrottled(force: true);
          return false;
        }
      } else {
        lastMoveSig = null;
        repeatedMoveCount = 0;
        if (score >= prevScore) {
          stalledPasses++;
          if (stalledPasses >= 3) {
            phase = RunnerPhase.paused;
            statusText = 'Paused — buffer diverged ($filePath)';
            _notifyThrottled(force: true);
            return false;
          }
        } else {
          stalledPasses = 0;
        }
        prevScore = score;
      }

      switch (step) {
        case HealDone():
          return true;

        case HealMoveCursor(:final line, :final col):
          await _moveCursorTo(filePath, line, col, humanizer);

        case HealBackspace(:final line, :final col, :final count):
          statusText = 'Healing $filePath…';
          _notifyThrottled();
          await _moveCursorTo(filePath, line, col, humanizer);

          // Confirm cursor landed accurately before deleting anything.
          await _syncDocFromServer(filePath);
          var touchesIndent = false;
          final check = mirror.active;
          if (check != null) {
            final cNorm = normalizeBufferWithCursor(
              check.content ?? '',
              check.cursorOffset,
            );
            final cPos = offsetToLineCol(cNorm.content, cNorm.cursorOffset);
            if (cPos.line != line || cPos.col != col) {
              continue;
            }
            final lineBefore =
                currentLineBeforeCursor(cNorm.content, cNorm.cursorOffset);
            final targetCol = (col - count).clamp(0, col);
            touchesIndent = targetCol <= leadingWhitespaceLength(lineBefore) &&
                lineBefore.substring(targetCol).trim().isEmpty;
          }

          if (touchesIndent) {
            await _backspaceToCol(
              filePath,
              line,
              (col - count).clamp(0, col),
              count,
              humanizer,
            );
          } else {
            for (var k = 0; k < count; k++) {
              if (_stopRequested) return false;
              await hid.sendKeyTap(HidSpecialKey.backspace);
              await Future<void>.delayed(
                Duration(milliseconds: humanizer.nextHealKeyDelayMs(getConfig())),
              );
            }
            // Let all queued HID backspaces land before querying doc.get again.
            await Future<void>.delayed(const Duration(milliseconds: 160));
          }

        case HealInsert(:final line, :final col, :final text):
          statusText = 'Restoring missing text in $filePath…';
          _notifyThrottled();
          await _moveCursorTo(filePath, line, col, humanizer);

          const openerToCloser = {
            '{': '}',
            '[': ']',
            '(': ')',
            '"': '"',
            "'": "'",
            '`': '`',
          };

          for (var i = 0; i < text.length; i++) {
            if (_stopRequested) return false;
            if (!await _waitUntilReady(humanizer)) return false;
            final ch = text[i];
            if (ch == '\n') {
              await hid.sendKeyTap(HidSpecialKey.enter);
              await _waitForEvent(
                  'doc.changed', const Duration(milliseconds: 160));
              // Strip extra auto-indent inserted right after Enter so missing
              // lines don't accumulate doubled indentation.
              await _syncDocFromServer(filePath);
              final postEnter = mirror.active;
              if (postEnter != null) {
                final peNorm = normalizeBufferWithCursor(
                  postEnter.content ?? '',
                  postEnter.cursorOffset,
                );
                final pePos =
                    offsetToLineCol(peNorm.content, peNorm.cursorOffset);
                final lineBefore =
                    currentLineBeforeCursor(peNorm.content, peNorm.cursorOffset);
                if (lineBefore.isNotEmpty && lineBefore.trim().isEmpty) {
                  await _backspaceToCol(
                    filePath,
                    pePos.line,
                    0,
                    lineBefore.length,
                    humanizer,
                  );
                }
              }
            } else {
              final expectedCloser = openerToCloser[ch];
              String? preContent;
              int? preCursor;
              if (expectedCloser != null) {
                await _syncDocFromServer(filePath);
                final pre = mirror.active;
                if (pre != null) {
                  final pNorm = normalizeBufferWithCursor(
                    pre.content ?? '',
                    pre.cursorOffset,
                  );
                  preContent = pNorm.content;
                  preCursor = pNorm.cursorOffset;
                }
              }

              final stroke = charToHid(ch);
              if (stroke != null) {
                await hid.sendKeyTap(stroke.usage, modifiers: stroke.modifiers);
              }
              if (expectedCloser != null) {
                await _waitForEvent(
                    'doc.changed', const Duration(milliseconds: 120));
                await _syncDocFromServer(filePath);
                final post = mirror.active;
                if (post != null && preContent != null && preCursor != null) {
                  final postNorm = normalizeBufferWithCursor(
                    post.content ?? '',
                    post.cursorOffset,
                  );
                  // Strip VS Code auto-closed closer via Forward Delete so
                  // HealInsert never creates stray quotes/brackets or loops.
                  if (postNorm.content.length == preContent.length + 2 &&
                      postNorm.cursorOffset == preCursor + 1 &&
                      postNorm.content[preCursor] == ch &&
                      postNorm.content[preCursor + 1] == expectedCloser) {
                    await hid.sendKeyTap(HidSpecialKey.delete);
                    await _waitForEvent(
                        'doc.changed', const Duration(milliseconds: 100));
                  }
                }
              } else {
                await Future<void>.delayed(
                  Duration(
                      milliseconds: humanizer.nextHealKeyDelayMs(getConfig())),
                );
              }
            }
          }
          await _waitForEvent('doc.changed', const Duration(milliseconds: 160));
      }
    }

    phase = RunnerPhase.paused;
    statusText = 'Paused — buffer could not auto-heal ($filePath)';
    _notifyThrottled(force: true);
    return false;
  }

  void appendActiveFiles(List<ProjectFile> extra) {
    if (!_running || extra.isEmpty) return;
    final existing = _activeFiles.map((e) => e.path).toSet();
    final added = <ProjectFile>[];
    for (final f in extra) {
      if (existing.add(f.path)) {
        final san = sanitizeTextForHid(f.content);
        _sanitizedCache[f.path] = san;
        added.add(f);
      }
    }
    if (added.isEmpty) return;
    _activeFiles.addAll(added);
    totalFiles = _activeFiles.length;
    totalCharsTarget = _activeFiles.fold<int>(
      0,
      (sum, f) => sum + (_sanitizedCache[f.path]?.length ?? 0),
    );
    _recomputeTotalTyped(_activeFiles);
    _notifyThrottled(force: true);
  }

  Future<void> _triggerAutoExtend() async {
    final cb = onRequestExtendQueue;
    if (cb == null || _extendingQueue) return;
    _extendingQueue = true;
    try {
      final extra = await cb();
      appendActiveFiles(extra);
    } catch (_) {
      // Non-fatal: session finishes cleanly if AI extension fails.
    } finally {
      _extendingQueue = false;
    }
  }

  Future<void> _performFalseStart(Humanizer humanizer, AppConfig cfg) async {
    const drafts = ['// TODO: ', 'const tmp = ', 'if (!ok) ', 'let res = '];
    final draft = drafts[Random().nextInt(drafts.length)];
    for (var i = 0; i < draft.length; i++) {
      if (_stopRequested || _userPaused) return;
      final stroke = charToHid(draft[i]);
      if (stroke == null) continue;
      await hid.sendKeyTap(stroke.usage, modifiers: stroke.modifiers);
      await Future<void>.delayed(
        Duration(milliseconds: humanizer.nextDelayMs(cfg, draft[i])),
      );
    }
    await Future<void>.delayed(
      Duration(milliseconds: 1400 + Random().nextInt(1100)),
    );
    for (var i = 0; i < draft.length; i++) {
      if (_stopRequested || _userPaused) return;
      await hid.sendKeyTap(HidSpecialKey.backspace);
      await Future<void>.delayed(
        Duration(milliseconds: 45 + Random().nextInt(35)),
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 350));
  }

  Future<_FileVisitOutcome> _processFile(
    ProjectFile file,
    List<ProjectFile> allFiles,
    Humanizer humanizer, {
    int? maxCharsThisVisit,
  }) async {
    final target = _sanitizedCache[file.path] ?? sanitizeTextForHid(file.content);
    final targetLines = target.split('\n');
    currentFileTotalChars = target.length;
    humanizer.resetFileWarmup();

    if (!await _openOrCreateViaNavigator(file.path, humanizer)) {
      return _FileVisitOutcome.aborted;
    }

    await _syncDocFromServer(file.path);
    var active = mirror.active;
    if (active == null || _normPath(active.path) != _normPath(file.path)) {
      phase = RunnerPhase.error;
      statusText = 'Active file mismatch for ${file.path}';
      return _FileVisitOutcome.aborted;
    }

    final initialContent = active.content ?? '';
    final resumeFrontier = computeSmartResumeFrontier(
      target: target,
      rawLiveContent: initialContent,
    );
    final resumePos = offsetToLineCol(target, resumeFrontier);
    var lineIdx = resumePos.line;
    var colIdx = resumePos.col;

    // Resolve any existing drift/stray chars/cursor misalignment on resume before typing.
    if (initialContent.isNotEmpty) {
      final healed = await _healActiveBuffer(
        filePath: file.path,
        target: target,
        frontierOffset: resumeFrontier,
        humanizer: humanizer,
      );
      if (!healed) return _FileVisitOutcome.aborted;
    }

    if (resumeFrontier >= target.length) {
      _completedPaths.add(file.path);
      _fileOffsets[file.path] = target.length;
      _recomputeTotalTyped(allFiles);
      _saveProgress();
      return _FileVisitOutcome.completed;
    }

    currentFileCharsTyped = _charsUpTo(targetLines, lineIdx, colIdx);
    _fileOffsets[file.path] = currentFileCharsTyped;
    _recomputeTotalTyped(allFiles);
    _saveProgress();

    final startChars = currentFileCharsTyped;
    var charsSinceSave = 0;
    var activeMismatchCount = 0;
    var lastFalseStartLine = -35;
    final falseStartRng = Random();
    final healStopwatch = Stopwatch()..start();

    while (lineIdx < targetLines.length) {
      if (!await _waitUntilReady(humanizer)) return _FileVisitOutcome.aborted;

      if (colIdx == 0) {
        final visitedThisTurn = currentFileCharsTyped - startChars;
        if (_skipFileRequested ||
            (maxCharsThisVisit != null &&
                visitedThisTurn >= maxCharsThisVisit &&
                lineIdx > 0)) {
          _skipFileRequested = false;
          _fileOffsets[file.path] = currentFileCharsTyped;
          _saveProgress();
          return _FileVisitOutcome.switched;
        }
      }

      active = mirror.active;
      if (active == null || _normPath(active.path) != _normPath(file.path)) {
        activeMismatchCount++;
        if (activeMismatchCount >= 6) {
          activeMismatchCount = 0;
          await _refreshSnapshot();
          if (_normPath(mirror.active?.path) != _normPath(file.path)) {
            final reopened =
                await _openOrCreateViaNavigator(file.path, humanizer);
            if (!reopened) return _FileVisitOutcome.aborted;
          }
        } else {
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
        continue;
      }
      activeMismatchCount = 0;

      // Configurable periodic self-healing check (waits for in-flight HID keys to settle).
      final healCfg = getConfig();
      if (healCfg.selfHealEnabled &&
          healStopwatch.elapsedMilliseconds >=
              healCfg.healIntervalSec.clamp(1, 15) * 1000) {
        healStopwatch.reset();
        final frontier = _charsUpTo(targetLines, lineIdx, colIdx);
        final healed = await _healActiveBuffer(
          filePath: file.path,
          target: target,
          frontierOffset: frontier,
          humanizer: humanizer,
          settleFirst: true,
        );
        if (!healed) return _FileVisitOutcome.aborted;
        active = mirror.active!;
      }

      if (colIdx == 0) {
        final breakPlan =
            humanizer.checkBreakDue(getConfig(), atLineBoundary: true);
        if (breakPlan != null) {
          _saveProgress();
          if (!await _runBreak(breakPlan)) return _FileVisitOutcome.aborted;
        }
      }

      if (phase != RunnerPhase.typing) {
        phase = RunnerPhase.typing;
        statusText =
            'Typing ${file.path} · line ${lineIdx + 1}/${targetLines.length}';
        _notifyThrottled(force: true);
      }

      final lang = LanguageProfile.resolve(
        path: file.path,
        languageId: active.languageId,
      );
      final step = planLineStep(
        targetLines: targetLines,
        lineIdx: lineIdx,
        colIdx: colIdx,
        rawLiveContent: active.content ?? '',
        rawLiveCursorOffset: active.cursorOffset,
        language: lang,
      );

      switch (step) {
        case LineStepSkipIndent(:final newCol):
          colIdx = newCol;
          currentFileCharsTyped = _charsUpTo(targetLines, lineIdx, colIdx);
          _fileOffsets[file.path] = currentFileCharsTyped;
          _recomputeTotalTyped(allFiles);
          _notifyThrottled();

        case LineStepBackspace(:final count, :final newCol):
          final curPos = _cursorLineCol(active);
          final landedCol = await _backspaceToCol(
            file.path,
            curPos.line,
            newCol,
            count,
            humanizer,
          );
          colIdx = landedCol.clamp(0, newCol);
          currentFileCharsTyped = _charsUpTo(targetLines, lineIdx, colIdx);
          _fileOffsets[file.path] = currentFileCharsTyped;
          _recomputeTotalTyped(allFiles);
          _notifyThrottled();

        case LineStepOverCloser(:final newCol, :final hidUsage, :final steps):
          for (var s = 0; s < steps; s++) {
            if (_stopRequested) return _FileVisitOutcome.aborted;
            await hid.sendKeyTap(hidUsage);
            if (steps > 1 && s + 1 < steps) {
              await Future<void>.delayed(
                Duration(
                  milliseconds: humanizer.nextHealKeyDelayMs(getConfig()),
                ),
              );
            }
          }
          await _waitForEvent('cursor.changed', const Duration(milliseconds: 130));
          final delta = newCol - colIdx;
          colIdx = newCol;
          currentFileCharsTyped = _charsUpTo(targetLines, lineIdx, colIdx);
          _fileOffsets[file.path] = currentFileCharsTyped;
          totalCharsTyped = (totalCharsTyped + delta).clamp(0, totalCharsTarget);
          _notifyThrottled();

        case LineStepSkipAutoClosedNextLine(:final nextLineIdx, :final nextCol):
          await hid.sendKeyTap(HidSpecialKey.down);
          await Future<void>.delayed(const Duration(milliseconds: 35));
          await hid.sendKeyTap(HidSpecialKey.end);
          await _waitForEvent('cursor.changed', const Duration(milliseconds: 120));
          final postSkip = mirror.active;
          if (postSkip != null && _cursorLineCol(postSkip).line != nextLineIdx) {
            await hid.sendKeyTap(HidSpecialKey.escape);
            await Future<void>.delayed(const Duration(milliseconds: 25));
            await hid.sendKeyTap(HidSpecialKey.down);
            await Future<void>.delayed(const Duration(milliseconds: 35));
            await hid.sendKeyTap(HidSpecialKey.end);
            await _waitForEvent('cursor.changed', const Duration(milliseconds: 120));
          }
          lineIdx = nextLineIdx;
          colIdx = nextCol;
          currentFileCharsTyped = _charsUpTo(targetLines, lineIdx, colIdx);
          _fileOffsets[file.path] = currentFileCharsTyped;
          _recomputeTotalTyped(allFiles);
          statusText =
              'Typing ${file.path} · line ${lineIdx + 1}/${targetLines.length}';
          _notifyThrottled();

        case LineStepEndOfLine():
          if (lineIdx == targetLines.length - 1) {
            lineIdx++;
            colIdx = 0;
            break;
          }
          final cfg = getConfig();
          final sw = Stopwatch()..start();
          final preNorm = normalizeBufferWithCursor(
            active.content ?? '',
            active.cursorOffset,
          );
          final prePos = offsetToLineCol(preNorm.content, preNorm.cursorOffset);

          await hid.sendKeyTap(HidSpecialKey.enter);
          final nlDelayMs = humanizer.nextDelayMs(cfg, '\n');
          humanizer.recordActiveTime(nlDelayMs);
          // Wait briefly for VS Code's auto-indent doc.changed before starting next line.
          await _waitForEvent('doc.changed', const Duration(milliseconds: 180));
          await _syncDocFromServer(file.path);

          final postActive = mirror.active;
          var enteredNewline = true;
          if (postActive != null) {
            final postNorm = normalizeBufferWithCursor(
              postActive.content ?? '',
              postActive.cursorOffset,
            );
            final postPos =
                offsetToLineCol(postNorm.content, postNorm.cursorOffset);
            if (postPos.line <= prePos.line) {
              // IntelliSense popup swallowed Enter: close popup cleanly and heal
              // before retrying Enter so we never type next line onto current line.
              enteredNewline = false;
              await hid.sendKeyTap(HidSpecialKey.escape);
              if (cfg.selfHealEnabled) {
                final frontier = _charsUpTo(targetLines, lineIdx, colIdx);
                await _healActiveBuffer(
                  filePath: file.path,
                  target: target,
                  frontierOffset: frontier,
                  humanizer: humanizer,
                );
              }
            }
          }

          if (enteredNewline) {
            lineIdx++;
            colIdx = 0;
            currentFileCharsTyped = _charsUpTo(targetLines, lineIdx, colIdx);
            _fileOffsets[file.path] = currentFileCharsTyped;
            totalCharsTyped = (totalCharsTyped + 1).clamp(0, totalCharsTarget);
            statusText =
                'Typing ${file.path} · line ${lineIdx + 1}/${targetLines.length}';
            _notifyThrottled();
          }

          final rem = nlDelayMs.clamp(70, 480) - sw.elapsedMilliseconds;
          if (rem > 0) {
            await Future<void>.delayed(Duration(milliseconds: rem));
          }

        case LineStepTypeChar(:final char):
          final cfg = getConfig();
          if (cfg.falseStartsEnabled &&
              lineIdx - lastFalseStartLine >= 35 &&
              colIdx == targetLines[lineIdx].indexOf(RegExp(r'\S')) &&
              targetLines[lineIdx].trim().length >= 12 &&
              falseStartRng.nextInt(30) == 0) {
            lastFalseStartLine = lineIdx;
            await _performFalseStart(humanizer, cfg);
            if (_stopRequested) return _FileVisitOutcome.aborted;
          }
          final sw = Stopwatch()..start();

          final typo = humanizer.maybeTypoChar(cfg, char);
          if (typo != null) {
            final typoStroke = charToHid(typo);
            if (typoStroke != null) {
              await hid.sendKeyTap(typoStroke.usage,
                  modifiers: typoStroke.modifiers);
              await Future<void>.delayed(
                  Duration(milliseconds: humanizer.typoReactionPauseMs()));
              await hid.sendKeyTap(HidSpecialKey.backspace);
              await Future<void>.delayed(
                  Duration(milliseconds: humanizer.postBackspacePauseMs()));
            }
          }

          final stroke = charToHid(char);
          var sentOk = true;
          if (stroke != null) {
            sentOk = await hid.sendKeyTap(
              stroke.usage,
              modifiers: stroke.modifiers,
            );
          }

          if (!sentOk) {
            // Reconcile native BT state immediately so disconnected links never fake progress.
            await hid.getStatus();
            if (!isHidConnected()) {
              continue;
            }
          }

          colIdx++;
          currentFileCharsTyped++;
          _fileOffsets[file.path] = currentFileCharsTyped;
          totalCharsTyped = (totalCharsTyped + 1).clamp(0, totalCharsTarget);

          final delayMs = humanizer.nextDelayMs(cfg, char);
          humanizer.recordActiveTime(delayMs);

          charsSinceSave++;
          if (charsSinceSave >= 40) {
            charsSinceSave = 0;
            elapsedActiveSec = (humanizer.activeTypingMs / 1000).round();
            _saveProgress();
          }
          _notifyThrottled();

          // Wait briefly after openers so auto-closed pairs/tags land before closer check.
          if (char == '{' ||
              char == '(' ||
              char == '[' ||
              char == '"' ||
              char == "'" ||
              char == '>') {
            await _waitForEvent(
                'doc.changed', const Duration(milliseconds: 180));
          }

          final remaining = delayMs - sw.elapsedMilliseconds;
          if (remaining > 0) {
            await Future<void>.delayed(Duration(milliseconds: remaining));
          }
      }
    }

    if (!_stopRequested && await _waitUntilReady(humanizer)) {
      // Final full-file heal pass guarantees 0 missing/stray chars before saving.
      if (getConfig().selfHealEnabled) {
        await _healActiveBuffer(
          filePath: file.path,
          target: target,
          frontierOffset: target.length,
          humanizer: humanizer,
          settleFirst: true,
        );
      }
      final save = saveShortcut(getConfig().hostOs);
      await hid.sendKeyTap(save.usage, modifiers: save.modifiers);
      await _waitForEvent('doc.saved', const Duration(milliseconds: 900));
      _completedPaths.add(file.path);
      _fileOffsets[file.path] = target.length;
      _recomputeTotalTyped(allFiles);
      _saveProgress();
      return _FileVisitOutcome.completed;
    }

    return _FileVisitOutcome.aborted;
  }

  Future<bool> _runBreak(BreakPlan plan) async {
    phase = plan.kind == BreakKind.deep
        ? RunnerPhase.deepBreak
        : RunnerPhase.casualBreak;
    breakRemainingSec = plan.durationSeconds;
    while (breakRemainingSec > 0 && !_stopRequested) {
      if (_userPaused) {
        phase = RunnerPhase.paused;
        statusText = 'Paused during break';
        _notifyThrottled(force: true);
        await Future<void>.delayed(const Duration(milliseconds: 250));
        continue;
      }
      final mins = breakRemainingSec ~/ 60;
      final secs = breakRemainingSec % 60;
      final label = plan.kind == BreakKind.deep ? 'Deep break' : 'Casual break';
      statusText = '$label · ${mins}m ${secs.toString().padLeft(2, '0')}s left';
      _notifyThrottled(force: true);
      await Future<void>.delayed(const Duration(seconds: 1));
      breakRemainingSec--;
    }
    breakRemainingSec = 0;
    return !_stopRequested;
  }

  Future<void> _syncDocFromServer(String path) async {
    try {
      final doc = await ws.call('doc.get', {'path': path});
      mirror.applyEvent('editor.active', doc);
    } catch (_) {
      // Ignore if disconnected.
    }
  }

  Future<bool> _waitForCondition(
      bool Function() check, Duration timeout) async {
    if (check()) return true;
    final completer = Completer<bool>();
    late StreamSubscription<String> sub;
    final timer = Timer(timeout, () {
      if (!completer.isCompleted) completer.complete(check());
    });
    sub = ws.events.listen((_) {
      if (check() && !completer.isCompleted) {
        completer.complete(true);
      }
    });
    final res = await completer.future;
    timer.cancel();
    await sub.cancel();
    return res;
  }

  Future<void> _waitForEvent(String eventName, Duration timeout) async {
    final completer = Completer<void>();
    final timer = Timer(timeout, () {
      if (!completer.isCompleted) completer.complete();
    });
    final sub = ws.events.listen((e) {
      if (e == eventName && !completer.isCompleted) {
        completer.complete();
      }
    });
    await completer.future;
    timer.cancel();
    await sub.cancel();
  }

  @override
  void dispose() {
    _stopRequested = true;
    _uiTimer?.cancel();
    super.dispose();
  }
}
