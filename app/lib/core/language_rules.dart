class LanguageProfile {
  final String id;
  final Set<String> singleClosers;
  final List<String> multiClosers;
  final bool supportsAutoCloseTags;
  final bool supportsDocCommentPrefix;
  final Set<String> closerOnlyLines;

  const LanguageProfile({
    required this.id,
    this.singleClosers = const {')', ']', '}', '"', "'", '`'},
    this.multiClosers = const ['*/', '-->'],
    this.supportsAutoCloseTags = false,
    this.supportsDocCommentPrefix = true,
    this.closerOnlyLines = const {
      '}',
      ')',
      ']',
      '};',
      ');',
      '];',
      '},',
      '),',
      '],',
      '*/',
      '-->',
    },
  });

  const LanguageProfile.generic()
      : id = 'generic',
        singleClosers = const {')', ']', '}', '"', "'", '`'},
        multiClosers = const ['*/', '-->'],
        supportsAutoCloseTags = false,
        supportsDocCommentPrefix = true,
        closerOnlyLines = const {
          '}',
          ')',
          ']',
          '};',
          ');',
          '];',
          '},',
          '),',
          '],',
          '*/',
          '-->',
        };

  static final RegExp _closingTagPattern =
      RegExp(r'^<\/[A-Za-z0-9_.:-]*>');

  static const Set<String> _markupIds = {
    'html',
    'xml',
    'xhtml',
    'svg',
    'php',
    'handlebars',
    'erb',
    'ejs',
    'astro',
    'razor',
    'blade',
  };

  static const Set<String> _jsxAndWebComponentIds = {
    'javascriptreact',
    'typescriptreact',
    'vue',
    'svelte',
    'javascript',
    'typescript',
  };

  static const Set<String> _pythonIds = {'python'};

  static const Set<String> _jsonIds = {'json', 'jsonc'};

  static const Set<String> _minimalIds = {'yaml', 'markdown', 'plaintext', 'toml', 'ini'};

  static LanguageProfile resolve({String? path, String? languageId}) {
    final normalizedId = languageId?.trim().toLowerCase();
    final lang = (normalizedId != null && normalizedId.isNotEmpty)
        ? normalizedId
        : _inferLanguageIdFromPath(path);

    if (_jsonIds.contains(lang)) {
      return LanguageProfile(
        id: lang,
        singleClosers: const {'}', ']', '"', ')'},
        multiClosers: lang == 'jsonc' ? const ['*/'] : const [],
        supportsAutoCloseTags: false,
        supportsDocCommentPrefix: lang == 'jsonc',
        closerOnlyLines: const {'}', ']', '},', '],', '*/'},
      );
    }

    if (_markupIds.contains(lang)) {
      return LanguageProfile(
        id: lang,
        singleClosers: const {')', ']', '}', '"', "'", '`'},
        multiClosers: const ['-->', '*/'],
        supportsAutoCloseTags: true,
        supportsDocCommentPrefix: false,
      );
    }

    if (_jsxAndWebComponentIds.contains(lang)) {
      return LanguageProfile(
        id: lang,
        singleClosers: const {')', ']', '}', '"', "'", '`'},
        multiClosers: const ['</>', '*/', '-->'],
        supportsAutoCloseTags: true,
        supportsDocCommentPrefix: true,
      );
    }

    if (_pythonIds.contains(lang)) {
      return LanguageProfile(
        id: lang,
        singleClosers: const {')', ']', '}', '"', "'"},
        multiClosers: const ['"""', "'''"],
        supportsAutoCloseTags: false,
        supportsDocCommentPrefix: false,
        closerOnlyLines: const {')', ']', '}', '),', '],', '},', '"""', "'''"},
      );
    }

    if (_minimalIds.contains(lang)) {
      return LanguageProfile(
        id: lang,
        singleClosers: const {')', ']', '}', '"', "'", '`'},
        multiClosers: const [],
        supportsAutoCloseTags: false,
        supportsDocCommentPrefix: false,
        closerOnlyLines: const {'}', ')', ']'},
      );
    }

    return const LanguageProfile.generic();
  }

  static String _inferLanguageIdFromPath(String? path) {
    if (path == null || path.isEmpty) return 'generic';
    final name = path.split('/').last.toLowerCase();
    final dot = name.lastIndexOf('.');
    if (dot == -1) return 'generic';
    return switch (name.substring(dot)) {
      '.html' || '.htm' => 'html',
      '.xml' || '.svg' || '.xhtml' => 'xml',
      '.jsx' => 'javascriptreact',
      '.tsx' => 'typescriptreact',
      '.vue' => 'vue',
      '.svelte' => 'svelte',
      '.astro' => 'astro',
      '.js' || '.mjs' || '.cjs' => 'javascript',
      '.ts' || '.mts' || '.cts' => 'typescript',
      '.py' || '.pyw' => 'python',
      '.yml' || '.yaml' => 'yaml',
      '.toml' => 'toml',
      '.ini' => 'ini',
      '.md' || '.mdx' => 'markdown',
      '.php' => 'php',
      '.dart' => 'dart',
      '.css' || '.scss' || '.less' => 'css',
      '.json' || '.jsonc' => 'json',
      _ => 'generic',
    };
  }

  /// Returns how many characters at [targetAtCursor] are already matched by an
  /// editor auto-closer sitting immediately after the cursor in [liveAfterCursor].
  int matchAutoCloserAtCursor({
    required String liveAfterCursor,
    required String targetAtCursor,
  }) {
    if (liveAfterCursor.isEmpty || targetAtCursor.isEmpty) return 0;

    if (supportsAutoCloseTags) {
      final targetMatch = _closingTagPattern.firstMatch(targetAtCursor);
      if (targetMatch != null) {
        final tag = targetMatch.group(0)!;
        if (liveAfterCursor.startsWith(tag)) {
          return tag.length;
        }
      }
    }

    for (final closer in multiClosers) {
      if (targetAtCursor.startsWith(closer) &&
          liveAfterCursor.startsWith(closer)) {
        return closer.length;
      }
    }

    final first = targetAtCursor[0];
    if (singleClosers.contains(first) && liveAfterCursor.startsWith(first)) {
      return 1;
    }

    return 0;
  }

  /// Returns the column on [nextTargetLine] to land on when VS Code already
  /// auto-closed the next line (e.g. `}` for `}` or `},`), or null otherwise.
  int? matchCloserNextLineCol({
    required String nextTargetLine,
    required String liveAfterCursor,
  }) {
    final trimmed = nextTargetLine.trim();
    if (trimmed.isEmpty) return null;

    final isKnownCloser = closerOnlyLines.contains(trimmed) ||
        (supportsAutoCloseTags && _closingTagPattern.hasMatch(trimmed));
    if (!isKnownCloser) return null;

    final nl = liveAfterCursor.indexOf('\n');
    if (nl == -1) return null;
    final start = nl + 1;
    final end = liveAfterCursor.indexOf('\n', start);
    final nextLiveLine =
        end == -1 ? liveAfterCursor.substring(start) : liveAfterCursor.substring(start, end);
    final nextLiveTrimmed = nextLiveLine.trim();
    if (nextLiveTrimmed == trimmed) {
      return nextTargetLine.length;
    }

    // Handle auto-closed `}`/`]`/`)` when target line has trailing `,` or `;` (e.g. `},` in JSON).
    if (trimmed.length >= 2 &&
        (trimmed.endsWith(',') || trimmed.endsWith(';'))) {
      final baseCloser = trimmed.substring(0, trimmed.length - 1);
      if (nextLiveTrimmed == baseCloser) {
        final trailingStart = nextTargetLine.lastIndexOf(baseCloser) + baseCloser.length;
        return trailingStart;
      }
    }
    return null;
  }

  /// Returns true when [nextTargetLine] is a closing line (e.g. `}`, `</div>`)
  /// and VS Code already placed that exact closing line right after `\n`.
  bool isCloserNextLine({
    required String nextTargetLine,
    required String liveAfterCursor,
  }) =>
      matchCloserNextLineCol(
        nextTargetLine: nextTargetLine,
        liveAfterCursor: liveAfterCursor,
      ) !=
      null;

  /// Returns true if [liveTail] consists solely of legitimate VS Code
  /// auto-inserted indentation, doc-comment prefixes, or pending closers
  /// (brackets, quotes, comments, or closing HTML/JSX tags) that appear in order
  /// in [remainingTarget].
  bool isValidPendingTail({
    required String liveTail,
    required String remainingTarget,
    required bool atLineStart,
  }) {
    if (liveTail.isEmpty) return true;
    if (liveTail.length > 64) return false;

    var i = 0;
    var j = 0;
    var closerCount = 0;

    if (atLineStart) {
      if (liveTail.trim().isEmpty && liveTail.length <= 24) {
        return true;
      }
      while (i < liveTail.length &&
          j < remainingTarget.length &&
          (liveTail[i] == ' ' || liveTail[i] == '\t') &&
          liveTail[i] == remainingTarget[j]) {
        i++;
        j++;
      }
      if (supportsDocCommentPrefix &&
          liveTail.startsWith('* ', i) &&
          remainingTarget.startsWith('* ', j)) {
        i += 2;
        j += 2;
      }
    }

    while (i < liveTail.length) {
      final ch = liveTail[i];
      if (ch == '\n') {
        i++;
        while (i < liveTail.length &&
            (liveTail[i] == ' ' || liveTail[i] == '\t')) {
          i++;
        }
        if (supportsDocCommentPrefix &&
            i + 1 < liveTail.length &&
            liveTail.startsWith('* ', i)) {
          i += 2;
        }
        continue;
      }

      if (supportsAutoCloseTags && ch == '<') {
        final tagMatch = _closingTagPattern.firstMatch(liveTail.substring(i));
        if (tagMatch != null) {
          final tag = tagMatch.group(0)!;
          final found = remainingTarget.indexOf(tag, j);
          if (found == -1) return false;
          i += tag.length;
          j = found + tag.length;
          closerCount++;
          if (closerCount > 6) return false;
          continue;
        }
      }

      var matchedMulti = false;
      for (final multi in multiClosers) {
        if (liveTail.startsWith(multi, i)) {
          final found = remainingTarget.indexOf(multi, j);
          if (found == -1) return false;
          i += multi.length;
          j = found + multi.length;
          closerCount++;
          if (closerCount > 6) return false;
          matchedMulti = true;
          break;
        }
      }
      if (matchedMulti) continue;

      if (!singleClosers.contains(ch)) {
        return false;
      }
      final found = remainingTarget.indexOf(ch, j);
      if (found == -1) return false;
      closerCount++;
      if (closerCount > 6) return false;
      j = found + 1;
      i++;
    }

    return true;
  }
}
