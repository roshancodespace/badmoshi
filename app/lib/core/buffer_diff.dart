import 'language_rules.dart';

class NormalizedBuffer {
  final String content;
  final int cursorOffset;

  const NormalizedBuffer(this.content, this.cursorOffset);
}

String normalizeEol(String raw) =>
    raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

NormalizedBuffer normalizeBufferWithCursor(String rawContent, int rawOffset) {
  final clamped = rawOffset.clamp(0, rawContent.length);
  final before = normalizeEol(rawContent.substring(0, clamped));
  final after = normalizeEol(rawContent.substring(clamped));
  return NormalizedBuffer(before + after, before.length);
}

String currentLineBeforeCursor(String normalizedContent, int cursorOffset) {
  final clamped = cursorOffset.clamp(0, normalizedContent.length);
  final lineStart =
      normalizedContent.lastIndexOf('\n', clamped == 0 ? 0 : clamped - 1);
  if (lineStart == -1 || clamped == 0) {
    return normalizedContent.substring(0, clamped);
  }
  return normalizedContent.substring(lineStart + 1, clamped);
}

String restAfterCursor(String normalizedContent, int cursorOffset) {
  final clamped = cursorOffset.clamp(0, normalizedContent.length);
  return normalizedContent.substring(clamped);
}

int leadingWhitespaceLength(String line) {
  var i = 0;
  while (i < line.length && (line[i] == ' ' || line[i] == '\t')) {
    i++;
  }
  return i;
}

({int line, int col}) offsetToLineCol(String normalizedText, int offset) {
  final clamped = offset.clamp(0, normalizedText.length);
  var line = 0;
  var lineStart = 0;
  for (var i = 0; i < clamped; i++) {
    if (normalizedText.codeUnitAt(i) == 10) {
      line++;
      lineStart = i + 1;
    }
  }
  return (line: line, col: clamped - lineStart);
}

int lineLengthAt(String normalizedText, int targetLine) {
  final lines = normalizedText.split('\n');
  if (targetLine < 0 || targetLine >= lines.length) return 0;
  return lines[targetLine].length;
}

/// Computes the best target frontier offset corresponding to existing content
/// in VS Code so stopping/re-opening never errors on existing matching code.
int computeSmartResumeFrontier({
  required String target,
  required String rawLiveContent,
}) {
  final live = normalizeEol(rawLiveContent);
  if (live.isEmpty) return 0;
  if (target.startsWith(live)) return live.length;

  final targetLines = target.split('\n');
  final liveLines = live.split('\n');

  var tIdx = 0;
  var lIdx = 0;
  var bestOffset = 0;

  while (tIdx < targetLines.length && lIdx < liveLines.length) {
    final tLine = targetLines[tIdx];
    final lLine = liveLines[lIdx];

    if (lLine == tLine) {
      bestOffset += tLine.length + (tIdx + 1 < targetLines.length ? 1 : 0);
      tIdx++;
      lIdx++;
      continue;
    }

    if (lIdx == liveLines.length - 1) {
      var common = 0;
      while (common < lLine.length &&
          common < tLine.length &&
          lLine[common] == tLine[common]) {
        common++;
      }
      bestOffset += common;
      return bestOffset.clamp(0, target.length);
    }

    var synced = false;
    for (var skipL = 1; skipL <= 3 && lIdx + skipL < liveLines.length; skipL++) {
      if (liveLines[lIdx + skipL] == tLine && tLine.trim().isNotEmpty) {
        lIdx += skipL;
        synced = true;
        break;
      }
    }
    if (synced) continue;

    for (var skipT = 1; skipT <= 3 && tIdx + skipT < targetLines.length; skipT++) {
      if (lLine == targetLines[tIdx + skipT] && lLine.trim().isNotEmpty) {
        for (var k = 0; k < skipT; k++) {
          bestOffset += targetLines[tIdx + k].length + 1;
        }
        tIdx += skipT;
        synced = true;
        break;
      }
    }
    if (synced) continue;

    if (tIdx + 1 < targetLines.length &&
        lIdx + 1 < liveLines.length &&
        liveLines[lIdx + 1] == targetLines[tIdx + 1] &&
        targetLines[tIdx + 1].trim().isNotEmpty) {
      bestOffset += tLine.length + 1;
      tIdx++;
      lIdx++;
      continue;
    }

    var common = 0;
    while (common < lLine.length &&
        common < tLine.length &&
        lLine[common] == tLine[common]) {
      common++;
    }
    bestOffset += common;
    break;
  }

  return bestOffset.clamp(0, target.length);
}

sealed class HealStep {
  const HealStep();
}

class HealDone extends HealStep {
  const HealDone();
}

class HealMoveCursor extends HealStep {
  final int line;
  final int col;
  const HealMoveCursor(this.line, this.col);
}

