import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../ai/ai_client.dart';
import '../core/ai_models.dart';
import '../core/config.dart';
import '../core/editor_mirror.dart';
import '../core/keymap.dart';
import '../core/session_bundle.dart';
import '../core/zip_filter.dart';
import '../engine/automation_runner.dart';
import '../hid/hid_bridge.dart';
import '../import/project_importer.dart';
import '../ws/ws_client.dart';

const List<String> spoofedNamePresets = [
  'Koder',
  'Generic Bluetooth Keyboard',
  'Logitech K380',
  'Keychron K2',
  'Dell KB216',
  'Apple Magic Keyboard',
  'Microsoft Bluetooth Keyboard',
];

class AppState extends ChangeNotifier {
  static const _configPrefKey = 'remote_coder_config_v1';
  static const _projectPrefKey = 'remote_coder_project_v1';
  static const _progressPrefKey = 'remote_coder_progress_v1';

  final HidBridge hid = HidBridge();
  final EditorMirror mirror = EditorMirror();
  final AiClient _ai = AiClient();
  late final WsClient ws = WsClient(mirror: mirror, onChanged: notifyListeners);
  late final AutomationRunner runner = AutomationRunner(
    hid: hid,
    ws: ws,
    mirror: mirror,
    getConfig: () => _config,
    isHidConnected: () => _hidStatus.isConnected,
    onProgressChanged: _persistProgress,
    onRequestExtendQueue: _autoExtendFromRunner,
  )..addListener(notifyListeners);

  AppConfig _config = const AppConfig();
  HidStatus _hidStatus = const HidStatus();
  List<BondedDevice> _bondedDevices = const [];
  ImportedProject? _project;
  AutomationProgress _progress = const AutomationProgress();
  bool _importing = false;
  bool _aiBusy = false;
  String? _importError;
  bool _autoConnectAttempted = false;
  DateTime _lastBgBtReconnect = DateTime.fromMillisecondsSinceEpoch(0);
  StreamSubscription<HidStatus>? _hidSub;

  AppConfig get config => _config;
  HidStatus get hidStatus => _hidStatus;
  List<BondedDevice> get bondedDevices => _bondedDevices;
  ImportedProject? get project => _project;
  AutomationProgress get progress => _progress;
  bool get importing => _importing;
  bool get aiBusy => _aiBusy;
  String? get importError => _importError;

