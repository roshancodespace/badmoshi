import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../core/buffer_diff.dart';
import '../core/editor_mirror.dart';
import '../core/zip_filter.dart';
import 'widgets/m3e_button.dart';
import 'widgets/m3e_dropdown.dart';
import 'widgets/m3e_split_button.dart';
import 'widgets/minimized_player_orb.dart';

Future<void> openLiveEditor(BuildContext context, AppState state) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => LiveEditorPage(state: state)),
  );
}

enum _LineDiffKind { none, whitespace, ahead, mismatch }

class _LineDiffInfo {
  final _LineDiffKind kind;
  final int matchedLen;
  final int diffEnd;
  final String? mirrorLine;

  const _LineDiffInfo({
    required this.kind,
    required this.matchedLen,
    required this.diffEnd,
    this.mirrorLine,
  });
}

class LiveEditorPage extends StatefulWidget {
  final AppState state;

  const LiveEditorPage({super.key, required this.state});

  @override
  State<LiveEditorPage> createState() => _LiveEditorPageState();
}

class _LiveEditorPageState extends State<LiveEditorPage>
    with SingleTickerProviderStateMixin {
  static const Set<String> _autoClosers = {'"', "'", '`', '}', ']', ')'};

  final ScrollController _verticalCtrl = ScrollController();
  late final AnimationController _cursorBlink;
  String? _selectedPath;
  bool _followActive = true;
  bool _wrapLines = true;
  bool _showDiffDetails = true;
  double _fontSize = 12.5;
  int _lastScrolledLine = -1;
  int _diffJumpCursor = -1;

  // Cached line splits & offsets to avoid O(N) string splitting on every typed char.
  String? _cachedTargetRaw;
  String _cachedTargetNorm = '';
  List<String> _cachedTargetLines = const [''];
  List<int> _cachedLineStarts = const [0];
  int _cachedMaxLineChars = 80;

  String? _cachedMirrorRaw;
  List<String>? _cachedMirrorLines;

  @override
  void initState() {
    super.initState();
    _cursorBlink = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
    )..repeat(reverse: true);
    _selectedPath =
        widget.state.runner.currentFilePath ??
        widget.state.project?.selectedFiles.firstOrNull?.path ??
        widget.state.project?.allFiles.firstOrNull?.path;
  }

  @override
  void dispose() {
    _cursorBlink.dispose();
    _verticalCtrl.dispose();
    super.dispose();
  }

  List<ProjectFile> _filesForDisplay() {
    final proj = widget.state.project;
    if (proj == null) return const [];
    return proj.selectedFiles.isNotEmpty ? proj.selectedFiles : proj.allFiles;
  }

  ProjectFile? _resolveSelectedFile(List<ProjectFile> files) {
    if (files.isEmpty) return null;
    final activePath = widget.state.runner.currentFilePath;
    if (_followActive && activePath != null) {
      final activeMatch = files.where((f) => f.path == activePath).firstOrNull;
      if (activeMatch != null) {
        _selectedPath = activeMatch.path;
        return activeMatch;
      }
    }
    return files.where((f) => f.path == _selectedPath).firstOrNull ??
        files.first;
  }

  bool _mirrorMatchesFile(ActiveDocState? doc, String filePath) {
    if (doc == null || doc.content == null) return false;
    final normDoc = doc.path.replaceAll('\\', '/');
    final normFile = filePath.replaceAll('\\', '/');
    return normDoc == normFile || normDoc.endsWith('/$normFile');
  }

  void _ensureTargetLinesCached(String rawTargetText) {
    if (identical(_cachedTargetRaw, rawTargetText)) return;
    _cachedTargetRaw = rawTargetText;
    final norm = normalizeEol(rawTargetText);
    _cachedTargetNorm = norm;
    final lines = norm.split('\n');
    final starts = List<int>.filled(lines.length, 0);
    var running = 0;
    var maxChars = 40;
    for (var i = 0; i < lines.length; i++) {
      starts[i] = running;
      final len = lines[i].length;
      if (len > maxChars) maxChars = len;
      running += len + 1;
    }
    _cachedTargetLines = lines;
    _cachedLineStarts = starts;
    _cachedMaxLineChars = maxChars;
  }

  List<String>? _getMirrorLinesCached(String? rawMirrorText) {
    if (rawMirrorText == null) {
      _cachedMirrorRaw = null;
      _cachedMirrorLines = null;
      return null;
    }
    if (!identical(_cachedMirrorRaw, rawMirrorText)) {
      _cachedMirrorRaw = rawMirrorText;
      _cachedMirrorLines = normalizeEol(rawMirrorText).split('\n');
    }
    return _cachedMirrorLines;
  }

  static bool _isHarmlessPendingTail(String tail) {
    if (tail.trim().isEmpty) return true;
    for (var i = 0; i < tail.length; i++) {
      final ch = tail[i];
      if (ch != ' ' && ch != '\t' && !_autoClosers.contains(ch)) {
        return false;
      }
    }
    return true;
  }

  _LineDiffInfo _classifyLineDiff({
    required String targetLine,
    required int typedLen,
    required String? mirrorLine,
    required bool isCursorLine,
  }) {
    if (mirrorLine == null) {
      return _LineDiffInfo(
        kind: _LineDiffKind.none,
        matchedLen: typedLen,
        diffEnd: typedLen,
      );
    }

    var common = 0;
    final limit = mirrorLine.length < targetLine.length
        ? mirrorLine.length
        : targetLine.length;
    while (common < limit &&
        mirrorLine.codeUnitAt(common) == targetLine.codeUnitAt(common)) {
      common++;
    }

    if (mirrorLine.length == common && targetLine.length == common) {
      return _LineDiffInfo(
        kind: _LineDiffKind.none,
        matchedLen: common,
        diffEnd: common,
        mirrorLine: mirrorLine,
      );
    }

    // Mirror is simply shorter (typer hasn't typed the rest of this line yet).
    if (mirrorLine.length == common && targetLine.length > common) {
      return _LineDiffInfo(
        kind: _LineDiffKind.none,
        matchedLen: common,
        diffEnd: common,
        mirrorLine: mirrorLine,
      );
    }

    // Mirror matches the entire target line and has extra text after it.
    if (common == targetLine.length && mirrorLine.length > targetLine.length) {
      final extra = mirrorLine.substring(common);
      if (isCursorLine && _isHarmlessPendingTail(extra)) {
        return _LineDiffInfo(
          kind: _LineDiffKind.none,
          matchedLen: common,
          diffEnd: common,
          mirrorLine: mirrorLine,
        );
      }
      return _LineDiffInfo(
        kind: _LineDiffKind.ahead,
        matchedLen: common,
        diffEnd: common,
        mirrorLine: mirrorLine,
      );
    }

    final extraMirrorTail = mirrorLine.substring(common);
    if (isCursorLine && _isHarmlessPendingTail(extraMirrorTail)) {
      return _LineDiffInfo(
        kind: _LineDiffKind.none,
        matchedLen: common,
        diffEnd: common,
        mirrorLine: mirrorLine,
      );
    }

    // Distinguish pure whitespace / indentation drift from content mismatch.
    if (mirrorLine.trim() == targetLine.trim() ||
        (mirrorLine.trim().isEmpty && targetLine.trim().isEmpty) ||
        targetLine.trimLeft().startsWith(mirrorLine.trimLeft())) {
      return _LineDiffInfo(
        kind: _LineDiffKind.whitespace,
        matchedLen: common,
        diffEnd: mirrorLine.length.clamp(common, targetLine.length),
        mirrorLine: mirrorLine,
      );
    }

    return _LineDiffInfo(
      kind: _LineDiffKind.mismatch,
      matchedLen: common,
      diffEnd: mirrorLine.length.clamp(common, targetLine.length),
      mirrorLine: mirrorLine,
    );
  }

  void _scrollToLine(int line, {bool force = false}) {
    if (line < 0) return;
    if (!force && line == _lastScrolledLine) return;
    _lastScrolledLine = line;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_verticalCtrl.hasClients) return;
      final viewport = _verticalCtrl.position.viewportDimension;
      final totalLines = _cachedTargetLines.length.clamp(1, 1000000);
      final maxExtent = _verticalCtrl.position.maxScrollExtent;
      final ratio = (line / totalLines).clamp(0.0, 1.0);
      final estimated = _wrapLines
          ? ratio * (maxExtent + viewport)
          : line * (_fontSize * 1.55);
      final targetOffset = (estimated - viewport * 0.36).clamp(0.0, maxExtent);
      if (force || (_verticalCtrl.offset - targetOffset).abs() > 36) {
        _verticalCtrl.animateTo(
          targetOffset,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  Future<void> _copyFile(ProjectFile file) async {
    await Clipboard.setData(ClipboardData(text: file.content));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Copied ${file.path.split('/').last}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        final state = widget.state;
        final runner = state.runner;
        final files = _filesForDisplay();
        final file = _resolveSelectedFile(files);
        final mirrorDoc = state.mirror.active;
        final hasMirror =
            file != null && _mirrorMatchesFile(mirrorDoc, file.path);

        final rawTargetText = file?.content ?? '';
        _ensureTargetLinesCached(rawTargetText);
        final targetText = _cachedTargetNorm;
        final mirrorLines = _getMirrorLinesCached(
          hasMirror ? mirrorDoc!.content : null,
        );

        final typedOffset = file == null
            ? 0
            : (file.path == runner.currentFilePath
                      ? runner.currentFileCharsTyped
                      : state.progress.completedPaths.contains(file.path)
                      ? targetText.length
                      : (state.progress.fileOffsets[file.path] ?? 0))
                  .clamp(0, targetText.length);

        final EditorPos cursorPos =
            hasMirror && mirrorDoc!.selections.isNotEmpty
            ? mirrorDoc.selections.first.active
            : offsetToPos(targetText, typedOffset);

        final isActiveFile =
            file != null &&
            runner.isRunning &&
            runner.currentFilePath == file.path;
        if (isActiveFile && _followActive) {
          _scrollToLine(cursorPos.line);
        }

        // Precompute diff classifications for visible/typed lines
        final mismatchLines = <int>[];
        var whitespaceDiffCount = 0;
        var aheadLineCount = 0;
        if (mirrorLines != null) {
          final maxCheck = cursorPos.line.clamp(
            0,
            _cachedTargetLines.length - 1,
          );
          for (var i = 0; i <= maxCheck; i++) {
            final mLine = i < mirrorLines.length ? mirrorLines[i] : null;
            if (mLine == null) continue;
            final info = _classifyLineDiff(
              targetLine: _cachedTargetLines[i],
              typedLen: (typedOffset - _cachedLineStarts[i]).clamp(
                0,
                _cachedTargetLines[i].length,
              ),
              mirrorLine: mLine,
              isCursorLine: (isActiveFile || hasMirror) && cursorPos.line == i,
            );
            switch (info.kind) {
              case _LineDiffKind.mismatch:
                mismatchLines.add(i);
              case _LineDiffKind.whitespace:
                whitespaceDiffCount++;
              case _LineDiffKind.ahead:
                aheadLineCount++;
              case _LineDiffKind.none:
                break;
            }
          }
        }

        final pct = runner.totalCharsTarget > 0
            ? (runner.totalCharsTyped / runner.totalCharsTarget).clamp(0.0, 1.0)
            : 0.0;
        final filePct = targetText.isNotEmpty
            ? ((typedOffset / targetText.length) * 100).round().clamp(0, 100)
            : 0;

        return Scaffold(
          backgroundColor: cs.surface,
          body: SafeArea(
            bottom: false,
            child: file == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          CupertinoIcons.doc_text,
                          size: 36,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'No files loaded to inspect.',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  )
                : Column(
                    children: [
                      // Clean borderless top bar
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 8, 14, 6),
                        child: Row(
                          children: [
                            IconButton(
                              icon: const Icon(CupertinoIcons.back),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                            Expanded(
                              child: M3eDropdown<String>(
                                value: file.path,
                                hint: file.path.split('/').last,
                                items: [
                                  for (final f in files)
                                    DropdownMenuItem<String>(
                                      value: f.path,
                                      child: Row(
                                        children: [
                                          Icon(
                                            runner.isRunning &&
                                                    runner.currentFilePath ==
                                                        f.path
                                                ? CupertinoIcons.bolt_fill
                                                : state.progress.completedPaths
                                                      .contains(f.path)
                                                ? CupertinoIcons
                                                      .check_mark_circled_solid
                                                : CupertinoIcons.doc_text,
                                            size: 16,
                                            color:
                                                runner.isRunning &&
                                                    runner.currentFilePath ==
                                                        f.path
                                                ? cs.primary
                                                : state.progress.completedPaths
                                                      .contains(f.path)
                                                ? (isDark
                                                      ? const Color(0xFF5AE4A7)
                                                      : const Color(0xFF0E7C53))
                                                : cs.onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              f.path,
                                              overflow: TextOverflow.ellipsis,
                                              maxLines: 1,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                                onChanged: (nextPath) {
                                  if (nextPath == null) return;
                                  setState(() {
                                    _selectedPath = nextPath;
                                    _diffJumpCursor = -1;
                                    if (runner.isRunning &&
                                        nextPath != runner.currentFilePath) {
                                      _followActive = false;
                                    }
                                  });
                                },
                                triggerBuilder: (context, isOpen, toggle) =>
                                    Material(
                                      color: cs.surfaceContainerLow,
                                      borderRadius: BorderRadius.circular(18),
                                      clipBehavior: Clip.antiAlias,
                                      child: InkWell(
                                        onTap: files.length > 1 ? toggle : null,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 9,
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      file.path.split('/').last,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 15,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        letterSpacing: -0.2,
                                                        color: cs.onSurface,
                                                      ),
                                                    ),
                                                    Text(
                                                      file.path,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        color:
                                                            cs.onSurfaceVariant,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              if (files.length > 1) ...[
                                                const SizedBox(width: 6),
                                                AnimatedRotation(
                                                  turns: isOpen ? 0.5 : 0.0,
                                                  duration: const Duration(
                                                    milliseconds: 180,
                                                  ),
                                                  child: Icon(
                                                    CupertinoIcons.chevron_down,
                                                    size: 15,
                                                    color: cs.onSurfaceVariant,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            M3eButton(
                              variant: _followActive
                                  ? M3eButtonVariant.tonal
                                  : M3eButtonVariant.text,
                              size: M3eButtonSize.small,
                              icon: _followActive
                                  ? CupertinoIcons.location_fill
                                  : CupertinoIcons.location,
                              label: 'Follow',
                              onPressed: () {
                                setState(() {
                                  _followActive = !_followActive;
                                  _lastScrolledLine = -1;
                                });
                                if (_followActive) {
                                  _scrollToLine(cursorPos.line, force: true);
                                }
                              },
                            ),
                            const SizedBox(width: 4),
                            M3eDropdown<String>(
                              value: null,
                              isExpanded: false,
                              onChanged: (action) {
                                switch (action) {
                                  case 'jump_cursor':
                                    _scrollToLine(cursorPos.line, force: true);
                                  case 'wrap':
                                    setState(() => _wrapLines = !_wrapLines);
                                  case 'diff':
                                    setState(
                                      () =>
                                          _showDiffDetails = !_showDiffDetails,
                                    );
                                  case 'font_up':
                                    setState(
                                      () => _fontSize = (_fontSize + 1.0).clamp(
                                        10.5,
                                        18.0,
                                      ),
                                    );
                                  case 'font_down':
                                    setState(
                                      () => _fontSize = (_fontSize - 1.0).clamp(
                                        10.5,
                                        18.0,
                                      ),
                                    );
                                  case 'copy':
                                    unawaited(_copyFile(file));
                                }
                              },
                              items: [
                                const DropdownMenuItem(
                                  value: 'jump_cursor',
                                  child: Text('Jump to cursor'),
                                ),
                                DropdownMenuItem(
                                  value: 'wrap',
                                  child: Text(
                                    _wrapLines
                                        ? 'Disable line wrap'
                                        : 'Enable line wrap',
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 'diff',
                                  child: Text(
                                    _showDiffDetails
                                        ? 'Hide inline diff'
                                        : 'Show inline diff',
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 'font_up',
                                  child: Text(
                                    'Increase font (${_fontSize.round()}pt)',
                                  ),
                                ),
                                DropdownMenuItem(
                                  value: 'font_down',
                                  child: Text(
                                    'Decrease font (${_fontSize.round()}pt)',
                                  ),
                                ),
                                const DropdownMenuItem(
                                  value: 'copy',
                                  child: Text('Copy file contents'),
                                ),
                              ],
                              triggerBuilder: (context, isOpen, toggle) =>
                                  Material(
                                    color: isOpen
                                        ? cs.primaryContainer
                                        : cs.surfaceContainerLow,
                                    borderRadius: BorderRadius.circular(18),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      onTap: toggle,
                                      child: SizedBox(
                                        width: 40,
                                        height: 40,
                                        child: Icon(
                                          CupertinoIcons.slider_horizontal_3,
                                          size: 18,
                                          color: isOpen
                                              ? cs.onPrimaryContainer
                                              : cs.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ),
                            ),
                          ],
                        ),
                      ),

                      // Clean borderless status strip (same tonal language as AutoTyperView)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: mismatchLines.isNotEmpty
                                      ? cs.error
                                      : hasMirror
                                      ? (isDark
                                            ? const Color(0xFF5AE4A7)
                                            : const Color(0xFF0E7C53))
                                      : isActiveFile
                                      ? cs.primary
                                      : cs.outline,
                                ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  _statusLabel(
                                    hasMirror: hasMirror,
                                    isActiveFile: isActiveFile,
                                    cursorPos: cursorPos,
                                    file: file,
                                    mismatchCount: mismatchLines.length,
                                    whitespaceDiffCount: whitespaceDiffCount,
                                    aheadLineCount: aheadLineCount,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: mismatchLines.isNotEmpty
                                        ? cs.error
                                        : cs.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              if (mismatchLines.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                M3eButton.tonal(
                                  size: M3eButtonSize.small,
                                  label: 'Next diff',
                                  onPressed: () {
                                    setState(() {
                                      _followActive = false;
                                      _diffJumpCursor =
                                          (_diffJumpCursor + 1) %
                                          mismatchLines.length;
                                    });
                                    _scrollToLine(
                                      mismatchLines[_diffJumpCursor],
                                      force: true,
                                    );
                                  },
                                ),
                              ],
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: cs.primaryContainer,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '$filePct%',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                    color: cs.onPrimaryContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Clean borderless code viewport
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            14,
                            0,
                            14,
                            runner.isRunning ? 8 : 14,
                          ),
                          child: Container(
                            clipBehavior: Clip.antiAlias,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF0B0E14)
                                  : cs.surfaceContainerLowest,
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: _LiveCodeViewport(
                              targetLines: _cachedTargetLines,
                              lineStarts: _cachedLineStarts,
                              maxLineChars: _cachedMaxLineChars,
                              mirrorLines: mirrorLines,
                              typedOffset: typedOffset,
                              cursorPos: cursorPos,
                              showCursor: isActiveFile || hasMirror,
                              cursorAnim: _cursorBlink,
                              wrapLines: _wrapLines,
                              showDiffDetails: _showDiffDetails,
                              fontSize: _fontSize,
                              classifyDiff: _classifyLineDiff,
                              verticalController: _verticalCtrl,
                            ),
                          ),
                        ),
                      ),

                      // Bottom live controls (M3E Expressive flat dock, no border)
                      if (runner.isRunning)
                        SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(
                                12,
                                10,
                                12,
                                10,
                              ),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHigh,
                                borderRadius: BorderRadius.circular(26),
                              ),
                              child: Row(
                                children: [
                                  M3eScallopedOrb(
                                    size: 40,
                                    progress: runner.totalCharsTarget > 0
                                        ? pct
                                        : null,
                                    spinning: !runner.isPaused,
                                    child: Text(
                                      '${(pct * 100).round()}%',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: cs.onPrimaryContainer,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          runner.statusText,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: cs.onSurface,
                                          ),
                                        ),
                                        Text(
                                          '${runner.liveWpm} WPM · File ${runner.currentFileIndex + 1}/${runner.totalFiles}',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: cs.onSurfaceVariant,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  M3eSplitActionRow(
                                    expand: false,
                                    height: 38,
                                    items: [
                                      if (runner.totalFiles > 1)
                                        M3eActionButtonItem(
                                          icon: CupertinoIcons.forward_end_fill,
                                          label: '',
                                          onTap: () => runner.skipCurrentFile(),
                                        ),
                                      M3eActionButtonItem(
                                        icon: runner.isPaused
                                            ? CupertinoIcons.play_fill
                                            : CupertinoIcons.pause_fill,
                                        label: '',
                                        primary: true,
                                        onTap: () => runner.isPaused
                                            ? runner.resume()
                                            : runner.pause(),
                                      ),
                                      M3eActionButtonItem(
                                        icon: CupertinoIcons.stop_fill,
                                        label: '',
                                        onTap: () => runner.stop(),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        );
      },
    );
  }

  String _statusLabel({
    required bool hasMirror,
    required bool isActiveFile,
    required EditorPos cursorPos,
    required ProjectFile file,
    required int mismatchCount,
    required int whitespaceDiffCount,
    required int aheadLineCount,
  }) {
    if (mismatchCount > 0) {
      return '$mismatchCount line${mismatchCount == 1 ? '' : 's'} drifted · Ln ${cursorPos.line + 1}';
    }
    if (hasMirror) {
      if (aheadLineCount > 0) {
        return 'Extra editor text ($aheadLineCount ln) · Ln ${cursorPos.line + 1}, Col ${cursorPos.character + 1}';
      }
      if (whitespaceDiffCount > 0) {
        return 'Indent synced · Ln ${cursorPos.line + 1}, Col ${cursorPos.character + 1}';
      }
      return 'Live mirror · Ln ${cursorPos.line + 1}, Col ${cursorPos.character + 1}';
    }
    if (isActiveFile) {
      return 'Target cursor · Ln ${cursorPos.line + 1}, Col ${cursorPos.character + 1}';
    }
    return '${file.lineCount} lines · ${file.content.length} chars';
  }
}

class _LiveCodeViewport extends StatelessWidget {
  final List<String> targetLines;
  final List<int> lineStarts;
  final int maxLineChars;
  final List<String>? mirrorLines;
  final int typedOffset;
  final EditorPos cursorPos;
  final bool showCursor;
  final Animation<double> cursorAnim;
  final bool wrapLines;
  final bool showDiffDetails;
  final double fontSize;
  final _LineDiffInfo Function({
    required String targetLine,
    required int typedLen,
    required String? mirrorLine,
    required bool isCursorLine,
  })
  classifyDiff;
  final ScrollController verticalController;

  const _LiveCodeViewport({
    required this.targetLines,
    required this.lineStarts,
    required this.maxLineChars,
    required this.mirrorLines,
    required this.typedOffset,
    required this.cursorPos,
    required this.showCursor,
    required this.cursorAnim,
    required this.wrapLines,
    required this.showDiffDetails,
    required this.fontSize,
    required this.classifyDiff,
    required this.verticalController,
  });

  @override
  Widget build(BuildContext context) {
    final gutterWidth = (targetLines.length.toString().length * 8.5 + 16.0)
        .clamp(32.0, 58.0);
    final baseStyle = GoogleFonts.jetBrainsMono(
      fontSize: fontSize,
      height: 1.5,
    );

    Widget listView = ListView.builder(
      controller: verticalController,
      padding: const EdgeInsets.symmetric(vertical: 12),
      itemCount: targetLines.length,
      itemBuilder: (context, idx) {
        final line = targetLines[idx];
        final lineStart = lineStarts[idx];
        final lineTypedLen = (typedOffset - lineStart).clamp(0, line.length);
        final mirrorLine =
            (mirrorLines != null &&
                idx < mirrorLines!.length &&
                idx <= cursorPos.line)
            ? mirrorLines![idx]
            : null;
        final isCursorLine = showCursor && cursorPos.line == idx;
        final diff = classifyDiff(
          targetLine: line,
          typedLen: lineTypedLen,
          mirrorLine: mirrorLine,
          isCursorLine: isCursorLine,
        );

        return _CodeLineRow(
          lineNumber: idx + 1,
          gutterWidth: gutterWidth,
          targetLine: line,
          diff: diff,
          cursorCol: isCursorLine ? cursorPos.character : -1,
          cursorAnim: cursorAnim,
          baseStyle: baseStyle,
          wrapLines: wrapLines,
          showDiffDetails: showDiffDetails,
        );
      },
    );

    if (!wrapLines) {
      final minWidth = (MediaQuery.of(context).size.width - 28).clamp(
        200.0,
        4000.0,
      );
      final contentWidth =
          (maxLineChars * (fontSize * 0.62) + gutterWidth + 48.0).clamp(
            minWidth,
            6000.0,
          );
      listView = SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(width: contentWidth, child: listView),
      );
    }

    return listView;
  }
}

class _CodeLineRow extends StatelessWidget {
  final int lineNumber;
  final double gutterWidth;
  final String targetLine;
  final _LineDiffInfo diff;
  final int cursorCol;
  final Animation<double> cursorAnim;
  final TextStyle baseStyle;
  final bool wrapLines;
  final bool showDiffDetails;

  const _CodeLineRow({
    required this.lineNumber,
    required this.gutterWidth,
    required this.targetLine,
    required this.diff,
    required this.cursorCol,
    required this.cursorAnim,
    required this.baseStyle,
    required this.wrapLines,
    required this.showDiffDetails,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasCursor = cursorCol >= 0;

    final rowBg = hasCursor
        ? cs.primary.withValues(alpha: isDark ? 0.10 : 0.07)
        : Colors.transparent;

    return Container(
      color: rowBg,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: gutterWidth,
            child: Text(
              '$lineNumber',
              textAlign: TextAlign.right,
              style: baseStyle.copyWith(
                fontSize: 11,
                color: hasCursor
                    ? cs.primary
                    : cs.onSurfaceVariant.withValues(alpha: 0.42),
                fontWeight: hasCursor ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RichText(
                  softWrap: wrapLines,
                  overflow: wrapLines
                      ? TextOverflow.visible
                      : TextOverflow.clip,
                  text: TextSpan(
                    style: baseStyle,
                    children: _buildHighlightedSpans(
                      context: context,
                      line: targetLine,
                      diff: diff,
                      cursorCol: cursorCol,
                      cursorAnim: cursorAnim,
                      baseStyle: baseStyle,
                      isDark: isDark,
                    ),
                  ),
                ),
                if (showDiffDetails &&
                    diff.kind == _LineDiffKind.mismatch &&
                    diff.mirrorLine != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2, bottom: 2),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: cs.errorContainer.withValues(alpha: 0.42),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'editor: ${diff.mirrorLine}',
                        maxLines: wrapLines ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: baseStyle.copyWith(
                          fontSize: 11,
                          color: cs.error,
                        ),
                      ),
                    ),
                  )
                else if (showDiffDetails &&
                    diff.kind == _LineDiffKind.ahead &&
                    diff.mirrorLine != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2, bottom: 2),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: cs.tertiaryContainer.withValues(alpha: 0.42),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'extra: ${diff.mirrorLine!.substring(diff.matchedLen)}',
                        maxLines: wrapLines ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: baseStyle.copyWith(
                          fontSize: 11,
                          color: cs.onTertiaryContainer,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

List<InlineSpan> _buildHighlightedSpans({
  required BuildContext context,
  required String line,
  required _LineDiffInfo diff,
  required int cursorCol,
  required Animation<double> cursorAnim,
  required TextStyle baseStyle,
  required bool isDark,
}) {
  final cs = Theme.of(context).colorScheme;
  final tokens = _tokenizeLine(line, isDark);
  final spans = <InlineSpan>[];
  final clampedCursor = cursorCol >= 0 ? cursorCol.clamp(0, line.length) : -1;

  void addSlice(String text, Color color, int startOffset) {
    if (text.isEmpty) return;
    final endOffset = startOffset + text.length;

    final cuts = <int>{startOffset, endOffset};
    if (diff.matchedLen > startOffset && diff.matchedLen < endOffset) {
      cuts.add(diff.matchedLen);
    }
    if (diff.diffEnd > startOffset && diff.diffEnd < endOffset) {
      cuts.add(diff.diffEnd);
    }
    if (clampedCursor > startOffset && clampedCursor < endOffset) {
      cuts.add(clampedCursor);
    }
    final sorted = cuts.toList()..sort();

    for (var i = 0; i < sorted.length - 1; i++) {
      final s = sorted[i];
      final e = sorted[i + 1];
      if (clampedCursor == s) {
        spans.add(_cursorSpan(cs.primary, cursorAnim));
      }
      final sub = text.substring(s - startOffset, e - startOffset);
      Color? bg;
      double alpha = 1.0;
      if (e <= diff.matchedLen) {
        bg = (isDark ? const Color(0xFF1F6F43) : const Color(0xFF2E7D32))
            .withValues(alpha: isDark ? 0.25 : 0.12);
      } else if (e <= diff.diffEnd) {
        bg = diff.kind == _LineDiffKind.whitespace
            ? cs.tertiary.withValues(alpha: isDark ? 0.18 : 0.10)
            : cs.error.withValues(alpha: isDark ? 0.30 : 0.16);
      } else {
        alpha = 0.45;
      }
      spans.add(
        TextSpan(
          text: sub,
          style: baseStyle.copyWith(
            color: color.withValues(alpha: alpha),
            backgroundColor: bg,
          ),
        ),
      );
    }
  }

  var pos = 0;
  for (final tok in tokens) {
    addSlice(tok.text, tok.color, pos);
    pos += tok.text.length;
  }
  if (clampedCursor == line.length) {
    spans.add(_cursorSpan(cs.primary, cursorAnim));
  }
  if (spans.isEmpty) {
    spans.add(TextSpan(text: ' ', style: baseStyle));
  }
  return spans;
}

InlineSpan _cursorSpan(Color color, Animation<double> anim) {
  return WidgetSpan(
    alignment: PlaceholderAlignment.middle,
    child: FadeTransition(
      opacity: Tween<double>(begin: 0.25, end: 1.0).animate(anim),
      child: Container(
        width: 2.0,
        height: 17,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(1),
        ),
      ),
    ),
  );
}

class _CodeToken {
  final String text;
  final Color color;

  const _CodeToken(this.text, this.color);
}

const _keywords = <String>{
  'abstract',
  'as',
  'async',
  'await',
  'bool',
  'break',
  'case',
  'catch',
  'class',
  'const',
  'continue',
  'def',
  'default',
  'defer',
  'do',
  'double',
  'elif',
  'else',
  'enum',
  'export',
  'extends',
  'false',
  'final',
  'finally',
  'fn',
  'for',
  'from',
  'fun',
  'func',
  'function',
  'if',
  'implements',
  'import',
  'in',
  'int',
  'interface',
  'is',
  'late',
  'let',
  'match',
  'new',
  'nil',
  'none',
  'None',
  'null',
  'override',
  'package',
  'private',
  'protected',
  'pub',
  'public',
  'raise',
  'return',
  'self',
  'static',
  'struct',
  'super',
  'switch',
  'this',
  'throw',
  'true',
  'True',
  'False',
  'try',
  'type',
  'typedef',
  'val',
  'var',
  'void',
  'while',
  'with',
  'yield',
};

final Map<String, List<_CodeToken>> _tokenLineCache = {};

List<_CodeToken> _tokenizeLine(String line, bool isDark) {
  if (line.isEmpty) return const [];
  final cacheKey = '${isDark ? 1 : 0}:$line';
  final cached = _tokenLineCache[cacheKey];
  if (cached != null) return cached;

  final base = isDark ? const Color(0xFFE6EDF3) : const Color(0xFF1F2328);
  final kw = isDark ? const Color(0xFFFF7B72) : const Color(0xFFCF222E);
  final str = isDark ? const Color(0xFFA5D6FF) : const Color(0xFF0A3069);
  final comment = isDark ? const Color(0xFF8B949E) : const Color(0xFF6E7781);
  final numColor = isDark ? const Color(0xFF79C0FF) : const Color(0xFF0550AE);
  final typeColor = isDark ? const Color(0xFFFFA657) : const Color(0xFF953800);
  final punct = isDark ? const Color(0xFF9DA7B3) : const Color(0xFF57606A);

  final out = <_CodeToken>[];
  var i = 0;
  while (i < line.length) {
    final ch = line[i];

    if ((ch == '/' && i + 1 < line.length && line[i + 1] == '/') ||
        (ch == '#' && (i == 0 || line[i - 1] == ' ' || line[i - 1] == '\t'))) {
      out.add(_CodeToken(line.substring(i), comment));
      break;
    }

    if (ch == '\'' || ch == '"' || ch == '`') {
      final quote = ch;
      var j = i + 1;
      while (j < line.length) {
        if (line[j] == '\\' && j + 1 < line.length) {
          j += 2;
          continue;
        }
        if (line[j] == quote) {
          j++;
          break;
        }
        j++;
      }
      out.add(_CodeToken(line.substring(i, j), str));
      i = j;
      continue;
    }

    if (_isDigit(ch)) {
      var j = i + 1;
      while (j < line.length &&
          (_isDigit(line[j]) ||
              line[j] == '.' ||
              line[j] == 'x' ||
              line[j] == '_')) {
        j++;
      }
      out.add(_CodeToken(line.substring(i, j), numColor));
      i = j;
      continue;
    }

    if (_isIdentStart(ch)) {
      var j = i + 1;
      while (j < line.length && _isIdentPart(line[j])) {
        j++;
      }
      final word = line.substring(i, j);
      final color = _keywords.contains(word)
          ? kw
          : _isUpperAscii(word[0])
          ? typeColor
          : base;
      out.add(_CodeToken(word, color));
      i = j;
      continue;
    }

    var j = i + 1;
    if (ch.trim().isNotEmpty) {
      while (j < line.length &&
          !_isIdentStart(line[j]) &&
          !_isDigit(line[j]) &&
          line[j] != '\'' &&
          line[j] != '"' &&
          line[j] != '`' &&
          line[j] != '/' &&
          line[j] != '#' &&
          line[j].trim().isNotEmpty) {
        j++;
      }
      out.add(_CodeToken(line.substring(i, j), punct));
    } else {
      while (j < line.length && line[j].trim().isEmpty) {
        j++;
      }
      out.add(_CodeToken(line.substring(i, j), base));
    }
    i = j;
  }
  if (_tokenLineCache.length > 1600) {
    _tokenLineCache.clear();
  }
  _tokenLineCache[cacheKey] = out;
  return out;
}

bool _isDigit(String ch) {
  final c = ch.codeUnitAt(0);
  return c >= 48 && c <= 57;
}

bool _isUpperAscii(String ch) {
  final c = ch.codeUnitAt(0);
  return c >= 65 && c <= 90;
}

bool _isIdentStart(String ch) {
  final c = ch.codeUnitAt(0);
  return (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95 || c == 36;
}

bool _isIdentPart(String ch) => _isIdentStart(ch) || _isDigit(ch);