class HealBackspace extends HealStep {
  final int line;
  final int col;
  final int count;
  const HealBackspace(this.line, this.col, this.count);
}

class HealInsert extends HealStep {
  final int line;
  final int col;
  final String text;
  const HealInsert(this.line, this.col, this.text);
}

/// Plans the next minimal surgical heal operation to make the live buffer up
/// to [frontierOffset] match `target.substring(0, frontierOffset)` while
/// preserving any valid pending editor auto-closers or auto-indentation.
HealStep planHealStep({
  required String target,
  required int frontierOffset,
  required String rawLiveContent,
  required int rawLiveCursorOffset,
  LanguageProfile language = const LanguageProfile.generic(),
}) {
  final safeFrontier = frontierOffset.clamp(0, target.length);
  final expected = target.substring(0, safeFrontier);
  final norm = normalizeBufferWithCursor(rawLiveContent, rawLiveCursorOffset);
  final live = norm.content;
  final cursorOffset = norm.cursorOffset;

  final minLen = live.length < expected.length ? live.length : expected.length;
  var diffIdx = 0;
  while (diffIdx < minLen && live[diffIdx] == expected[diffIdx]) {
    diffIdx++;
  }

  if (diffIdx == expected.length) {
    if (live.length == expected.length) {
      if (cursorOffset != expected.length) {
        final pos = offsetToLineCol(live, expected.length);
        return HealMoveCursor(pos.line, pos.col);
      }
      return const HealDone();
    }

    final tail = live.substring(expected.length);
    final atLineStart =
        safeFrontier == 0 || target.codeUnitAt(safeFrontier - 1) == 10;
    final isPendingTail = language.isValidPendingTail(
      liveTail: tail,
      remainingTarget: target.substring(safeFrontier),
      atLineStart: atLineStart,
    );

    if (isPendingTail && cursorOffset >= expected.length) {
      var autoPrefixLen = 0;
      if (atLineStart) {
        while (autoPrefixLen < tail.length &&
            (tail[autoPrefixLen] == ' ' || tail[autoPrefixLen] == '\t')) {
          autoPrefixLen++;
        }
        if (language.supportsDocCommentPrefix &&
            tail.startsWith('* ', autoPrefixLen)) {
          autoPrefixLen += 2;
        }
      }
      final desiredCursor = expected.length + autoPrefixLen;
      if (cursorOffset != desiredCursor) {
        final pos = offsetToLineCol(live, desiredCursor);
        return HealMoveCursor(pos.line, pos.col);
      }
      return const HealDone();
    }

    final delCount = tail.length.clamp(1, 24);
    final pos = offsetToLineCol(live, expected.length + delCount);
    return HealBackspace(pos.line, pos.col, delCount);
  }

  if (diffIdx == live.length) {
    final pos = offsetToLineCol(live, diffIdx);
    final missing = expected.substring(diffIdx);
    return HealInsert(pos.line, pos.col, missing);
  }

  final liveRem = live.length - diffIdx;
  final expRem = expected.length - diffIdx;
  const maxShift = 48;

  int? bestDel;
  int? bestIns;
  var bestScore = 1 << 30;

  for (var del = 0; del <= maxShift && del <= liveRem; del++) {
    for (var ins = 0; ins <= maxShift && ins <= expRem; ins++) {
      if (del == 0 && ins == 0) continue;
      final score = del + ins;
      if (score >= bestScore) continue;

      final afterLive = liveRem - del;
      final afterExp = expRem - ins;
      final reqMatch = (afterLive < afterExp ? afterLive : afterExp).clamp(0, 6);
      if (reqMatch == 0 && (afterLive > 0 || afterExp > 0)) continue;

      var matched = true;
      for (var k = 0; k < reqMatch; k++) {
        if (live[diffIdx + del + k] != expected[diffIdx + ins + k]) {
          matched = false;
          break;
        }
      }
      if (matched) {
        bestScore = score;
        bestDel = del;
        bestIns = ins;
      }
    }
  }

  if (bestDel != null && bestIns != null) {
    if (bestDel > 0) {
      final delChunk = bestDel.clamp(1, 24);
      final pos = offsetToLineCol(live, diffIdx + delChunk);
      return HealBackspace(pos.line, pos.col, delChunk);
    }
    if (bestIns > 0) {
      final pos = offsetToLineCol(live, diffIdx);
      return HealInsert(
        pos.line,
        pos.col,
        expected.substring(diffIdx, diffIdx + bestIns),
      );
    }
  }

  final delChunk = liveRem.clamp(1, 24);
  final pos = offsetToLineCol(live, diffIdx + delChunk);
  return HealBackspace(pos.line, pos.col, delChunk);
}

