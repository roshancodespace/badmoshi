class EditorPos {
  final int line;
  final int character;

  const EditorPos({required this.line, required this.character});

  static EditorPos fromJson(Map<String, dynamic> json) => EditorPos(
        line: json['line'] as int? ?? 0,
        character: json['character'] as int? ?? 0,
      );
}

class EditorSelection {
  final EditorPos anchor;
  final EditorPos active;

  const EditorSelection({required this.anchor, required this.active});

  static EditorSelection fromJson(Map<String, dynamic> json) => EditorSelection(
        anchor: EditorPos.fromJson(json['anchor'] as Map<String, dynamic>? ?? {}),
        active: EditorPos.fromJson(json['active'] as Map<String, dynamic>? ?? {}),
      );
}

class ActiveDocState {
  final String path;
  final String? languageId;
  final int version;
  final bool isDirty;
  final String eol;
  final String? content;
  final bool tooLarge;
  final List<EditorSelection> selections;

  const ActiveDocState({
    required this.path,
    this.languageId,
    required this.version,
    required this.isDirty,
    required this.eol,
    required this.content,
    this.tooLarge = false,
    required this.selections,
  });

  ActiveDocState copyWith({
    int? version,
    bool? isDirty,
    String? content,
    List<EditorSelection>? selections,
  }) {
    return ActiveDocState(
      path: path,
      languageId: languageId,
      version: version ?? this.version,
      isDirty: isDirty ?? this.isDirty,
      eol: eol,
      content: content ?? this.content,
      tooLarge: tooLarge,
      selections: selections ?? this.selections,
    );
  }

  int get cursorOffset {
    final text = content;
    if (text == null || selections.isEmpty) return 0;
    return posToOffset(text, selections.first.active);
  }

  static ActiveDocState fromJson(Map<String, dynamic> json) {
    final rawSels = json['selections'] as List<dynamic>? ?? const [];
    return ActiveDocState(
      path: json['path'] as String? ?? '',
      languageId: json['languageId'] as String?,
      version: json['version'] as int? ?? 0,
      isDirty: json['isDirty'] as bool? ?? false,
      eol: json['eol'] as String? ?? '\n',
      content: json['content'] as String?,
      tooLarge: json['tooLarge'] as bool? ?? false,
      selections: rawSels
          .whereType<Map<String, dynamic>>()
          .map(EditorSelection.fromJson)
          .toList(),
    );
  }
}

class NavStateMirror {
  final bool open;
  final String value;
  final String? resolutionStatus;
  final String? resolutionPath;

  const NavStateMirror({
    this.open = false,
    this.value = '',
    this.resolutionStatus,
    this.resolutionPath,
  });

  static NavStateMirror fromJson(Map<String, dynamic> json) {
    final res = json['resolution'] as Map<String, dynamic>?;
    return NavStateMirror(
      open: json['open'] as bool? ?? false,
      value: json['value'] as String? ?? '',
      resolutionStatus: res?['status'] as String?,
      resolutionPath: res?['path'] as String?,
    );
  }
}

int posToOffset(String text, EditorPos pos) {
  var line = 0;
  var i = 0;
  while (i < text.length && line < pos.line) {
    if (text.codeUnitAt(i) == 10) {
      line++;
    }
    i++;
  }
  final target = i + pos.character;
  return target > text.length ? text.length : target;
}

EditorPos offsetToPos(String text, int offset) {
  final clamped = offset.clamp(0, text.length);
  var line = 0;
  var lineStart = 0;
  for (var i = 0; i < clamped; i++) {
    if (text.codeUnitAt(i) == 10) {
      line++;
      lineStart = i + 1;
    }
  }
  return EditorPos(line: line, character: clamped - lineStart);
}

class _TextDelta {
  final int rangeOffset;
  final int rangeLength;
  final String text;

  const _TextDelta(this.rangeOffset, this.rangeLength, this.text);
}

class EditorMirror {
  bool focused = false;
  String? workspaceName;
  ActiveDocState? active;
  final Set<String> files = {};
  bool filesTruncated = false;
  NavStateMirror navState = const NavStateMirror();

