// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/config.dart';
import '../core/zip_filter.dart';
import '../engine/automation_runner.dart';
import '../import/project_importer.dart';
import '../ws/ws_client.dart';
import 'ai_studio_sheet.dart';
import 'file_tree_sheet.dart';
import 'github_import_sheet.dart';
import 'live_editor_page.dart';
import 'qr_scan_sheet.dart';
import 'widgets/github_icon.dart';
import 'widgets/m3e_button.dart';
import 'widgets/m3e_button_group.dart';
import 'widgets/m3e_slider.dart';
import 'widgets/m3e_split_button.dart';
import 'widgets/minimized_player_orb.dart';
import 'widgets/workspace_status_pill.dart';

class AutoTyperView extends StatefulWidget {
  final AppState state;

  const AutoTyperView({super.key, required this.state});

  @override
  State<AutoTyperView> createState() => _AutoTyperViewState();
}

class _AutoTyperViewState extends State<AutoTyperView> {
  bool _showAdvanced = false;

  String _formatInt(int n) {
    final s = n.toString();
    final out = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
      out.write(s[i]);
    }
    return out.toString();
  }

  String _formatDuration(int totalSeconds) {
    if (totalSeconds <= 0) return '0s';
    final h = totalSeconds ~/ 3600;
    final m = (totalSeconds % 3600) ~/ 60;
    final s = totalSeconds % 60;
    if (h > 0) return '${h}h ${m}m';
    if (m > 0) return '${m}m ${s.toString().padLeft(2, '0')}s';
    return '${s}s';
  }

  void _promptGitHub(BuildContext context) {
    showGitHubImportSheet(context, widget.state);
  }

  void _promptCustomLimit(BuildContext context) {
    final controller = TextEditingController(
      text: widget.state.config.sessionLimitMinutes > 0
          ? widget.state.config.sessionLimitMinutes.toString()
          : '90',
    );
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Custom time limit'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Minutes (typing only)',
            hintText: 'e.g. 90',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final mins = int.tryParse(controller.text.trim()) ?? 0;
              widget.state.updateConfig(
                widget.state.config
                    .copyWith(sessionLimitMinutes: mins.clamp(0, 1440)),
              );
              Navigator.pop(ctx);
            },
            child: const Text('Set'),
          ),
        ],
      ),
    );
  }

  void _showSingleFileSheet(BuildContext context, {ProjectFile? editing}) {
    final nameCtrl = TextEditingController(text: editing?.path ?? 'main.py');
    final codeCtrl = TextEditingController(text: editing?.content ?? '');
    String? modalError;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final text =
              codeCtrl.text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
          final lines = text.isEmpty ? 0 : '\n'.allMatches(text).length + 1;
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                18,
                0,
                18,
                MediaQuery.of(ctx).viewInsets.bottom + 18,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            editing == null ? 'Single file' : 'Edit file',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        M3eButton.tonal(
                          size: M3eButtonSize.small,
                          icon: CupertinoIcons.doc_text,
                          label: 'File',
                          onPressed: () async {
                            try {
                              final picked = await pickSingleSourceFile();
                              if (picked != null) {
                                setModalState(() {
                                  nameCtrl.text = picked.name;
                                  codeCtrl.text = picked.content;
                                  modalError = null;
                                });
                              }
                            } catch (e) {
                              setModalState(() {
                                modalError = e
                                    .toString()
                                    .replaceFirst('FormatException: ', '');
                              });
                            }
                          },
                        ),
                        const SizedBox(width: 6),
                        M3eButton.tonal(
                          size: M3eButtonSize.small,
                          icon: CupertinoIcons.doc_on_clipboard,
                          label: 'Paste',
                          onPressed: () async {
                            final clip =
                                await Clipboard.getData(Clipboard.kTextPlain);
                            if (clip?.text != null) {
                              setModalState(() {
                                codeCtrl.text = clip!.text!;
                                modalError = null;
                              });
                            }
                          },
                        ),
                      ],
                    ),
                    if (modalError != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        modalError!,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'File name / path',
                        hintText: 'e.g. main.py or src/app.ts',
                        prefixIcon: Icon(CupertinoIcons.doc_text),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: codeCtrl,
                      minLines: 6,
                      maxLines: 11,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Code',
                        hintText: 'Pick a file above or paste code…',
                        alignLabelWithHint: true,
                      ),
                      onChanged: (_) => setModalState(() {}),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Text(
                          '${_formatInt(text.length)} chars · $lines lines',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const Spacer(),
                        M3eButton.text(
                          size: M3eButtonSize.small,
                          label: 'Cancel',
                          onPressed: () => Navigator.pop(ctx),
                        ),
                        const SizedBox(width: 8),
                        M3eButton.filled(
                          size: M3eButtonSize.medium,
                          icon: CupertinoIcons.checkmark_alt,
                          label: 'Use file',
                          onPressed: text.isEmpty
                              ? null
                              : () async {
                                  await widget.state.importPastedCode(
                                    filePath: nameCtrl.text,
                                    content: codeCtrl.text,
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _exportSession(BuildContext context) async {
    try {
      final savedName = await widget.state.exportSession();
      if (!context.mounted) return;
      if (savedName != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Exported $savedName')),
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Export failed: $e')),
      );
    }
  }

  Future<void> _importSession(BuildContext context) async {
    try {
      final restoredLabel = await widget.state.importSession();
      if (!context.mounted) return;
      if (restoredLabel != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Restored $restoredLabel')),
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Import failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final cs = Theme.of(context).colorScheme;
    final cfg = state.config;
    final proj = state.project;
    final runner = state.runner;
    final canStart =
        state.canAutomate && proj != null && proj.selectedFiles.isNotEmpty;
    final hasSavedProgress = !runner.isRunning &&
        (state.progress.completedPaths.isNotEmpty ||
            state.progress.fileOffsets.values.any((v) => v > 0));
    final showProgress = runner.phase != RunnerPhase.idle || hasSavedProgress;
    final pct = runner.totalCharsTarget > 0
        ? (runner.totalCharsTyped / runner.totalCharsTarget).clamp(0.0, 1.0)
        : 0.0;

    return SafeArea(
      bottom: false,
      child: (!state.wsConnected && !runner.isRunning)
          ? LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight - 42).clamp(0, 2000),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Auto typer',
                            style: Theme.of(context)
                                .textTheme
                                .headlineMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          if (!state.hidStatus.hasNotificationPermission) ...[
                            const SizedBox(height: 12),
                            _QuietBanner(
                              icon: CupertinoIcons.bell_fill,
                              bg: cs.primaryContainer.withValues(alpha: 0.55),
                              fg: cs.onPrimaryContainer,
                              text: 'Allow notifications for live ETA in shade',
                              actionLabel: 'Allow',
                              onAction: () =>
                                  state.hid.requestNotificationPermission(),
                            ),
                          ],
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: _UnlinkedWorkspaceView(state: state),
                      ),
                      Text(
                        'Works over local Wi-Fi · Token-protected WebSocket',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 108),
            children: [
              // Clean Top Header + Workspace Status Pill
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      'Auto typer',
                      style: Theme.of(context)
                          .textTheme
                          .headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (state.wsConnected)
                    WorkspaceStatusPill(
                      connected: true,
                      workspaceName: state.mirror.workspaceName,
                      onTap: runner.isRunning
                          ? null
                          : () => showWsConnectSheet(context, state),
                    ),
                ],
              ),
              const SizedBox(height: 16),

              if (!state.hidStatus.hasNotificationPermission) ...[
                _QuietBanner(
                  icon: CupertinoIcons.bell_fill,
                  bg: cs.primaryContainer.withValues(alpha: 0.55),
                  fg: cs.onPrimaryContainer,
                  text: 'Allow notifications for live ETA in shade',
                  actionLabel: 'Allow',
                  onAction: () => state.hid.requestNotificationPermission(),
                ),
                const SizedBox(height: 12),
              ],

              if (state.hidStatus.capsLockOn) ...[
                _QuietBanner(
                  icon: CupertinoIcons.exclamationmark_triangle_fill,
                  bg: cs.errorContainer,
                  fg: cs.onErrorContainer,
                  text: 'Host CapsLock is ON — case will invert',
                ),
                const SizedBox(height: 12),
              ],

              ...[
                // 1. Calm Hero Progress & Telemetry Surface
                _CalmSurface(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            runner.isRunning || runner.elapsedActiveSec > 0
                                ? _formatDuration(runner.elapsedActiveSec)
                                : 'Ready',
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.8,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                              color: runner.isRunning && !runner.isPaused
                                  ? cs.primary
                                  : cs.onSurface,
                            ),
                          ),
                          const Spacer(),
                          _InlineStat(
                            value:
                                runner.liveWpm > 0 ? '${runner.liveWpm}' : '—',
                            label: 'WPM',
                          ),
                          const SizedBox(width: 16),
                          _InlineStat(
                            value: runner.isRunning
                                ? _formatDuration(runner.estimatedSecondsLeft)
                                : '—',
                            label: 'LEFT',
                          ),
                        ],
                      ),
                      if (showProgress) ...[
                        const SizedBox(height: 14),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            minHeight: 6,
                            backgroundColor: cs.surfaceContainerHighest,
                            value: runner.totalCharsTarget > 0 ? pct : null,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                runner.statusText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                            if (runner.totalFiles > 0)
                              Text(
                                '${runner.currentFileIndex + 1}/${runner.totalFiles}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                  color: cs.onSurface,
                                ),
                              ),
                            if (hasSavedProgress) ...[
                              const SizedBox(width: 10),
                              GestureDetector(
                                onTap: () => state.resetSavedProgress(),
                                child: Text(
                                  'Reset',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: cs.primary,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ] else ...[
                        const SizedBox(height: 4),
                        Text(
                          proj == null
                              ? 'Load code below to start typing.'
                              : '${proj.selectedFiles.length} files queued · ~${_formatDuration(runner.estimatedSecondsLeft)} est.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 2. Project Surface (Big primary action + compact secondary pills)
                _CalmSurface(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        onTap: proj != null && !runner.isRunning
                            ? () => showFileTreeSheet(context, state)
                            : null,
                        borderRadius: BorderRadius.circular(14),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    proj == null ? 'No code loaded' : proj.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.3,
                                      color: proj == null
                                          ? cs.onSurfaceVariant
                                          : cs.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    proj == null
                                        ? 'Pick a file, zip archive, GitHub repo, or paste'
                                        : '${proj.selectedFiles.length}/${proj.allFiles.length} files · ${_formatInt(proj.totalSelectedLines)} lines · ${_formatInt(proj.totalSelectedChars)} chars',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            if (proj != null) ...[
                              IconButton(
                                tooltip: 'Inspect live editor',
                                icon: Icon(
                                  CupertinoIcons.chevron_left_slash_chevron_right,
                                  size: 18,
                                  color: cs.primary,
                                ),
                                onPressed: () => openLiveEditor(context, state),
                              ),
                              if (!runner.isRunning) ...[
                                if (proj.allFiles.length == 1)
                                  IconButton(
                                    tooltip: 'Edit file',
                                    icon: Icon(CupertinoIcons.pencil,
                                        size: 18, color: cs.primary),
                                    onPressed: () => _showSingleFileSheet(
                                      context,
                                      editing: proj.allFiles.first,
                                    ),
                                  ),
                                Icon(
                                  CupertinoIcons.chevron_right,
                                  size: 17,
                                  color: cs.onSurfaceVariant,
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                      if (proj != null &&
                          proj.selectedUnmappableChars > 0) ...[
                        const SizedBox(height: 6),
                        Text(
                          '${_formatInt(proj.selectedUnmappableChars)} non-ASCII chars will be skipped',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: cs.error,
                          ),
                        ),
                      ],
                      if (state.importing || state.aiBusy) ...[
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: const LinearProgressIndicator(minHeight: 4),
                        ),
                      ] else if (state.importError != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          state.importError!,
                          style: TextStyle(fontSize: 12.5, color: cs.error),
                        ),
                      ],
                      const SizedBox(height: 14),
                      // Big + Small button contrast row
                      Row(
                        children: [
                          Expanded(
                            child: M3eButton.tonal(
                              size: M3eButtonSize.medium,
                              icon: CupertinoIcons.doc_text,
                              label: 'Pick file',
                              onPressed: state.importing || runner.isRunning
                                  ? null
                                  : () => state.pickLocalFile(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          M3eButton.text(
                            size: M3eButtonSize.small,
                            icon: CupertinoIcons.folder_open,
                            label: 'Zip',
                            onPressed: state.importing || runner.isRunning
                                ? null
                                : () => state.pickLocalZip(),
                          ),
                          _GitHubPillButton(
                            enabled: !state.importing && !runner.isRunning,
                            onTap: () => _promptGitHub(context),
                          ),
                          M3eButton.text(
                            size: M3eButtonSize.small,
                            label: 'Paste',
                            onPressed: state.importing || runner.isRunning
                                ? null
                                : () => _showSingleFileSheet(context),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          M3eButton.tonal(
                            size: M3eButtonSize.small,
                            icon: CupertinoIcons.sparkles,
                            label: 'AI Project',
                            onPressed:
                                state.aiBusy || state.importing || runner.isRunning
                                    ? null
                                    : () => showAiProjectSheet(context, state),
                          ),
                          if (proj != null)
                            M3eButton.outlined(
                              size: M3eButtonSize.small,
                              icon: CupertinoIcons.plus_circle,
                              label: 'Next feature',
                              onPressed: state.aiBusy
                                  ? null
                                  : () => showNextFeatureSheet(context, state),
                            ),
                          if (state.wsConnected && state.mirror.active != null)
                            M3eButton.outlined(
                              size: M3eButtonSize.small,
                              icon: CupertinoIcons.wand_stars,
                              label: 'Continue file',
                              onPressed: state.aiBusy || runner.isRunning
                                  ? null
                                  : () => showAiContinueSheet(context, state),
                            ),
                        ],
                      ),
                      if (proj != null && !runner.isRunning) ...[
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerRight,
                          child: GestureDetector(
                            onTap: () => state.clearProject(),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Text(
                                'Clear project',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 3. Quiet Cadence Card (core sliders up front, advanced & session tucked cleanly)
                _CalmSurface(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Humanize typing',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium),
                                Text(
                                  'Speed variance, bursts & occasional typos',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: cfg.humanizeEnabled,
                            onChanged: (v) => state.updateConfig(
                                cfg.copyWith(humanizeEnabled: v)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      M3eButtonGroup<String>.single(
                        showCheckmark: false,
                        items: [
                          for (final p in humanizePresets)
                            M3eGroupItem(value: p.name, label: p.name),
                        ],
                        selected: cfg.matchingPresetName(),
                        onChanged: (name) {
                          if (name == null) return;
                          final preset =
                              humanizePresets.firstWhere((p) => p.name == name);
                          state.updateConfig(cfg.applyPreset(preset));
                        },
                      ),
                      const SizedBox(height: 16),
                      _SliderLabelRow(
                        label: 'Typing speed',
                        value: '${cfg.typingMinWpm}–${cfg.typingMaxWpm} WPM',
                      ),
                      M3eRangeSlider(
                        values: RangeValues(
                          cfg.typingMinWpm.toDouble().clamp(15, 120),
                          cfg.typingMaxWpm.toDouble().clamp(15, 120),
                        ),
                        min: 15,
                        max: 120,
                        divisions: 21,
                        onChanged: cfg.humanizeEnabled
                            ? (r) => state.updateConfig(
                                  cfg.copyWith(
                                    typingMinWpm: r.start.round(),
                                    typingMaxWpm: r.end.round(),
                                  ),
                                )
                            : null,
                      ),
                      const SizedBox(height: 6),
                      _SliderLabelRow(
                        label: 'Mistake rate',
                        value:
                            '${cfg.mistakeRatePct.toStringAsFixed(cfg.mistakeRatePct % 1 == 0 ? 0 : 1)}%',
                      ),
                      M3eSlider(
                        value: cfg.mistakeRatePct.clamp(0.0, 5.0),
                        min: 0,
                        max: 5,
                        divisions: 10,
                        onChanged: cfg.humanizeEnabled
                            ? (v) => state
                                .updateConfig(cfg.copyWith(mistakeRatePct: v))
                            : null,
                      ),
                      const SizedBox(height: 6),
                      _SliderLabelRow(
                        label: 'Burstiness',
                        value: '${cfg.burstinessPct}%',
                      ),
                      M3eSlider(
                        value: cfg.burstinessPct.toDouble().clamp(0, 100),
                        min: 0,
                        max: 100,
                        divisions: 20,
                        onChanged: cfg.humanizeEnabled
                            ? (v) => state.updateConfig(
                                cfg.copyWith(burstinessPct: v.round()))
                            : null,
                      ),
                      const SizedBox(height: 6),
                      _SliderLabelRow(
                        label: 'Thinking pauses',
                        value: '${cfg.thinkingPausePct}%',
                      ),
                      M3eSlider(
                        value: cfg.thinkingPausePct.toDouble().clamp(0, 100),
                        min: 0,
                        max: 100,
                        divisions: 20,
                        onChanged: cfg.humanizeEnabled
                            ? (v) => state.updateConfig(
                                cfg.copyWith(thinkingPausePct: v.round()))
                            : null,
                      ),
                      const SizedBox(height: 8),

                      // Clean bottom action row: Expand advanced + Reset defaults
                      Row(
                        children: [
                          M3eButton.tonal(
                            size: M3eButtonSize.small,
                            icon: _showAdvanced
                                ? CupertinoIcons.chevron_up
                                : CupertinoIcons.slider_horizontal_3,
                            label: _showAdvanced
                                ? 'Less'
                                : 'Breaks, heal & session',
                            onPressed: () =>
                                setState(() => _showAdvanced = !_showAdvanced),
                          ),
                          const Spacer(),
                          M3eButton.text(
                            size: M3eButtonSize.small,
                            label: 'Defaults',
                            onPressed: () => state.updateConfig(
                              const AppConfig().copyWith(
                                hostOs: cfg.hostOs,
                                spoofedName: cfg.spoofedName,
                                lastBtAddress: cfg.lastBtAddress,
                                wsUrl: cfg.wsUrl,
                                darkTheme: cfg.darkTheme,
                                seedColorValue: cfg.seedColorValue,
                              ),
                            ),
                          ),
                        ],
                      ),

                      AnimatedCrossFade(
                        duration: const Duration(milliseconds: 220),
                        sizeCurve: Curves.easeOutCubic,
                        crossFadeState: _showAdvanced
                            ? CrossFadeState.showSecond
                            : CrossFadeState.showFirst,
                        firstChild: const SizedBox.shrink(),
                        secondChild: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 16),
                            _CompactToggle(
                              title: 'File start warmup',
                              subtitle: 'Start each file slightly slower, then ramp up',
                              value: cfg.warmupSlowdown,
                              onChanged: (v) => state.updateConfig(
                                  cfg.copyWith(warmupSlowdown: v)),
                            ),
                            _CompactToggle(
                              title: 'Multi-file switching',
                              subtitle:
                                  'Rotate partially across files like a human',
                              value: cfg.interleaveFiles,
                              onChanged: (v) => state.updateConfig(
                                  cfg.copyWith(interleaveFiles: v)),
                            ),
                            _CompactToggle(
                              title: 'Casual breaks',
                              subtitle:
                                  'Every ~${cfg.casualBreakIntervalMin}m · ${(cfg.casualBreakMinSec / 60).toStringAsFixed(1)}–${(cfg.casualBreakMaxSec / 60).toStringAsFixed(1)}m pause',
                              value: cfg.casualBreaksEnabled,
                              onChanged: (v) => state.updateConfig(
                                  cfg.copyWith(casualBreaksEnabled: v)),
                            ),
                            if (cfg.casualBreaksEnabled) ...[
                              _SliderLabelRow(
                                label: 'Casual interval',
                                value: '${cfg.casualBreakIntervalMin} min',
                              ),
                              M3eSlider(
                                value: cfg.casualBreakIntervalMin
                                    .toDouble()
                                    .clamp(3, 30),
                                min: 3,
                                max: 30,
                                divisions: 27,
                                onChanged: (v) => state.updateConfig(cfg.copyWith(
                                    casualBreakIntervalMin: v.round())),
                              ),
                              _SliderLabelRow(
                                label: 'Casual duration',
                                value:
                                    '${(cfg.casualBreakMinSec / 60).toStringAsFixed(1)}–${(cfg.casualBreakMaxSec / 60).toStringAsFixed(1)} min',
                              ),
                              M3eRangeSlider(
                                values: RangeValues(
                                  cfg.casualBreakMinSec.toDouble().clamp(30, 300),
                                  cfg.casualBreakMaxSec.toDouble().clamp(30, 300),
                                ),
                                min: 30,
                                max: 300,
                                divisions: 9,
                                onChanged: (r) => state.updateConfig(
                                  cfg.copyWith(
                                    casualBreakMinSec: r.start.round(),
                                    casualBreakMaxSec: r.end.round(),
                                  ),
                                ),
                              ),
                            ],
                            _CompactToggle(
                              title: 'Deep coding breaks',
                              subtitle:
                                  'Every ~${cfg.deepBreakIntervalMin}m · ${(cfg.deepBreakMinSec / 60).round()}–${(cfg.deepBreakMaxSec / 60).round()}m long pause',
                              value: cfg.deepBreaksEnabled,
                              onChanged: (v) => state.updateConfig(
                                  cfg.copyWith(deepBreaksEnabled: v)),
                            ),
                            if (cfg.deepBreaksEnabled) ...[
                              _SliderLabelRow(
                                label: 'Deep interval',
                                value: '${cfg.deepBreakIntervalMin} min',
                              ),
                              M3eSlider(
                                value: cfg.deepBreakIntervalMin
                                    .toDouble()
                                    .clamp(15, 90),
                                min: 15,
                                max: 90,
                                divisions: 15,
                                onChanged: (v) => state.updateConfig(
                                    cfg.copyWith(deepBreakIntervalMin: v.round())),
                              ),
                              _SliderLabelRow(
                                label: 'Deep duration',
                                value:
                                    '${(cfg.deepBreakMinSec / 60).round()}–${(cfg.deepBreakMaxSec / 60).round()} min',
                              ),
                              M3eRangeSlider(
                                values: RangeValues(
                                  cfg.deepBreakMinSec.toDouble().clamp(120, 1200),
                                  cfg.deepBreakMaxSec.toDouble().clamp(120, 1200),
                                ),
                                min: 120,
                                max: 1200,
                                divisions: 18,
                                onChanged: (r) => state.updateConfig(
                                  cfg.copyWith(
                                    deepBreakMinSec: r.start.round(),
                                    deepBreakMaxSec: r.end.round(),
                                  ),
                                ),
                              ),
                            ],
                            if (cfg.casualBreaksEnabled ||
                                cfg.deepBreaksEnabled) ...[
                              _SliderLabelRow(
                                label: 'Break irregularity',
                                value: cfg.breakJitterPct == 0
                                    ? 'Fixed'
                                    : '±${cfg.breakJitterPct}%',
                              ),
                              M3eSlider(
                                value:
                                    cfg.breakJitterPct.toDouble().clamp(0, 50),
                                min: 0,
                                max: 50,
                                divisions: 10,
                                onChanged: (v) => state.updateConfig(
                                    cfg.copyWith(breakJitterPct: v.round())),
                              ),
                            ],
                            _CompactToggle(
                              title: 'Self-healing sync',
                              subtitle:
                                  'Fix stray keys, drops, and cursor drift',
                              value: cfg.selfHealEnabled,
                              onChanged: (v) => state.updateConfig(
                                  cfg.copyWith(selfHealEnabled: v)),
                            ),
                            const SizedBox(height: 10),
                            _SliderLabelRow(
                              label: 'Heal check interval',
                              value: '${cfg.healIntervalSec} s',
                            ),
                            M3eSlider(
                              value:
                                  cfg.healIntervalSec.toDouble().clamp(1, 10),
                              min: 1,
                              max: 10,
                              divisions: 9,
                              onChanged: cfg.selfHealEnabled
                                  ? (v) => state.updateConfig(
                                      cfg.copyWith(healIntervalSec: v.round()))
                                  : null,
                            ),
                            _SliderLabelRow(
                              label: 'Heal repair speed',
                              value: '${cfg.healSpeedWpm} WPM',
                            ),
                            M3eSlider(
                              value: cfg.healSpeedWpm.toDouble().clamp(15, 100),
                              min: 15,
                              max: 100,
                              divisions: 17,
                              onChanged: cfg.selfHealEnabled
                                  ? (v) => state.updateConfig(
                                      cfg.copyWith(healSpeedWpm: v.round()))
                                  : null,
                            ),
                            _SliderLabelRow(
                              label: 'File navigator speed',
                              value: '${cfg.navSpeedWpm} WPM',
                            ),
                            M3eSlider(
                              value: cfg.navSpeedWpm.toDouble().clamp(15, 90),
                              min: 15,
                              max: 90,
                              divisions: 15,
                              onChanged: cfg.humanizeEnabled
                                  ? (v) => state.updateConfig(
                                      cfg.copyWith(navSpeedWpm: v.round()))
                                  : null,
                            ),
                            const SizedBox(height: 12),
                            Text('Session limit (active time)',
                                style: Theme.of(context).textTheme.titleSmall),
                            const SizedBox(height: 8),
                            M3eButtonGroup<int>.single(
                              showCheckmark: false,
                              items: [
                                const M3eGroupItem(value: 0, label: 'Off'),
                                const M3eGroupItem(value: 60, label: '1h'),
                                const M3eGroupItem(value: 300, label: '5h'),
                                const M3eGroupItem(value: 600, label: '10h'),
                                M3eGroupItem(
                                  value: -1,
                                  label: cfg.sessionLimitMinutes > 0 &&
                                          ![60, 300, 600].contains(
                                              cfg.sessionLimitMinutes)
                                      ? '${cfg.sessionLimitMinutes}m'
                                      : 'Custom',
                                ),
                              ],
                              selected: [0, 60, 300, 600]
                                      .contains(cfg.sessionLimitMinutes)
                                  ? cfg.sessionLimitMinutes
                                  : -1,
                              onChanged: (v) {
                                if (v == null) return;
                                if (v == -1) {
                                  _promptCustomLimit(context);
                                } else {
                                  state.updateConfig(
                                      cfg.copyWith(sessionLimitMinutes: v));
                                }
                              },
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Session bundle (.rcoder)',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ),
                                M3eButton.tonal(
                                  size: M3eButtonSize.small,
                                  icon: CupertinoIcons.square_arrow_up,
                                  label: 'Export',
                                  onPressed: proj != null && !runner.isRunning
                                      ? () => _exportSession(context)
                                      : null,
                                ),
                                const SizedBox(width: 6),
                                M3eButton.text(
                                  size: M3eButtonSize.small,
                                  icon: CupertinoIcons.square_arrow_down,
                                  label: 'Import',
                                  onPressed:
                                      !state.importing && !runner.isRunning
                                          ? () => _importSession(context)
                                          : null,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),

          // Signature Music-Mini-Player Style M3E Dock
          if (state.wsConnected || runner.isRunning)
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                child: runner.isRunning
                    ? _AutomationMiniPlayer(
                        key: const ValueKey('mini_player'),
                        fileName: runner.currentFilePath?.split('/').last ??
                            'Session',
                        subtitle: runner.isPaused
                            ? 'Paused · ${(pct * 100).round()}%'
                            : '${(pct * 100).round()}% · ${_formatDuration(runner.estimatedSecondsLeft)} left',
                        progress: runner.totalCharsTarget > 0 ? pct : null,
                        isPaused: runner.isPaused,
                        canSkip: runner.totalFiles > 1,
                        onOpenInspector: () => openLiveEditor(context, state),
                        onTogglePlayPause: () => runner.isPaused
                            ? runner.resume()
                            : runner.pause(),
                        onSkip: () => runner.skipCurrentFile(),
                        onStop: () => runner.stop(),
                      )
                    : Center(
                        key: const ValueKey('idle_dock'),
                        child: M3eButton.filled(
                          size: M3eButtonSize.large,
                          elevation: 6,
                          icon: CupertinoIcons.play_fill,
                          label: !state.hidStatus.isConnected
                              ? 'Connect Bluetooth'
                              : hasSavedProgress
                                  ? 'Resume typing'
                                  : 'Start typing',
                          onPressed:
                              canStart ? () => state.startAutomation() : null,
                        ),
                      ),
              ),
            ),
        ],
      ),
    );
  }
}

class _UnlinkedWorkspaceView extends StatefulWidget {
  final AppState state;

  const _UnlinkedWorkspaceView({required this.state});

  @override
  State<_UnlinkedWorkspaceView> createState() => _UnlinkedWorkspaceViewState();
}

class _UnlinkedWorkspaceViewState extends State<_UnlinkedWorkspaceView> {
  late final TextEditingController _hostCtrl;
  late final TextEditingController _portCtrl;
  late final TextEditingController _tokenCtrl;
  late final TextEditingController _urlCtrl;
  bool _showManualForm = false;
  bool _urlMode = false;

  @override
  void initState() {
    super.initState();
    final parts = parseWsUrlParts(widget.state.config.wsUrl);
    _hostCtrl = TextEditingController(text: parts.host);
    _portCtrl = TextEditingController(text: parts.port);
    _tokenCtrl = TextEditingController(text: parts.token);
    _urlCtrl = TextEditingController(text: widget.state.config.wsUrl);
  }

  @override
  void dispose() {
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _tokenCtrl.dispose();
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _connectFromFields() async {
    final target = _urlMode
        ? _urlCtrl.text.trim()
        : buildWsUrlFromParts(
            host: _hostCtrl.text,
            port: _portCtrl.text,
            token: _tokenCtrl.text,
          );
    if (target.isEmpty) return;
    _urlCtrl.text = target;
    await widget.state.connectWs(target);
  }

  Future<void> _pasteAndTry() async {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = clip?.text?.trim() ?? '';
    if (raw.startsWith('ws://') || raw.startsWith('wss://')) {
      final parts = parseWsUrlParts(raw);
      setState(() {
        _urlCtrl.text = raw;
        _hostCtrl.text = parts.host;
        _portCtrl.text = parts.port;
        _tokenCtrl.text = parts.token;
      });
      await widget.state.connectWs(raw);
      return;
    }
    setState(() {
      _showManualForm = true;
      _urlMode = true;
      if (raw.isNotEmpty) _urlCtrl.text = raw;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final cs = Theme.of(context).colorScheme;
    final wsStatus = state.wsStatus;
    final connecting = wsStatus == WsStatus.connecting;
    final err = state.ws.errorMessage;
    final hid = state.hidStatus;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Quiet inline status summary directly on flat canvas
        Row(
          children: [
            _StatusDotText(
              active: hid.isConnected,
              text: hid.isConnected
                  ? (hid.deviceName ?? 'Bluetooth ready')
                  : 'Bluetooth unpaired',
            ),
            const SizedBox(width: 14),
            _StatusDotText(
              active: false,
              error: wsStatus == WsStatus.error,
              text: connecting
                  ? 'Connecting…'
                  : wsStatus == WsStatus.error
                      ? 'Link error'
                      : 'VS Code offline',
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Flat Editorial Hero directly on background (no card box)
        Text(
          'Link your editor',
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.9,
            height: 1.1,
            color: cs.onSurface,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Open Remote Coder in VS Code and scan the QR code or enter your local address.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
                height: 1.45,
              ),
        ),
        if (err != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: cs.errorContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              err,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: cs.onErrorContainer,
              ),
            ),
          ),
        ],
        const SizedBox(height: 28),

        // Big expressive hero button
        M3eButton.filled(
          size: M3eButtonSize.large,
          icon: CupertinoIcons.qrcode_viewfinder,
          label: connecting ? 'Connecting…' : 'Scan QR code',
          onPressed: connecting
              ? null
              : () async {
                  final scanned = await showQrScannerDialog(context);
                  if (scanned != null) {
                    await state.connectWs(scanned);
                  }
                },
        ),
        const SizedBox(height: 12),

        // Small secondary actions row
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            M3eButton.tonal(
              size: M3eButtonSize.small,
              icon: CupertinoIcons.doc_on_clipboard,
              label: 'Paste URL',
              onPressed: connecting ? null : _pasteAndTry,
            ),
            const SizedBox(width: 8),
            M3eButton.text(
              size: M3eButtonSize.small,
              icon: _showManualForm
                  ? CupertinoIcons.chevron_up
                  : CupertinoIcons.chevron_down,
              label: _showManualForm ? 'Hide manual' : 'Enter manually',
              onPressed: () =>
                  setState(() => _showManualForm = !_showManualForm),
            ),
          ],
        ),

        AnimatedCrossFade(
          duration: const Duration(milliseconds: 200),
          sizeCurve: Curves.easeOutCubic,
          crossFadeState: _showManualForm
              ? CrossFadeState.showSecond
              : CrossFadeState.showFirst,
          firstChild: const SizedBox.shrink(),
          secondChild: Padding(
            padding: const EdgeInsets.only(top: 18),
            child: _CalmSurface(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  M3eButtonGroup<bool>.single(
                    connected: true,
                    showCheckmark: false,
                    items: const [
                      M3eGroupItem(value: false, label: 'IP & Token'),
                      M3eGroupItem(value: true, label: 'ws:// URL'),
                    ],
                    selected: _urlMode,
                    onChanged: (v) {
                      if (v != null) setState(() => _urlMode = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  if (!_urlMode) ...[
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: _hostCtrl,
                            keyboardType: TextInputType.url,
                            decoration: const InputDecoration(
                              labelText: 'Local IP',
                              hintText: '192.168.1.10',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 1,
                          child: TextField(
                            controller: _portCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Port',
                              hintText: '7337',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _tokenCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Token',
                        hintText: 'Paste pairing token',
                        isDense: true,
                      ),
                    ),
                  ] else ...[
                    TextField(
                      controller: _urlCtrl,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'WebSocket URL',
                        hintText: 'ws://192.168.1.10:7337/ws?token=...',
                        isDense: true,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  M3eButton.tonal(
                    size: M3eButtonSize.medium,
                    icon: CupertinoIcons.bolt_fill,
                    label: connecting ? 'Connecting…' : 'Connect',
                    onPressed: connecting ? null : _connectFromFields,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CalmSurface extends StatelessWidget {
  final EdgeInsetsGeometry padding;
  final Widget child;

  const _CalmSurface({required this.padding, required this.child});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}

class _QuietBanner extends StatelessWidget {
  final IconData icon;
  final Color bg;
  final Color fg;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _QuietBanner({
    required this.icon,
    required this.bg,
    required this.fg,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            M3eButton.filled(
              size: M3eButtonSize.small,
              label: actionLabel!,
              onPressed: onAction,
            ),
        ],
      ),
    );
  }
}

class _StatusDotText extends StatelessWidget {
  final bool active;
  final bool error;
  final String text;

  const _StatusDotText({
    required this.active,
    this.error = false,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dotColor = error
        ? cs.error
        : active
            ? cs.primary
            : cs.outline;
    return Flexible(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(shape: BoxShape.circle, color: dotColor),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: error ? cs.error : cs.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineStat extends StatelessWidget {
  final String value;
  final String label;

  const _InlineStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: cs.onSurface,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.9,
            color: cs.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _CompactToggle extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _CompactToggle({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _GitHubPillButton extends StatelessWidget {
  final bool enabled;
  final VoidCallback onTap;

  const _GitHubPillButton({required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = enabled
        ? cs.primary
        : cs.onSurfaceVariant.withValues(alpha: 0.45);
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(999),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GitHubIcon(size: 14, color: fg),
            const SizedBox(width: 6),
            Text(
              'GitHub',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SliderLabelRow extends StatelessWidget {
  final String label;
  final String value;

  const _SliderLabelRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: cs.primary,
          ),
        ),
      ],
    );
  }
}

class _AutomationMiniPlayer extends StatelessWidget {
  final String fileName;
  final String subtitle;
  final double? progress;
  final bool isPaused;
  final bool canSkip;
  final VoidCallback onOpenInspector;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onSkip;
  final VoidCallback onStop;

  const _AutomationMiniPlayer({
    super.key,
    required this.fileName,
    required this.subtitle,
    required this.progress,
    required this.isPaused,
    required this.canSkip,
    required this.onOpenInspector,
    required this.onTogglePlayPause,
    required this.onSkip,
    required this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerHigh,
      elevation: 4,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: onOpenInspector,
                borderRadius: BorderRadius.circular(20),
                child: Row(
                  children: [
                    M3eScallopedOrb(
                      size: 42,
                      progress: progress,
                      spinning: !isPaused,
                      fillColor: isPaused
                          ? cs.surfaceContainerHighest
                          : cs.primaryContainer,
                      progressColor: isPaused ? cs.outline : cs.primary,
                      child: Icon(
                        CupertinoIcons.chevron_left_slash_chevron_right,
                        size: 13,
                        color: isPaused
                            ? cs.onSurfaceVariant
                            : cs.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            fileName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              color: cs.onSurface,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            M3eSplitActionRow(
              expand: false,
              height: 40,
              items: [
                if (canSkip)
                  M3eActionButtonItem(
                    icon: CupertinoIcons.forward_end_fill,
                    label: '',
                    onTap: onSkip,
                  ),
                M3eActionButtonItem(
                  icon: isPaused
                      ? CupertinoIcons.play_fill
                      : CupertinoIcons.pause_fill,
                  label: '',
                  primary: true,
                  onTap: onTogglePlayPause,
                ),
                M3eActionButtonItem(
                  icon: CupertinoIcons.stop_fill,
                  label: '',
                  onTap: onStop,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
