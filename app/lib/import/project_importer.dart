import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import '../core/github_url.dart';
import '../core/keymap.dart';
import '../core/zip_filter.dart';

class ImportedProject {
  final String label;
  final ZipImportResult result;

  const ImportedProject({required this.label, required this.result});

  List<ProjectFile> get allFiles => result.files;
  List<ProjectFile> get selectedFiles => result.files.where((f) => f.included).toList();
  int get totalSelectedChars =>
      selectedFiles.fold(0, (sum, f) => sum + f.charCount);
  int get totalSelectedLines =>
      selectedFiles.fold(0, (sum, f) => sum + f.lineCount);
  int get selectedUnmappableChars =>
      selectedFiles.fold(0, (sum, f) => sum + f.unmappableCount);
}

ZipImportResult _decodeZipBytes(List<int> bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final entries = <RawZipEntry>[];
  for (final file in archive) {
    if (!file.isFile) continue;
    entries.add(RawZipEntry(path: file.name, bytes: file.content));
  }
  return processZipEntries(entries);
}

Future<ImportedProject?> importFromLocalZip() async {
  final picked = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: ['zip'],
  );
  if (picked == null) return null;

  final bytes = await picked.xFile.readAsBytes();
  final result = _decodeZipBytes(bytes);
  return ImportedProject(label: picked.name, result: result);
}

Future<ImportedProject> importFromGitHubUrl(String rawUrl) async {
  final target = parseGitHubRepoUrl(rawUrl);
  if (target == null) {
    throw Exception('Enter a valid public GitHub repository URL');
  }

  final response = await http.get(target.archiveUri).timeout(const Duration(seconds: 25));
  if (response.statusCode != 200) {
    throw Exception('GitHub download failed (HTTP ${response.statusCode})');
  }

  final result = _decodeZipBytes(response.bodyBytes);
  return ImportedProject(label: target.displayName, result: result);
}

Future<({String name, String content})?> pickSingleSourceFile() async {
  final picked = await FilePicker.pickFile(type: FileType.any);
  if (picked == null) return null;
  final bytes = await picked.xFile.readAsBytes();
  final content = decodeSingleSourceBytes(bytes);
  return (name: picked.name, content: content);
}

Future<ImportedProject?> importFromSingleFile() async {
  final picked = await pickSingleSourceFile();
  if (picked == null) return null;
  return buildPastedProject(
    rawPath: picked.name,
    rawContent: picked.content,
  );
}

ImportedProject buildPastedProject({
  required String rawPath,
  required String rawContent,
}) {
  var path = rawPath.trim().replaceAll('\\', '/');
  while (path.startsWith('./')) {
    path = path.substring(2);
  }
  while (path.startsWith('/')) {
    path = path.substring(1);
  }
  if (path.isEmpty) path = 'snippet.py';

  final cleanContent = rawContent.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final file = ProjectFile(
    path: path,
    content: cleanContent,
    unmappableCount: countUnmappableChars(cleanContent),
    included: true,
  );
  return ImportedProject(
    label: path,
    result: ZipImportResult(
      files: [file],
      skippedBinaryCount: 0,
      excludedByDefaultCount: 0,
    ),
  );
}

Future<bool> exportSessionFile({
  required Uint8List bytes,
  required String suggestedName,
}) async {
  final saved = await FilePicker.saveFile(
    fileName: suggestedName,
    bytes: bytes,
    mimeType: 'application/octet-stream',
    dialogTitle: 'Export Remote Coder Session',
  );
  return saved != null;
}

Future<Uint8List?> pickSessionFileBytes() async {
  final picked = await FilePicker.pickFile(type: FileType.any);
  if (picked == null) return null;
  return picked.xFile.readAsBytes();
}