  void reset() {
    focused = false;
    workspaceName = null;
    active = null;
    files.clear();
    filesTruncated = false;
    navState = const NavStateMirror();
  }

  void applyEvent(String event, Map<String, dynamic> data) {
    switch (event) {
      case 'hello':
        final ws = data['workspace'] as Map<String, dynamic>?;
        workspaceName = ws?['name'] as String?;
      case 'state.snapshot':
        focused = data['focused'] as bool? ?? focused;
        final rawActive = data['active'];
        active = rawActive is Map<String, dynamic>
            ? ActiveDocState.fromJson(rawActive)
            : null;
      case 'window.focused':
        focused = data['focused'] as bool? ?? focused;
      case 'editor.active':
        active = data.isEmpty || data['path'] == null
            ? null
            : ActiveDocState.fromJson(data);
      case 'doc.changed':
        _applyDocChanged(data);
      case 'cursor.changed':
        _applyCursorChanged(data);
      case 'doc.saved':
        final path = data['path'] as String?;
        final version = data['version'] as int?;
        if (active != null && active!.path == path) {
          active = active!.copyWith(
            version: version ?? active!.version,
            isDirty: false,
          );
        }
      case 'files.changed':
        final added = (data['added'] as List<dynamic>? ?? const []).whereType<String>();
        final removed = (data['removed'] as List<dynamic>? ?? const []).whereType<String>();
        files.addAll(added);
        files.removeAll(removed);
      case 'nav.state':
        navState = NavStateMirror.fromJson(data);
    }
  }

  void setFileList(List<String> list, {bool truncated = false}) {
    files
      ..clear()
      ..addAll(list);
    filesTruncated = truncated;
  }

  void _applyDocChanged(Map<String, dynamic> data) {
    final path = data['path'] as String?;
    final current = active;
    if (current == null || current.path != path) return;

    final rawChanges = data['changes'] as List<dynamic>? ?? const [];
    final deltas = <_TextDelta>[];
    for (final item in rawChanges) {
      if (item is Map<String, dynamic>) {
        deltas.add(
          _TextDelta(
            item['rangeOffset'] as int? ?? 0,
            item['rangeLength'] as int? ?? 0,
            item['text'] as String? ?? '',
          ),
        );
      }
    }

    var text = current.content;
    List<EditorSelection>? nextSelections;
    if (text != null && deltas.isNotEmpty) {
      // Ranges in one event refer to the document before changes; apply high-to-low.
      deltas.sort((a, b) => b.rangeOffset.compareTo(a.rangeOffset));
      for (final d in deltas) {
        final start = d.rangeOffset.clamp(0, text!.length);
        final end = (d.rangeOffset + d.rangeLength).clamp(start, text.length);
        text = text.substring(0, start) + d.text + text.substring(end);
      }
      // Estimate cursor after the edit while cursor.changed debounces.
      final primary = deltas.first; // highest rangeOffset
      var shift = 0;
      for (var i = 1; i < deltas.length; i++) {
        shift += deltas[i].text.length - deltas[i].rangeLength;
      }
      const autoPairs = {'()', '[]', '{}', '""', "''", '``'};
      final advance = deltas.length == 1 && autoPairs.contains(primary.text)
          ? 1
          : primary.text.length;
      final estimatedOffset = (primary.rangeOffset + shift + advance).clamp(0, text!.length);
      final pos = offsetToPos(text, estimatedOffset);
      nextSelections = [EditorSelection(anchor: pos, active: pos)];
    }

    active = current.copyWith(
      version: data['version'] as int? ?? current.version,
      isDirty: data['isDirty'] as bool? ?? current.isDirty,
      content: text,
      selections: nextSelections,
    );
  }

  void _applyCursorChanged(Map<String, dynamic> data) {
    final path = data['path'] as String?;
    final current = active;
    if (current == null || current.path != path) return;
    final rawSels = data['selections'] as List<dynamic>? ?? const [];
    final sels = rawSels
        .whereType<Map<String, dynamic>>()
        .map(EditorSelection.fromJson)
        .toList();
    active = current.copyWith(selections: sels);
  }
}

