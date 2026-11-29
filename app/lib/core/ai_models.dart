import 'dart:convert';
import 'keymap.dart';
import 'zip_filter.dart';

enum AiProvider { gemini, groq }

enum AiProjectSize { quick, standard, marathon }

const List<String> geminiModelPresets = [
  'gemini-3.5-flash-lite',
  'gemini-3.8-flash',
  'gemini-4-hydrogen',
  'gemini-3.1-pro-preview',
];

const List<String> groqModelPresets = [
  'llama-3.3-70b-versatile',
  'llama-3.1-8b-instant',
  'qwen/qwen3-32b',
];

String normalizeGeminiModel(String raw) {
  final trimmed = raw.trim();
  return switch (trimmed) {
    '' || 'gemini-3.8-flash-lite' => 'gemini-3.5-flash-lite',
    'gemini-3.8-pro' => 'gemini-3.1-pro-preview',
    _ => trimmed,
  };
}

String normalizeGroqModel(String raw) {
  final trimmed = raw.trim();
  return switch (trimmed) {
    '' => groqModelPresets.first,
    'qwen-qwq-32b' => 'qwen/qwen3-32b',
    _ => trimmed,
  };
}

const List<String> surpriseProjectIdeas = [
  'Go distributed in-memory cache with TTL eviction and HTTP metrics',
  'FastAPI multi-tenant auth service with JWT rotation and rate limiter',
  'Rust CLI structured log parser with regex filters and JSON output',
  'TypeScript event-driven task queue with retries and dead-letter store',
  'Python async web scraper with backoff, deduplication, and SQLite export',
  'Node.js WebSocket pub-sub broker with rooms and heartbeat checks',
  'Dart CLI markdown link checker with concurrent HTTP probing',
  'React + TypeScript kanban state store with undo history and filters',
  'Python data pipeline for CSV normalization, validation, and anomaly alerts',
  'Go reverse proxy with round-robin health checks and circuit breaker',
  'TypeScript lightweight dependency injection container and test suite',
  'FastAPI webhook dispatcher with HMAC signing and delivery logs',
];

List<String> parseKeyList(String raw) {
  final seen = <String>{};
  final out = <String>[];
  for (final part in raw.split(RegExp(r'[\n,;]+'))) {
    final key = part.trim();
    if (key.isNotEmpty && seen.add(key)) {
      out.add(key);
    }
  }
  return out;
}

String _stripCodeFences(String raw) {
  var cleaned = raw
      .replaceAll(RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false), '')
      .trim();
  final match = RegExp(r'^```[a-zA-Z0-9_-]*\s*\n([\s\S]*?)\n```$')
      .firstMatch(cleaned);
  if (match != null) {
    cleaned = match.group(1)!.trim();
  }
  return cleaned;
}

dynamic _decodeJsonObject(String raw) {
  final cleaned = _stripCodeFences(raw);
  try {
    return jsonDecode(cleaned);
  } on FormatException {
    final start = cleaned.indexOf('{');
    final end = cleaned.lastIndexOf('}');
    if (start >= 0 && end > start) {
      return jsonDecode(cleaned.substring(start, end + 1));
    }
    rethrow;
  }
}

String _sanitizePath(String rawPath) {
  final cleaned = rawPath
      .replaceAll('\\', '/')
      .split('/')
      .where((s) => s.isNotEmpty && s != '.' && s != '..')
      .join('/');
  return cleaned;
}

String _normalizeContent(String raw) =>
    raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

