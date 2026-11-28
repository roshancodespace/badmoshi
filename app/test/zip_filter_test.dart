import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:remote_coder/core/zip_filter.dart';

void main() {
  group('processZipEntries', () {
    test('strips shared GitHub wrapper folder and normalizes CRLF', () {
      final result = processZipEntries([
        RawZipEntry(path: 'repo-main/', bytes: []),
        RawZipEntry(path: 'repo-main/lib/main.dart', bytes: utf8.encode('void main() {}\r\n')),
        RawZipEntry(path: 'repo-main/README.md', bytes: utf8.encode('# Hi')),
      ]);

      expect(result.files.map((f) => f.path).toList(), ['README.md', 'lib/main.dart']);
      expect(result.files[1].content, 'void main() {}\n');
      expect(result.files.every((f) => f.included), isTrue);
    });

    test('skips binary files and excludes default directories', () {
      final result = processZipEntries([
        RawZipEntry(path: 'app/src/index.ts', bytes: utf8.encode('console.log(1);')),
        RawZipEntry(path: 'app/node_modules/pkg/a.js', bytes: utf8.encode('x')),
        RawZipEntry(path: 'app/.git/config', bytes: utf8.encode('[core]')),
        RawZipEntry(path: 'app/logo.png', bytes: [0x89, 0x50, 0x4E, 0x47, 0x00]),
      ]);

      expect(result.skippedBinaryCount, 1);
      expect(result.excludedByDefaultCount, 2);
      final included = result.files.where((f) => f.included).map((f) => f.path).toList();
      expect(included, ['src/index.ts']);
    });

    test('auto-excludes build caches, lockfiles, and minified/generated code', () {
      final result = processZipEntries([
        RawZipEntry(path: 'web/src/app.ts', bytes: utf8.encode('export const a = 1;')),
        RawZipEntry(path: 'web/.next/cache/chunk.js', bytes: utf8.encode('c')),
        RawZipEntry(path: 'web/Cargo.lock', bytes: utf8.encode('lock')),
        RawZipEntry(path: 'web/dist/app.min.js', bytes: utf8.encode('min')),
        RawZipEntry(path: 'web/lib/model.g.dart', bytes: utf8.encode('gen')),
        RawZipEntry(path: 'web/.github/workflows/ci.yml', bytes: utf8.encode('ci')),
      ]);

      expect(result.excludedByDefaultCount, 5);
      final included = result.files.where((f) => f.included).map((f) => f.path).toList();
      expect(included, ['src/app.ts']);
    });

    test('setFolderIncluded toggles all files under folder prefix', () {
      final res = processZipEntries([
        RawZipEntry(path: 'lib/a.dart', bytes: utf8.encode('a')),
        RawZipEntry(path: 'lib/b.dart', bytes: utf8.encode('b')),
        RawZipEntry(path: 'test/a_test.dart', bytes: utf8.encode('t')),
      ]);

      setFolderIncluded(res.files, 'lib', false);
      expect(res.files.where((f) => f.included).map((f) => f.path).toList(), ['test/a_test.dart']);
    });

    test('ProjectFile and AutomationProgress round-trip JSON cleanly', () {
      final file = ProjectFile(
        path: 'lib/main.dart',
        content: 'void main() {}\n',
        unmappableCount: 0,
        included: true,
      );
      final restoredFile = ProjectFile.fromJson(file.toJson());
      expect(restoredFile.path, 'lib/main.dart');
      expect(restoredFile.content, 'void main() {}\n');
      expect(restoredFile.included, isTrue);

      const prog = AutomationProgress(
        completedPaths: {'README.md'},
        fileOffsets: {'lib/main.dart': 12},
        elapsedActiveSec: 45,
      );
      final restoredProg = AutomationProgress.fromJson(prog.toJson());
      expect(restoredProg.completedPaths, {'README.md'});
      expect(restoredProg.fileOffsets['lib/main.dart'], 12);
      expect(restoredProg.elapsedActiveSec, 45);
    });

    test('decodeSingleSourceBytes normalizes line endings and rejects binary', () {
      final text = decodeSingleSourceBytes(utf8.encode('print("hi")\r\nprint("bye")\r'));
      expect(text, 'print("hi")\nprint("bye")\n');
      expect(
        () => decodeSingleSourceBytes([0x89, 0x50, 0x4E, 0x47, 0x00]),
        throwsFormatException,
      );
    });
  });
}

