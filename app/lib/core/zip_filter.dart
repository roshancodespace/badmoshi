import 'dart:convert';
import 'keymap.dart';

class RawZipEntry {
  final String path;
  final List<int> bytes;

  const RawZipEntry({required this.path, required this.bytes});
}

class ProjectFile {
  final String path;
  final String content;
  final int unmappableCount;
  bool included;

  ProjectFile({
    required this.path,
    required this.content,
    required this.unmappableCount,
    this.included = true,
  });

  int get lineCount => content.isEmpty ? 0 : '\n'.allMatches(content).length + 1;
  int get charCount => content.length;

  Map<String, dynamic> toJson() => {
        'path': path,
        'content': content,
        'unmappableCount': unmappableCount,
        'included': included,
      };

  static ProjectFile fromJson(Map<String, dynamic> json) => ProjectFile(
        path: json['path'] as String? ?? '',
        content: json['content'] as String? ?? '',
        unmappableCount: json['unmappableCount'] as int? ?? 0,
        included: json['included'] as bool? ?? true,
      );
}

class AutomationProgress {
  final Set<String> completedPaths;
  final Map<String, int> fileOffsets;
  final int elapsedActiveSec;

  const AutomationProgress({
    this.completedPaths = const {},
    this.fileOffsets = const {},
    this.elapsedActiveSec = 0,
  });

  Map<String, dynamic> toJson() => {
        'completedPaths': completedPaths.toList(),
        'fileOffsets': fileOffsets,
        'elapsedActiveSec': elapsedActiveSec,
      };

