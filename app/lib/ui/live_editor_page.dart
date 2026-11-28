import 'dart:async';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/editor_mirror.dart';
import '../core/zip_filter.dart';
import 'widgets/m3e_split_button.dart';
import 'widgets/minimized_player_orb.dart';

Future<void> openLiveEditor(BuildContext context, AppState state) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => LiveEditorPage(state: state),
    ),
  );
}

class LiveEditorPage extends StatefulWidget {
  final AppState state;

  const LiveEditorPage({super.key, required this.state});

  @override
  State<LiveEditorPage> createState() => _LiveEditorPageState();
}

class _LiveEditorPageState extends State<LiveEditorPage>
    with SingleTickerProviderStateMixin {
  static const double _lineExtent = 22.0;

  final ScrollController _verticalCtrl = ScrollController();
  late final AnimationController _cursorBlink;
  String? _selectedPath;
  bool _followActive = true;
  bool _wrapLines = false;
  int _lastScrolledLine = -1;

  // Cached line splits & offsets to avoid O(N) string splitting on every typed char.
  String? _cachedTargetText;
  List<String> _cachedTargetLines = const [''];
  List<int> _cachedLineStarts = const [0];
  int _cachedMaxLineChars = 80;

  String? _cachedMirrorText;
  List<String>? _cachedMirrorLines;

  @override
  void initState() {
    super.initState();
    _cursorBlink = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
    )..repeat(reverse: true);
    _selectedPath = widget.state.runner.currentFilePath ??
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

  void _ensureTargetLinesCached(String targetText) {
    if (identical(_cachedTargetText, targetText)) return;
    _cachedTargetText = targetText;
    final lines = targetText.split('\n');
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

  List<String>? _getMirrorLinesCached(String? mirrorText) {
    if (mirrorText == null) {
      _cachedMirrorText = null;
      _cachedMirrorLines = null;
      return null;
    }
    if (!identical(_cachedMirrorText, mirrorText)) {
      _cachedMirrorText = mirrorText;
      _cachedMirrorLines = mirrorText.split('\n');
    }
    return _cachedMirrorLines;
  }

  void _maybeAutoScroll(int cursorLine) {
    if (!_followActive || cursorLine < 0 || cursorLine == _lastScrolledLine) {
      return;
    }
    _lastScrolledLine = cursorLine;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_verticalCtrl.hasClients) return;
      final viewport = _verticalCtrl.position.viewportDimension;
      final targetOffset =
          (cursorLine * _lineExtent - viewport * 0.36).clamp(
        0.0,
        _verticalCtrl.position.maxScrollExtent,
      );
      if ((_verticalCtrl.offset - targetOffset).abs() > 28) {
        _verticalCtrl.animateTo(
          targetOffset,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    });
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

        final targetText = file?.content ?? '';
        _ensureTargetLinesCached(targetText);
        final mirrorLines = _getMirrorLinesCached(hasMirror ? mirrorDoc!.content : null);

        final typedOffset = file == null
            ? 0
            : (file.path == runner.currentFilePath
                    ? runner.currentFileCharsTyped
                    : state.progress.completedPaths.contains(file.path)
                        ? targetText.length
                        : (state.progress.fileOffsets[file.path] ?? 0))
                .clamp(0, targetText.length);

        final EditorPos cursorPos = hasMirror &&
                mirrorDoc!.selections.isNotEmpty
            ? mirrorDoc.selections.first.active
            : offsetToPos(targetText, typedOffset);

        final isActiveFile =
            file != null && runner.isRunning && runner.currentFilePath == file.path;
        if (isActiveFile) {
          _maybeAutoScroll(cursorPos.line);
        }

        final pct = runner.totalCharsTarget > 0
            ? (runner.totalCharsTyped / runner.totalCharsTarget).clamp(0.0, 1.0)
            : 0.0;

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Live editor',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                if (file != null)
                  Text(
                    file.path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: FilterChip(
                  selected: _followActive,
                  showCheckmark: false,
                  avatar: Icon(
                    _followActive
                        ? CupertinoIcons.location_fill
                        : CupertinoIcons.location,
                    size: 14,
                    color: _followActive ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                  ),
                  label: const Text('Follow', style: TextStyle(fontSize: 12)),
                  onSelected: (v) {
                    setState(() {
                      _followActive = v;
                      _lastScrolledLine = -1;
                    });
                  },
                ),
              ),
              IconButton(
                tooltip: _wrapLines ? 'Horizontal scroll' : 'Wrap lines',
                icon: Icon(
                  _wrapLines ? Icons.wrap_text_rounded : Icons.notes_rounded,
                ),
                onPressed: () => setState(() => _wrapLines = !_wrapLines),
              ),
            ],
          ),
          body: file == null
              ? Center(
                  child: Text(
                    'No files loaded to inspect.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                )
              : Column(
                  children: [
                    // File switcher tabs
                    SizedBox(
                      height: 46,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 4),
                        itemCount: files.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final f = files[index];
                          final selected = f.path == file.path;
                          final isCurrent = runner.isRunning &&
                              runner.currentFilePath == f.path;
                          final isDone =
                              state.progress.completedPaths.contains(f.path);
                          final fName = f.path.split('/').last;
                          return ChoiceChip(
                            selected: selected,
                            showCheckmark: false,
                            avatar: isCurrent
                                ? Icon(
                                    CupertinoIcons.bolt_fill,
                                    size: 13,
                                    color: selected
                                        ? cs.onSecondaryContainer
                                        : cs.primary,
                                  )
                                : isDone
                                    ? const Icon(
                                        CupertinoIcons.check_mark_circled_solid,
                                        size: 14,
                                        color: Colors.green,
                                      )
                                    : null,
                            label: Text(
                              fName,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: selected || isCurrent
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                            onSelected: (_) {
                              setState(() {
                                _selectedPath = f.path;
                                if (runner.isRunning &&
                                    f.path != runner.currentFilePath) {
                                  _followActive = false;
                                }
                              });
                            },
                          );
                        },
                      ),
                    ),
                    // Sync/cursor info strip
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 6),
                      color: cs.surfaceContainerLow,
                      child: Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: hasMirror
                                  ? Colors.green
                                  : isActiveFile
                                      ? cs.primary
                                      : cs.outline,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              hasMirror
                                  ? 'Live VS Code mirror · Ln ${cursorPos.line + 1}, Col ${cursorPos.character + 1}'
                                  : isActiveFile
                                      ? 'Active target · Ln ${cursorPos.line + 1}, Col ${cursorPos.character + 1}'
                                      : 'Inspecting ${file.lineCount} lines · ${file.content.length} chars',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                          if (file.content.isNotEmpty)
                            Text(
                              '${((typedOffset / file.content.length) * 100).round()}%',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                                color: cs.primary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    // Code viewport
                    Expanded(
                      child: Container(
                        color: isDark
                            ? const Color(0xFF0B0E14)
                            : cs.surfaceContainerLowest,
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
                          lineExtent: _lineExtent,
                          verticalController: _verticalCtrl,
                        ),
                      ),
                    ),
                    // Bottom live controls
                    if (runner.isRunning)
                      SafeArea(
                        top: false,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHigh,
                            border: Border(
                              top: BorderSide(
                                color: cs.outlineVariant.withValues(alpha: 0.4),
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              M3eScallopedOrb(
                                size: 38,
                                progress:
                                    runner.totalCharsTarget > 0 ? pct : null,
                                spinning: !runner.isPaused,
                                child: Text(
                                  '${(pct * 100).round()}%',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: cs.onPrimaryContainer,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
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
                                          FontFeature.tabularFigures()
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
                  ],
                ),
        );
      },
    );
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
  final double lineExtent;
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
    required this.lineExtent,
    required this.verticalController,
  });

  @override
  Widget build(BuildContext context) {
    final gutterWidth =
        (targetLines.length.toString().length * 9.0 + 18.0).clamp(34.0, 62.0);
    final baseStyle = GoogleFonts.jetBrainsMono(
      fontSize: 12.5,
      height: 1.55,
    );

    Widget listView = ListView.builder(
      controller: verticalController,
      padding: const EdgeInsets.symmetric(vertical: 10),
      itemExtent: wrapLines ? null : lineExtent,
      itemCount: targetLines.length,
      itemBuilder: (context, idx) {
        final line = targetLines[idx];
        final lineStart = lineStarts[idx];
        final lineTypedLen = (typedOffset - lineStart).clamp(0, line.length);
        final mirrorLine = (mirrorLines != null && idx < mirrorLines!.length)
            ? mirrorLines![idx]
            : null;
        final isCursorLine = showCursor && cursorPos.line == idx;

        return _CodeLineRow(
          lineNumber: idx + 1,
          gutterWidth: gutterWidth,
          targetLine: line,
          mirrorLine: mirrorLine,
          typedLen: lineTypedLen,
          cursorCol: isCursorLine ? cursorPos.character : -1,
          cursorAnim: cursorAnim,
          baseStyle: baseStyle,
          wrapLines: wrapLines,
        );
      },
    );

    if (!wrapLines) {
      final minWidth = MediaQuery.of(context).size.width;
      final contentWidth =
          (maxLineChars * 7.8 + gutterWidth + 64.0).clamp(minWidth, 6000.0);
      listView = SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: contentWidth,
          child: listView,
        ),
      );
    }

    return listView;
  }
}

