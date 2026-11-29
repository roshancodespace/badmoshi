import 'buffer_diff.dart';
import 'keymap.dart';
import 'language_rules.dart';

sealed class LineStep {
  const LineStep();
}

class LineStepSkipIndent extends LineStep {
  final int newCol;
  const LineStepSkipIndent(this.newCol);
}

class LineStepBackspace extends LineStep {
  final int count;
  final int newCol;
  const LineStepBackspace(this.count, this.newCol);
}

class LineStepOverCloser extends LineStep {
  final int newCol;
  final int hidUsage;
  final int steps;
  const LineStepOverCloser(
    this.newCol, [
    this.hidUsage = HidSpecialKey.right,
    this.steps = 1,
  ]);
}

class LineStepTypeChar extends LineStep {
  final String char;
  const LineStepTypeChar(this.char);
}

class LineStepEndOfLine extends LineStep {
  const LineStepEndOfLine();
}

class LineStepSkipAutoClosedNextLine extends LineStep {
  final int nextLineIdx;
  final int nextCol;
  const LineStepSkipAutoClosedNextLine(this.nextLineIdx, this.nextCol);
}

bool _isEscapedAt(String line, int index) {
  var backslashes = 0;
  var k = index - 1;
  while (k >= 0 && line[k] == '\\') {
    backslashes++;
    k--;
  }
  return backslashes.isOdd;
}

bool _isOpeningSymmetricQuote(String line, int colIdx, String quote) {
  var count = 0;
  for (var i = 0; i < colIdx; i++) {
    if (line[i] == quote && !_isEscapedAt(line, i)) {
      count++;
    }
  }
  return count.isEven;
}

LineStep planLineStep({
  required List<String> targetLines,
  required int lineIdx,
  required int colIdx,
  required String rawLiveContent,
  required int rawLiveCursorOffset,
  LanguageProfile language = const LanguageProfile.generic(),
}) {
  final line = targetLines[lineIdx];
  final buf = normalizeBufferWithCursor(rawLiveContent, rawLiveCursorOffset);
  final liveLineBefore = currentLineBeforeCursor(buf.content, buf.cursorOffset);
  final liveAfter = restAfterCursor(buf.content, buf.cursorOffset);

  // At line start, reconcile editor auto-indent or doc-comment `* ` prefix.
  if (colIdx == 0 && liveLineBefore.isNotEmpty) {
    final isWhitespaceOnly = liveLineBefore.trim().isEmpty;
    final isDocPrefix = language.supportsDocCommentPrefix &&
        liveLineBefore.trimLeft().startsWith('*');

    if (isWhitespaceOnly) {
      final targetIndentLen = leadingWhitespaceLength(line);
      if (liveLineBefore.length <= targetIndentLen &&
          line.startsWith(liveLineBefore)) {
        return LineStepSkipIndent(liveLineBefore.length);
      }
      if (liveLineBefore.length > targetIndentLen) {
        final excess = liveLineBefore.length - targetIndentLen;
        final matchedPrefix = targetIndentLen > 0 &&
                line.startsWith(liveLineBefore.substring(0, targetIndentLen))
            ? targetIndentLen
            : 0;
        final toDelete = matchedPrefix == 0 ? liveLineBefore.length : excess;
        return LineStepBackspace(toDelete, matchedPrefix);
      }
    } else if (isDocPrefix) {
      if (line.startsWith(liveLineBefore)) {
        return LineStepSkipIndent(liveLineBefore.length);
      }
      // Remove unwanted auto-inserted `* ` if target line doesn't want it,
      // preserving matching leading indent if possible.
      final targetIndentLen = leadingWhitespaceLength(line);
      final liveIndentLen = leadingWhitespaceLength(liveLineBefore);
      if (liveIndentLen <= targetIndentLen &&
          line.startsWith(liveLineBefore.substring(0, liveIndentLen))) {
        return LineStepBackspace(
            liveLineBefore.length - liveIndentLen, liveIndentLen);
      }
      return LineStepBackspace(liveLineBefore.length, 0);
    }
  }

  if (colIdx < line.length) {
    final ch = line[colIdx];
    final isEscaped = _isEscapedAt(line, colIdx);
    var closerLen = 0;

    if (!isEscaped) {
      final isQuote = ch == '"' || ch == "'" || ch == '`';
      if (isQuote && _isOpeningSymmetricQuote(line, colIdx, ch)) {
        // Opening quote: only step over if an empty auto-closed pair sits right ahead.
        if (liveAfter.startsWith('$ch$ch')) {
          closerLen = 1;
        }
      } else {
        closerLen = language.matchAutoCloserAtCursor(
          liveAfterCursor: liveAfter,
          targetAtCursor: line.substring(colIdx),
        );
      }
    }

    if (closerLen > 0) {
      return LineStepOverCloser(
        colIdx + closerLen,
        HidSpecialKey.right,
        closerLen,
      );
    }
    return LineStepTypeChar(ch);
  }

  // End of line: check if VS Code already auto-closed the next line (e.g. "\n}" or "\n},").
  if (lineIdx + 1 < targetLines.length) {
    final nextCol = language.matchCloserNextLineCol(
      nextTargetLine: targetLines[lineIdx + 1],
      liveAfterCursor: liveAfter,
    );
    if (nextCol != null) {
      return LineStepSkipAutoClosedNextLine(lineIdx + 1, nextCol);
    }
  }

  return const LineStepEndOfLine();
}

({int lineIdx, int colIdx}) computeResumePosition({
  required List<String> targetLines,
  required String rawLiveContent,
}) {
  final norm = normalizeEol(rawLiveContent);
  if (norm.isEmpty) return (lineIdx: 0, colIdx: 0);

  final liveLines = norm.split('\n');
  var lineIdx = 0;
  while (lineIdx < targetLines.length &&
      lineIdx < liveLines.length - 1 &&
      liveLines[lineIdx] == targetLines[lineIdx]) {
    lineIdx++;
  }

  if (lineIdx >= targetLines.length) {
    return (lineIdx: targetLines.length, colIdx: 0);
  }

  final liveLast = lineIdx < liveLines.length ? liveLines[lineIdx] : '';
  final targetLine = targetLines[lineIdx];
  var colIdx = 0;
  while (colIdx < liveLast.length &&
      colIdx < targetLine.length &&
      liveLast[colIdx] == targetLine[colIdx]) {
    colIdx++;
  }
  return (lineIdx: lineIdx, colIdx: colIdx);
}