  bool get wsConnected => ws.isConnected;
  WsStatus get wsStatus => ws.status;
  bool get canAutomate => _hidStatus.isConnected && ws.isConnected;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_configPrefKey);
    if (raw != null) {
      try {
        _config = AppConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {
        // Keep defaults on corrupt config.
      }
    }

    _restoreProjectAndProgress(prefs);

    _hidSub = hid.statusStream.listen(_onHidStatus);
    await refreshBtState();
    if (_hidStatus.hasBtPermissions && !_hidStatus.hasNotificationPermission) {
      unawaited(hid.requestNotificationPermission());
    }

    if (_config.autoReconnectWs && _config.wsUrl.isNotEmpty) {
      unawaited(ws.connect(_config.wsUrl, autoReconnect: true));
    }

    notifyListeners();
  }

  void _restoreProjectAndProgress(SharedPreferences prefs) {
    final rawProj = prefs.getString(_projectPrefKey);
    if (rawProj != null) {
      try {
        final map = jsonDecode(rawProj) as Map<String, dynamic>;
        final label = map['label'] as String? ?? 'Saved project';
        final rawFiles = map['files'] as List<dynamic>? ?? const [];
        final files = rawFiles
            .whereType<Map<String, dynamic>>()
            .map(ProjectFile.fromJson)
            .toList();
        _project = ImportedProject(
          label: label,
          result: ZipImportResult(
            files: files,
            skippedBinaryCount: map['skippedBinaryCount'] as int? ?? 0,
            excludedByDefaultCount: map['excludedByDefaultCount'] as int? ?? 0,
          ),
        );
      } catch (_) {
        // Ignore corrupt cached project.
      }
    }

    final rawProg = prefs.getString(_progressPrefKey);
    if (rawProg != null && _project != null) {
      try {
        _progress =
            AutomationProgress.fromJson(jsonDecode(rawProg) as Map<String, dynamic>);
        runner.restoreProgress(_progress, _project!.selectedFiles);
      } catch (_) {
        // Ignore corrupt progress.
      }
    }
  }

  Future<void> _persistProject() async {
    final prefs = await SharedPreferences.getInstance();
    final proj = _project;
    if (proj == null) {
      await prefs.remove(_projectPrefKey);
      return;
    }
    final payload = jsonEncode({
      'label': proj.label,
      'skippedBinaryCount': proj.result.skippedBinaryCount,
      'excludedByDefaultCount': proj.result.excludedByDefaultCount,
      'files': proj.allFiles.map((f) => f.toJson()).toList(),
    });
    // Guard against huge multi-MB zips overflowing SharedPreferences.
    if (payload.length <= 4 * 1024 * 1024) {
      await prefs.setString(_projectPrefKey, payload);
    }
  }

  void _persistProgress(AutomationProgress next) {
    _progress = next;
    unawaited(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_progressPrefKey, jsonEncode(next.toJson()));
    }());
  }

  Future<void> resetSavedProgress() async {
    _progress = const AutomationProgress();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_progressPrefKey);
    if (_project != null) {
      runner.restoreProgress(_progress, _project!.selectedFiles);
    }
    notifyListeners();
  }

  Future<void> refreshBondedDevices() async {
    try {
      if (!_hidStatus.hasBtPermissions || !_hidStatus.bluetoothEnabled) return;
      final next = await hid.getBondedDevices();
      final changed = next.length != _bondedDevices.length ||
          List.generate(next.length, (i) => i).any((i) =>
              next[i].address != _bondedDevices[i].address ||
              next[i].name != _bondedDevices[i].name);
      if (changed) {
        _bondedDevices = next;
        notifyListeners();
      }
    } catch (_) {
      // Ignore platform lookup errors.
    }
  }

  Future<void> refreshBtState() async {
    try {
      var status = await hid.getStatus();
      if (status.hasBtPermissions && status.bluetoothEnabled) {
        final needsRegisterOrSpoof =
            status.state == HidConnectionState.unregistered ||
            status.spoofedName != _config.spoofedName ||
            (status.adapterName != null &&
                status.adapterName != _config.spoofedName);
        if (needsRegisterOrSpoof) {
          await hid.registerHid(_config.spoofedName);
          status = await hid.getStatus();
        }
        _bondedDevices = await hid.getBondedDevices();
      }
      _onHidStatus(status);
    } catch (_) {
      // Ignore platform errors during test or unsupported environments.
    }
    notifyListeners();
  }

  void _onHidStatus(HidStatus status) {
    final wasConnected = _hidStatus.isConnected;
    _hidStatus = status;

    if (status.isConnected && status.deviceAddress != null && !wasConnected) {
      if (_config.lastBtAddress != status.deviceAddress) {
        updateConfig(_config.copyWith(lastBtAddress: status.deviceAddress));
      }
    }

    final spoofReady = status.spoofedName == _config.spoofedName &&
        (status.adapterName == null || status.adapterName == _config.spoofedName);

    if (spoofReady &&
        _config.autoConnectBt &&
        _config.lastBtAddress != null &&
        status.state == HidConnectionState.disconnected) {
      if (!_autoConnectAttempted) {
        _autoConnectAttempted = true;
        unawaited(hid.connect(_config.lastBtAddress!));
      } else if (runner.isRunning &&
          DateTime.now().difference(_lastBgBtReconnect).inSeconds >= 10) {
        _lastBgBtReconnect = DateTime.now();
        unawaited(hid.connect(_config.lastBtAddress!));
      }
    }

    notifyListeners();
  }

  Future<void> updateConfig(AppConfig next) async {
    _config = next;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_configPrefKey, jsonEncode(next.toJson()));
  }

  Future<void> setSpoofedName(String name) async {
    final clean = name.trim().isEmpty ? 'Koder' : name.trim();
    await updateConfig(_config.copyWith(spoofedName: clean));
    await hid.setSpoofedName(clean);
    await refreshBtState();
  }

  Future<void> connectToDevice(String address) async {
    await updateConfig(_config.copyWith(lastBtAddress: address));
    await hid.connect(address);
  }

  Future<void> disconnectDevice() async {
    await hid.disconnect();
  }

  Future<bool> unpairDevice(String address) async {
    if (_config.lastBtAddress == address) {
      await updateConfig(_config.copyWith(clearLastBtAddress: true));
    }
    final ok = await hid.unpair(address);
    if (ok) {
      _bondedDevices =
          _bondedDevices.where((d) => d.address != address).toList();
      notifyListeners();
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await refreshBondedDevices();
    await refreshBtState();
    return ok;
  }

  Future<void> tapHidKey(int usage, {int modifiers = 0}) async {
    if (!_hidStatus.isConnected) return;
    await hid.sendKeyTap(usage, modifiers: modifiers);
  }

  Future<void> connectWs(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return;
    await updateConfig(_config.copyWith(wsUrl: trimmed));
    await ws.connect(trimmed, autoReconnect: _config.autoReconnectWs);
  }

  Future<void> disconnectWs() async {
    await ws.disconnect();
  }

  Future<void> pickLocalZip() async {
    _importing = true;
    _importError = null;
    notifyListeners();
    try {
      final loaded = await importFromLocalZip();
      if (loaded != null) {
        _project = loaded;
        _progress = const AutomationProgress();
        await _persistProject();
        await resetSavedProgress();
      }
    } catch (e) {
      _importError = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _importing = false;
      notifyListeners();
    }
  }

  Future<void> pickLocalFile() async {
    _importing = true;
    _importError = null;
    notifyListeners();
    try {
      final loaded = await importFromSingleFile();
      if (loaded != null) {
        _project = loaded;
        _progress = const AutomationProgress();
        await _persistProject();
        await resetSavedProgress();
      }
    } catch (e) {
      _importError = e
          .toString()
          .replaceFirst('FormatException: ', '')
          .replaceFirst('Exception: ', '');
    } finally {
      _importing = false;
      notifyListeners();
    }
  }

  Future<void> fetchGitHubRepo(String url) async {
    _importing = true;
    _importError = null;
    notifyListeners();
    try {
      _project = await importFromGitHubUrl(url);
      _progress = const AutomationProgress();
      await _persistProject();
      await resetSavedProgress();
    } catch (e) {
      _importError = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _importing = false;
      notifyListeners();
    }
  }

  void toggleFileIncluded(ProjectFile file, bool included) {
    file.included = included;
    unawaited(_persistProject());
    if (_project != null && !runner.isRunning) {
      runner.restoreProgress(_progress, _project!.selectedFiles);
    }
    notifyListeners();
  }

  void toggleFolderIncluded(String folderPrefix, bool included) {
    final proj = _project;
    if (proj == null) return;
    setFolderIncluded(proj.allFiles, folderPrefix, included);
    unawaited(_persistProject());
    if (!runner.isRunning) {
      runner.restoreProgress(_progress, proj.selectedFiles);
    }
    notifyListeners();
  }

  void setAllFilesIncluded(bool included) {
    final proj = _project;
    if (proj == null) return;
    for (final f in proj.allFiles) {
      f.included = included;
    }
    unawaited(_persistProject());
    if (!runner.isRunning) {
      runner.restoreProgress(_progress, proj.selectedFiles);
    }
    notifyListeners();
  }

  void applyDefaultExcludes() {
    final proj = _project;
    if (proj == null) return;
    for (final f in proj.allFiles) {
      f.included = !isDefaultExcludedPath(f.path);
    }
    unawaited(_persistProject());
    if (!runner.isRunning) {
      runner.restoreProgress(_progress, proj.selectedFiles);
    }
    notifyListeners();
  }

  void clearProject() {
    _project = null;
    _importError = null;
    unawaited(_persistProject());
    unawaited(resetSavedProgress());
    notifyListeners();
  }

  Future<void> importPastedCode({
    required String filePath,
    required String content,
  }) async {
    _importError = null;
    _project = buildPastedProject(rawPath: filePath, rawContent: content);
    _progress = const AutomationProgress();
    await _persistProject();
    await resetSavedProgress();
    notifyListeners();
  }

  void toggleFileCompleted(ProjectFile file, bool completed) {
    final nextDone = Set<String>.from(_progress.completedPaths);
    final nextOffsets = Map<String, int>.from(_progress.fileOffsets);
    if (completed) {
      nextDone.add(file.path);
      nextOffsets[file.path] = file.charCount;
    } else {
      nextDone.remove(file.path);
      nextOffsets.remove(file.path);
    }
    _persistProgress(
      AutomationProgress(
        completedPaths: nextDone,
        fileOffsets: nextOffsets,
        elapsedActiveSec: _progress.elapsedActiveSec,
      ),
    );
    if (_project != null && !runner.isRunning) {
      runner.restoreProgress(_progress, _project!.selectedFiles);
    }
    notifyListeners();
  }

  Future<String?> exportSession() async {
    final proj = _project;
    if (proj == null) return null;
    final bytes = encodeSessionBundle(
      projectLabel: proj.label,
      projectResult: proj.result,
      progress: _progress,
      config: _config,
    );
    final slug = proj.label
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final name = '${slug.isEmpty ? "session" : slug}.rcoder';
    final ok = await exportSessionFile(bytes: bytes, suggestedName: name);
    return ok ? name : null;
  }

  Future<String?> importSession() async {
    _importing = true;
    _importError = null;
    notifyListeners();
    try {
      final bytes = await pickSessionFileBytes();
      if (bytes == null) return null;
      final bundle = decodeSessionBundle(bytes);
      _project = ImportedProject(
        label: bundle.label,
        result: bundle.projectResult,
      );
      _progress = bundle.progress;
      _config = mergeAutomationSettings(_config, bundle.automationSettings);
      await _persistProject();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_configPrefKey, jsonEncode(_config.toJson()));
      await prefs.setString(_progressPrefKey, jsonEncode(_progress.toJson()));
      runner.restoreProgress(_progress, _project!.selectedFiles);
      return bundle.label;
    } catch (e) {
      _importError = e.toString().replaceFirst('FormatException: ', '').replaceFirst('Exception: ', '');
      rethrow;
    } finally {
      _importing = false;
      notifyListeners();
    }
  }

  Future<String> generateProjectWithAi({
    required String topic,
    required AiProjectSize size,
  }) async {
    _aiBusy = true;
    _importError = null;
    notifyListeners();
    try {
      final res = await _ai.generateProject(
        config: _config,
        topic: topic,
        size: size,
      );
      _project = ImportedProject(
        label: res.data.name,
        result: ZipImportResult(
          files: res.data.files,
          skippedBinaryCount: 0,
          excludedByDefaultCount: 0,
        ),
      );
      _progress = const AutomationProgress();
      await _persistProject();
      await resetSavedProgress();
      if (size == AiProjectSize.marathon && !_config.autoExtendQueue) {
        await updateConfig(_config.copyWith(autoExtendQueue: true));
      }
      return '${res.data.files.length} files via ${res.provider.name} (#${res.keyIndex})';
    } catch (e) {
      _importError = e.toString().replaceFirst('Exception: ', '');
      rethrow;
    } finally {
      _aiBusy = false;
      notifyListeners();
    }
  }

  Future<int> extendProjectWithAi({String? hint}) async {
    final proj = _project;
    if (proj == null) return 0;
    _aiBusy = true;
    _importError = null;
    notifyListeners();
    try {
      final added = await _appendAiNextFeature(proj, hint: hint);
      return added.length;
    } catch (e) {
      _importError = e.toString().replaceFirst('Exception: ', '');
      rethrow;
    } finally {
      _aiBusy = false;
      notifyListeners();
    }
  }

  Future<List<ProjectFile>> _autoExtendFromRunner() async {
    final proj = _project;
    if (proj == null) return const [];
    return _appendAiNextFeature(proj);
  }

  Future<List<ProjectFile>> _appendAiNextFeature(
    ImportedProject proj, {
    String? hint,
  }) async {
    final existingPaths = proj.allFiles.map((f) => f.path).toList();
    final res = await _ai.generateNextFeature(
      config: _config,
      projectName: proj.label,
      existingPaths: existingPaths,
      hint: hint,
    );
    final seen = existingPaths.toSet();
    final added = res.data.files.where((f) => seen.add(f.path)).toList();
    if (added.isEmpty) return const [];

    final merged = [...proj.allFiles, ...added];
    _project = ImportedProject(
      label: proj.label,
      result: ZipImportResult(
        files: merged,
        skippedBinaryCount: proj.result.skippedBinaryCount,
        excludedByDefaultCount: proj.result.excludedByDefaultCount,
      ),
    );
    await _persistProject();
    if (runner.isRunning) {
      runner.appendActiveFiles(added);
    } else {
      runner.restoreProgress(_progress, _project!.selectedFiles);
    }
    notifyListeners();
    return added;
  }

  Future<String> continueOpenFileWithAi({String? instruction}) async {
    final active = mirror.active;
    if (active == null || active.path.isEmpty) {
      throw StateError('No active file open in VS Code.');
    }
    _aiBusy = true;
    _importError = null;
    notifyListeners();
    try {
      final rawContent = (active.content ?? '').replaceAll('\r\n', '\n');
      final cursor = active.cursorOffset.clamp(0, rawContent.length);
      final before = rawContent.substring(0, cursor);
      final after = rawContent.substring(cursor);

      final res = await _ai.continueOpenFile(
        config: _config,
        filePath: active.path,
        contentUpToCursor: before,
        instruction: instruction,
      );

      final sep = before.isEmpty || before.endsWith('\n') ? '' : '\n';
      final combined = '$before$sep${res.data}$after';
      final relPath = active.path.replaceAll('\\', '/');
      final file = ProjectFile(
        path: relPath,
        content: combined,
        unmappableCount: countUnmappableChars(combined),
        included: true,
      );
      _project = ImportedProject(
        label: relPath.split('/').last,
        result: ZipImportResult(
          files: [file],
          skippedBinaryCount: 0,
          excludedByDefaultCount: 0,
        ),
      );
      _progress = const AutomationProgress();
      await _persistProject();
      await resetSavedProgress();
      return '${res.provider.name} (#${res.keyIndex})';
    } catch (e) {
      _importError = e.toString().replaceFirst('Exception: ', '');
      rethrow;
    } finally {
      _aiBusy = false;
      notifyListeners();
    }
  }

  Future<void> startAutomation() async {
    final files = _project?.selectedFiles ?? const <ProjectFile>[];
    if (!canAutomate || files.isEmpty || runner.isRunning) return;
    if (!_hidStatus.hasNotificationPermission) {
      await hid.requestNotificationPermission();
    }
    await runner.start(files, initialProgress: _progress);
  }

  @override
  void dispose() {
    _hidSub?.cancel();
    runner.dispose();
    unawaited(ws.dispose());
    super.dispose();
  }
}