({String name, List<ProjectFile> files}) parseGeneratedProjectJson(
  String rawText,
  String fallbackName,
) {
  final decoded = _decodeJsonObject(rawText);
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('AI response was not a JSON object.');
  }

  final name = (decoded['projectName'] as String? ?? fallbackName).trim();
  final rawFiles = decoded['files'];
  if (rawFiles is! List || rawFiles.isEmpty) {
    throw const FormatException('AI response contained no files.');
  }

  final seenPaths = <String>{};
  final files = <ProjectFile>[];
  for (final item in rawFiles) {
    if (item is! Map<String, dynamic>) continue;
    final path = _sanitizePath(item['path'] as String? ?? '');
    final rawContent = item['content'] as String?;
    if (path.isEmpty || rawContent == null || rawContent.trim().isEmpty) {
      continue;
    }
    if (!seenPaths.add(path)) continue;
    final content = _normalizeContent(rawContent);
    final normalized = content.endsWith('\n') ? content : '$content\n';
    files.add(
      ProjectFile(
        path: path,
        content: normalized,
        unmappableCount: countUnmappableChars(normalized),
        included: true,
      ),
    );
  }

  if (files.isEmpty) {
    throw const FormatException('No valid code files returned by AI.');
  }

  return (name: name.isEmpty ? fallbackName : name, files: files);
}

String parseGeneratedSnippet(String rawText) {
  final stripped = _stripCodeFences(rawText);
  final norm = _normalizeContent(stripped);
  return norm.endsWith('\n') ? norm : '$norm\n';
}

String buildProjectPrompt({
  required String topic,
  required AiProjectSize size,
}) {
  final (fileTarget, detailNote) = switch (size) {
    AiProjectSize.quick => (
        '3 to 4 files (~60-110 lines each)',
        'Keep it clean and modular.'
      ),
    AiProjectSize.standard => (
        '6 to 9 files (~80-140 lines each)',
        'Include folders like src/, core/, utils/, tests/ and realistic helper functions.'
      ),
    AiProjectSize.marathon => (
        '10 to 14 files (~100-170 lines each)',
        'Include nested folders (src/, services/, models/, utils/, tests/), realistic classes, helpers, edge-case handling, and thorough unit tests so it takes hours to type.'
      ),
  };

  return '''Generate a realistic multi-file software project for: "$topic".
Return ONLY valid JSON with this exact schema:
{
  "projectName": "short-kebab-case-name",
  "files": [
    { "path": "relative/folder/file.ext", "content": "full file source code" }
  ]
}

Rules:
- Generate $fileTarget.
- $detailNote
- Use strictly ASCII characters in all paths and file contents (no emojis or smart quotes).
- Use \\n line endings.
- It does not need external build tooling setup unless helpful, focus on realistic readable source code and tests.''';
}

String buildNextFeaturePrompt({
  required String projectName,
  required List<String> existingPaths,
  String? hint,
}) {
  final list = existingPaths.take(40).join('\n- ');
  final focus = (hint != null && hint.trim().isNotEmpty)
      ? 'Feature focus: "${hint.trim()}".'
      : 'Pick a natural next feature, middleware, CLI subcommand, or test suite that complements the existing files.';
  return '''You are extending an existing project named "$projectName".
Existing files:
- $list

$focus
Return ONLY valid JSON with this exact schema:
{
  "projectName": "$projectName",
  "files": [
    { "path": "new/relative/file.ext", "content": "full file source code" }
  ]
}

Rules:
- Generate 3 to 5 brand-new files (~90-150 lines each) that do NOT collide with any existing file path above.
- Use strictly ASCII characters and \\n line endings.''';
}

String buildContinueFilePrompt({
  required String filePath,
  required String contentUpToCursor,
  String? instruction,
}) {
  final tail = contentUpToCursor.length > 3500
      ? contentUpToCursor.substring(contentUpToCursor.length - 3500)
      : contentUpToCursor;
  final goal = (instruction != null && instruction.trim().isNotEmpty)
      ? 'Instruction: ${instruction.trim()}'
      : 'Continue naturally with the next realistic functions, handlers, or tests.';
  return '''Continue writing the file "$filePath" starting right after the snippet below.
$goal

Existing code before cursor:
```
$tail
```

Rules:
- Output ONLY the new code to append (40 to 90 lines).
- Do NOT repeat any existing lines from above.
- Do NOT wrap in markdown code fences.
- Use strictly ASCII characters.''';
}