class _CodeLineRow extends StatelessWidget {
  final int lineNumber;
  final double gutterWidth;
  final String targetLine;
  final String? mirrorLine;
  final int typedLen;
  final int cursorCol;
  final Animation<double> cursorAnim;
  final TextStyle baseStyle;
  final bool wrapLines;

  const _CodeLineRow({
    required this.lineNumber,
    required this.gutterWidth,
    required this.targetLine,
    required this.mirrorLine,
    required this.typedLen,
    required this.cursorCol,
    required this.cursorAnim,
    required this.baseStyle,
    required this.wrapLines,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasCursor = cursorCol >= 0;

    // Compare mirrorLine vs targetLine to detect matching vs overlapping/divergent spans.
    var matchedLen = typedLen;
    var overlapEnd = typedLen;
    var hasMismatch = false;
    final mirror = mirrorLine;
    if (mirror != null) {
      var common = 0;
      final limit =
          mirror.length < targetLine.length ? mirror.length : targetLine.length;
      while (common < limit &&
          mirror.codeUnitAt(common) == targetLine.codeUnitAt(common)) {
        common++;
      }
      matchedLen = common;
      if (mirror.length > common) {
        hasMismatch = true;
        overlapEnd =
            mirror.length.clamp(common, targetLine.length);
      } else {
        overlapEnd = common;
      }
    }

    final rowBg = hasCursor
        ? cs.primary.withValues(alpha: isDark ? 0.10 : 0.08)
        : Colors.transparent;

    return Container(
      color: rowBg,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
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
                    : cs.onSurfaceVariant.withValues(alpha: 0.45),
                fontWeight: hasCursor ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          const SizedBox(width: 12),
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
                      matchedLen: matchedLen,
                      overlapEnd: overlapEnd,
                      cursorCol: cursorCol,
                      cursorAnim: cursorAnim,
                      baseStyle: baseStyle,
                      isDark: isDark,
                    ),
                  ),
                ),
                if (hasMismatch && mirror != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 1, bottom: 2),
                    child: Text(
                      'mirror: $mirror',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: baseStyle.copyWith(
                        fontSize: 11,
                        color: cs.error,
                        backgroundColor:
                            cs.errorContainer.withValues(alpha: 0.35),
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
  required int matchedLen,
  required int overlapEnd,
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

    // Split around matchedLen, overlapEnd, and cursor if needed.
    final cuts = <int>{startOffset, endOffset};
    if (matchedLen > startOffset && matchedLen < endOffset) {
      cuts.add(matchedLen);
    }
    if (overlapEnd > startOffset && overlapEnd < endOffset) {
      cuts.add(overlapEnd);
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
      if (e <= matchedLen) {
        bg = (isDark ? const Color(0xFF1F6F43) : const Color(0xFF2E7D32))
            .withValues(alpha: isDark ? 0.28 : 0.14);
      } else if (e <= overlapEnd) {
        bg = cs.error.withValues(alpha: isDark ? 0.32 : 0.18);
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
        width: 2.2,
        height: 17,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(1),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.55),
              blurRadius: 4,
            ),
          ],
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
  'abstract', 'as', 'async', 'await', 'bool', 'break', 'case', 'catch',
  'class', 'const', 'continue', 'def', 'default', 'defer', 'do', 'double',
  'elif', 'else', 'enum', 'export', 'extends', 'false', 'final', 'finally',
  'fn', 'for', 'from', 'fun', 'func', 'function', 'if', 'implements', 'import',
  'in', 'int', 'interface', 'is', 'late', 'let', 'match', 'new', 'nil',
  'none', 'None', 'null', 'override', 'package', 'private', 'protected',
  'pub', 'public', 'raise', 'return', 'self', 'static', 'struct', 'super',
  'switch', 'this', 'throw', 'true', 'True', 'False', 'try', 'type',
  'typedef', 'val', 'var', 'void', 'while', 'with', 'yield',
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

    // Line comments
    if ((ch == '/' && i + 1 < line.length && line[i + 1] == '/') ||
        (ch == '#' && (i == 0 || line[i - 1] == ' ' || line[i - 1] == '\t'))) {
      out.add(_CodeToken(line.substring(i), comment));
      break;
    }

    // Strings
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

    // Numbers
    if (_isDigit(ch)) {
      var j = i + 1;
      while (j < line.length &&
          (_isDigit(line[j]) || line[j] == '.' || line[j] == 'x' || line[j] == '_')) {
        j++;
      }
      out.add(_CodeToken(line.substring(i, j), numColor));
      i = j;
      continue;
    }

    // Identifiers / Keywords / Types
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

    // Punctuation or whitespace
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