  static AutomationProgress fromJson(Map<String, dynamic> json) {
    final completed = (json['completedPaths'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .toSet();
    final rawOffsets = json['fileOffsets'] as Map<String, dynamic>? ?? const {};
    final offsets = <String, int>{};
    for (final entry in rawOffsets.entries) {
      if (entry.value is int) {
        offsets[entry.key] = entry.value as int;
      }
    }
    return AutomationProgress(
      completedPaths: completed,
      fileOffsets: offsets,
      elapsedActiveSec: json['elapsedActiveSec'] as int? ?? 0,
    );
  }
}

class ZipImportResult {
  final List<ProjectFile> files;
  final int skippedBinaryCount;
  final int excludedByDefaultCount;

  const ZipImportResult({
    required this.files,
    required this.skippedBinaryCount,
    required this.excludedByDefaultCount,
  });
}

const List<String> defaultExcludedSegments = [
  '.git',
  '.github',
  '.gitlab',
  '.svn',
  '.hg',
  '.husky',
  'node_modules',
  '.next',
  '.nuxt',
  '.svelte-kit',
  '.astro',
  '.turbo',
  '.parcel-cache',
  '.cache',
  'bower_components',
  '.yarn',
  '.pnpm-store',
  'coverage',
  '.nyc_output',
  'build',
  'dist',
  'out',
  'target',
  'bin',
  'obj',
  '.dart_tool',
  '.fvm',
  'ephemeral',
  '.symlinks',
  'Pods',
  'DerivedData',
  '.gradle',
  '.idea',
  '.vscode',
  '.vs',
  '__pycache__',
  '.venv',
  'venv',
  '.pytest_cache',
  '.mypy_cache',
  '.ruff_cache',
  '.tox',
  '.eggs',
  'htmlcov',
  'vendor',
  'cmake-build-debug',
  'cmake-build-release',
];

const Set<String> _defaultExcludedFiles = {
  '.DS_Store',
  'Thumbs.db',
  'desktop.ini',
  '.gitattributes',
  '.gitmodules',
  '.editorconfig',
  'package-lock.json',
  'pnpm-lock.yaml',
  'yarn.lock',
  'bun.lockb',
  'bun.lock',
  'pubspec.lock',
  'Podfile.lock',
  'Cargo.lock',
  'poetry.lock',
  'Pipfile.lock',
  'composer.lock',
  'Gemfile.lock',
  'uv.lock',
  'LICENSE',
  'LICENSE.md',
  'LICENSE.txt',
  'generated_plugin_registrant.dart',
};

const List<String> _defaultExcludedSuffixes = [
  '.min.js',
  '.min.css',
  '.js.map',
  '.css.map',
  '.bundle.js',
  '.chunk.js',
  '.g.dart',
  '.freezed.dart',
  '.mocks.dart',
  '.log',
];

const Set<String> _binaryExtensions = {
  '.png', '.jpg', '.jpeg', '.gif', '.webp', '.ico', '.svgz',
  '.pdf', '.zip', '.gz', '.tar', '.7z', '.rar',
  '.exe', '.dll', '.so', '.dylib', '.class', '.jar', '.apk', '.aab',
  '.woff', '.woff2', '.ttf', '.otf', '.eot',
  '.mp3', '.mp4', '.wav', '.ogg', '.webm',
  '.db', '.sqlite', '.lockb',
};

String _normalizeEntryPath(String raw) {
  var p = raw.trim().replaceAll('\\', '/');
  while (p.startsWith('./')) {
    p = p.substring(2);
  }
  while (p.startsWith('/')) {
    p = p.substring(1);
  }
  return p;
}

List<RawZipEntry> stripCommonWrapper(List<RawZipEntry> entries) {
  if (entries.isEmpty) return entries;
  String? sharedRoot;
  for (final e in entries) {
    final slash = e.path.indexOf('/');
    if (slash <= 0) return entries;
    final top = e.path.substring(0, slash);
    sharedRoot ??= top;
    if (sharedRoot != top) return entries;
  }
  if (sharedRoot == null) return entries;
  final prefixLen = sharedRoot.length + 1;
  return entries
      .map((e) => RawZipEntry(path: e.path.substring(prefixLen), bytes: e.bytes))
      .where((e) => e.path.isNotEmpty)
      .toList();
}

bool isDefaultExcludedPath(String posixPath) {
  final parts = posixPath.split('/');
  for (var i = 0; i < parts.length - 1; i++) {
    if (defaultExcludedSegments.contains(parts[i])) return true;
  }
  final name = parts.last;
  if (defaultExcludedSegments.contains(name)) return true;
  if (_defaultExcludedFiles.contains(name)) return true;
  final lower = name.toLowerCase();
  for (final suffix in _defaultExcludedSuffixes) {
    if (lower.endsWith(suffix)) return true;
  }
  final dot = name.lastIndexOf('.');
  if (dot != -1) {
    final ext = name.substring(dot).toLowerCase();
    if (_binaryExtensions.contains(ext)) return true;
  }
  return false;
}

bool isLikelyBinaryBytes(List<int> bytes) {
  final sampleLen = bytes.length < 4096 ? bytes.length : 4096;
  for (var i = 0; i < sampleLen; i++) {
    if (bytes[i] == 0) return true;
  }
  return false;
}

ZipImportResult processZipEntries(List<RawZipEntry> rawEntries) {
  final normalized = <RawZipEntry>[];
  for (final e in rawEntries) {
    final p = _normalizeEntryPath(e.path);
    if (p.isEmpty || p.endsWith('/')) continue;
    if (p.split('/').contains('..')) continue;
    normalized.add(RawZipEntry(path: p, bytes: e.bytes));
  }

  final stripped = stripCommonWrapper(normalized);
  final files = <ProjectFile>[];
  var skippedBinary = 0;
  var excludedDefault = 0;

  for (final entry in stripped) {
    final defaultExcluded = isDefaultExcludedPath(entry.path);
    if (isLikelyBinaryBytes(entry.bytes)) {
      skippedBinary++;
      continue;
    }

    String decoded;
    try {
      decoded = utf8.decode(entry.bytes);
    } catch (_) {
      skippedBinary++;
      continue;
    }

    final text = decoded.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    if (defaultExcluded) {
      excludedDefault++;
    }
    files.add(
      ProjectFile(
        path: entry.path,
        content: text,
        unmappableCount: countUnmappableChars(text),
        included: !defaultExcluded,
      ),
    );
  }

  files.sort((a, b) => a.path.compareTo(b.path));
  return ZipImportResult(
    files: files,
    skippedBinaryCount: skippedBinary,
    excludedByDefaultCount: excludedDefault,
  );
}

void setFolderIncluded(List<ProjectFile> files, String folderPrefix, bool included) {
  final prefix = folderPrefix.endsWith('/') ? folderPrefix : '$folderPrefix/';
  for (final f in files) {
    if (f.path.startsWith(prefix)) {
      f.included = included;
    }
  }
}

/// Decodes raw bytes from a picked single source file, rejecting binary files.
String decodeSingleSourceBytes(List<int> bytes) {
  if (isLikelyBinaryBytes(bytes)) {
    throw const FormatException('Selected file appears to be binary');
  }
  final decoded = utf8.decode(bytes);
  return decoded.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
}

