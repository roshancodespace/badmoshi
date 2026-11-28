import 'dart:math';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/ai_models.dart';
import 'widgets/m3e_button.dart';
import 'widgets/m3e_button_group.dart';

String _maskApiKey(String key) {
  final k = key.trim();
  if (k.length <= 10) return '••••••';
  return '${k.substring(0, 6)}••••••${k.substring(k.length - 4)}';
}

void showApiKeysSheet(
  BuildContext context,
  AppState state, {
  AiProvider? initialProvider,
}) {
  var provider = initialProvider ?? state.config.aiProvider;
  final inputCtrl = TextEditingController();

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        final cs = Theme.of(context).colorScheme;
        final cfg = state.config;
        final rawKeys = provider == AiProvider.gemini
            ? cfg.geminiApiKeys
            : cfg.groqApiKeys;
        final keys = parseKeyList(rawKeys);

        Future<void> saveKeys(List<String> next) async {
          final joined = next.join('\n');
          await state.updateConfig(
            provider == AiProvider.gemini
                ? cfg.copyWith(geminiApiKeys: joined)
                : cfg.copyWith(groqApiKeys: joined),
          );
          setModalState(() {});
        }

        Future<void> addFromText(String text) async {
          final incoming = parseKeyList(text);
          if (incoming.isEmpty) return;
          final merged = <String>[...keys];
          for (final k in incoming) {
            if (!merged.contains(k)) merged.add(k);
          }
          inputCtrl.clear();
          await saveKeys(merged);
        }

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
                  Text(
                    'API key failover stack',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Keys run in order. If #1 hits quota or errors, it automatically rotates to #2, #3…',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  M3eButtonGroup<AiProvider>.single(
                    connected: true,
                    items: const [
                      M3eGroupItem(
                        value: AiProvider.gemini,
                        label: 'Gemini',
                        icon: CupertinoIcons.sparkles,
                      ),
                      M3eGroupItem(
                        value: AiProvider.groq,
                        label: 'Groq',
                        icon: CupertinoIcons.bolt_fill,
                      ),
                    ],
                    selected: provider,
                    onChanged: (v) {
                      if (v != null) setModalState(() => provider = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: inputCtrl,
                          decoration: InputDecoration(
                            labelText: provider == AiProvider.gemini
                                ? 'Add Gemini key(s)'
                                : 'Add Groq key(s)',
                            hintText: 'Paste 1 or multiple keys',
                            isDense: true,
                          ),
                          onSubmitted: addFromText,
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: 'Paste from clipboard',
                        icon: const Icon(CupertinoIcons.doc_on_clipboard, size: 18),
                        onPressed: () async {
                          final clip = await Clipboard.getData(
                            Clipboard.kTextPlain,
                          );
                          final text = clip?.text ?? '';
                          if (text.trim().isNotEmpty) {
                            await addFromText(text);
                          }
                        },
                      ),
                      const SizedBox(width: 4),
                      M3eButton.filled(
                        size: M3eButtonSize.small,
                        label: 'Add',
                        onPressed: () => addFromText(inputCtrl.text),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (keys.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        'No ${provider == AiProvider.gemini ? 'Gemini' : 'Groq'} keys stacked yet.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    )
                  else
                    Column(
                      children: [
                        for (var i = 0; i < keys.length; i++)
                          Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: i == 0
                                        ? cs.primaryContainer
                                        : cs.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    i == 0 ? '#1 Primary' : '#${i + 1}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: i == 0
                                          ? cs.onPrimaryContainer
                                          : cs.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _maskApiKey(keys[i]),
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (i > 0)
                                  IconButton(
                                    tooltip: 'Make primary',
                                    icon: Icon(
                                      CupertinoIcons.arrow_up_circle,
                                      size: 18,
                                      color: cs.primary,
                                    ),
                                    onPressed: () {
                                      final next = List<String>.from(keys);
                                      final picked = next.removeAt(i);
                                      next.insert(0, picked);
                                      saveKeys(next);
                                    },
                                  ),
                                IconButton(
                                  tooltip: 'Remove key',
                                  icon: Icon(
                                    CupertinoIcons.trash,
                                    size: 17,
                                    color: cs.error,
                                  ),
                                  onPressed: () {
                                    final next = List<String>.from(keys)
                                      ..removeAt(i);
                                    saveKeys(next);
                                  },
                                ),
                              ],
                            ),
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

void showAiProjectSheet(BuildContext context, AppState state) {
  final promptCtrl = TextEditingController();
  var size = AiProjectSize.marathon;
  String? modalError;

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        final cs = Theme.of(context).colorScheme;
        final cfg = state.config;
        final geminiCount = parseKeyList(cfg.geminiApiKeys).length;
        final groqCount = parseKeyList(cfg.groqApiKeys).length;
        final totalKeys = geminiCount + groqCount;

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
                          'AI project generator',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      M3eButton.tonal(
                        size: M3eButtonSize.small,
                        icon: CupertinoIcons.shuffle,
                        label: 'Surprise me',
                        onPressed: () {
                          final idea = surpriseProjectIdeas[
                              Random().nextInt(surpriseProjectIdeas.length)];
                          setModalState(() {
                            promptCtrl.text = idea;
                            modalError = null;
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      'Generates a multi-folder codebase from scratch — no GitHub import needed. Pick Marathon to keep auto-generating new files for 4–5+ hours.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    totalKeys == 0
                        ? 'No API keys yet — add Gemini or Groq keys in Settings.'
                        : '${cfg.aiProvider == AiProvider.gemini ? 'Gemini (${cfg.geminiModel})' : 'Groq (${cfg.groqModel})'} · $totalKeys key${totalKeys == 1 ? '' : 's'} stacked',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: totalKeys == 0 ? cs.error : cs.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: promptCtrl,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'What should it build?',
                      hintText:
                          'e.g. FastAPI auth service with rate limiter & tests',
                    ),
                  ),
                  const SizedBox(height: 8),
                  M3eButtonGroup<String>.single(
                    allowDeselect: true,
                    showCheckmark: false,
                    items: const [
                      M3eGroupItem(
                        value: 'FastAPI auth service with rate limiter and tests',
                        label: 'FastAPI Auth',
                      ),
                      M3eGroupItem(
                        value: 'Go CLI log analyzer with regex filters and metrics',
                        label: 'Go Log CLI',
                      ),
                      M3eGroupItem(
                        value: 'TypeScript task queue with retries and unit tests',
                        label: 'TS Task Queue',
                      ),
                    ],
                    selected: null,
                    onChanged: (val) {
                      if (val != null) {
                        setModalState(() {
                          promptCtrl.text = val;
                          modalError = null;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  M3eButtonGroup<AiProjectSize>.single(
                    items: const [
                      M3eGroupItem(
                        value: AiProjectSize.quick,
                        label: 'Quick (3-4)',
                      ),
                      M3eGroupItem(
                        value: AiProjectSize.standard,
                        label: 'Standard (6-9)',
                      ),
                      M3eGroupItem(
                        value: AiProjectSize.marathon,
                        label: 'Marathon (4-5h+)',
                      ),
                    ],
                    selected: size,
                    onChanged: (v) {
                      if (v != null) setModalState(() => size = v);
                    },
                  ),
                  if (modalError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      modalError!,
                      style: TextStyle(fontSize: 12.5, color: cs.error),
                    ),
                  ],
                  const SizedBox(height: 14),
                  M3eButton.filled(
                    size: M3eButtonSize.medium,
                    icon: CupertinoIcons.sparkles,
                    label: state.aiBusy ? 'Generating…' : 'Generate project',
                    onPressed: state.aiBusy || totalKeys == 0
                        ? null
                        : () async {
                            final topic = promptCtrl.text.trim().isEmpty
                                ? surpriseProjectIdeas[Random()
                                    .nextInt(surpriseProjectIdeas.length)]
                                : promptCtrl.text.trim();
                            setModalState(() => modalError = null);
                            try {
                              final summary = await state.generateProjectWithAi(
                                topic: topic,
                                size: size,
                              );
                              if (!context.mounted) return;
                              Navigator.pop(ctx);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Generated $summary'),
                                  duration: const Duration(seconds: 3),
                                ),
                              );
                            } catch (e) {
                              setModalState(() {
                                modalError = e
                                    .toString()
                                    .replaceFirst('Exception: ', '')
                                    .replaceFirst('StateError: ', '');
                              });
                            }
                          },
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

void showAiContinueSheet(BuildContext context, AppState state) {
  final active = state.mirror.active;
  final instrCtrl = TextEditingController();
  String? modalError;

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        final cs = Theme.of(context).colorScheme;
        final fileName =
            active == null ? 'No open file' : active.path.split('/').last;
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              18,
              0,
              18,
              MediaQuery.of(ctx).viewInsets.bottom + 18,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Continue open file',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    active == null
                        ? 'Open any code file in VS Code on your computer first. This reads what is already in that file up to your cursor and writes 40–90 new lines to continue it.'
                        : 'Reads $fileName up to your cursor and writes 40–90 new lines right from where you left off — no project import needed.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: instrCtrl,
                  decoration: const InputDecoration(
                    labelText: 'What to add next (optional)',
                    hintText: 'e.g. add error handling and unit tests',
                  ),
                ),
                const SizedBox(height: 8),
                M3eButtonGroup<String>.single(
                  allowDeselect: true,
                  showCheckmark: false,
                  items: const [
                    M3eGroupItem(
                      value: 'Add unit tests covering edge cases',
                      label: 'Unit tests',
                    ),
                    M3eGroupItem(
                      value: 'Add input validation, error handling, and retries',
                      label: 'Error handling',
                    ),
                    M3eGroupItem(
                      value: 'Add helper functions and logging',
                      label: 'Helpers & logs',
                    ),
                  ],
                  selected: null,
                  onChanged: (val) {
                    if (val != null) {
                      setModalState(() => instrCtrl.text = val);
                    }
                  },
                ),
                if (modalError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    modalError!,
                    style: TextStyle(fontSize: 12.5, color: cs.error),
                  ),
                ],
                const SizedBox(height: 14),
                M3eButton.filled(
                  size: M3eButtonSize.medium,
                  icon: CupertinoIcons.sparkles,
                  label: state.aiBusy ? 'Generating…' : 'Generate continuation',
                  onPressed: active == null || state.aiBusy
                      ? null
                      : () async {
                          setModalState(() => modalError = null);
                          try {
                            final used = await state.continueOpenFileWithAi(
                              instruction: instrCtrl.text,
                            );
                            if (!context.mounted) return;
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content:
                                    Text('Queued continuation via $used'),
                                duration: const Duration(seconds: 3),
                              ),
                            );
                          } catch (e) {
                            setModalState(() {
                              modalError = e
                                  .toString()
                                  .replaceFirst('Exception: ', '')
                                  .replaceFirst('StateError: ', '');
                            });
                          }
                        },
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

void showNextFeatureSheet(BuildContext context, AppState state) {
  final hintCtrl = TextEditingController();
  String? modalError;

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        final cs = Theme.of(context).colorScheme;
        final proj = state.project;
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              18,
              0,
              18,
              MediaQuery.of(ctx).viewInsets.bottom + 18,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Extend queue (Next feature)',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'Generates 3–5 brand-new files that fit "${proj?.label ?? 'your project'}" (like tests, middleware, or CLI tools) and appends them to the typing queue without resetting progress.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: hintCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Feature focus (optional)',
                    hintText: 'e.g. add caching layer & unit tests',
                  ),
                ),
                const SizedBox(height: 8),
                M3eButtonGroup<String>.single(
                  allowDeselect: true,
                  showCheckmark: false,
                  items: const [
                    M3eGroupItem(
                      value: 'Unit tests and fixtures for existing modules',
                      label: '+ Unit tests',
                    ),
                    M3eGroupItem(
                      value: 'Caching, metrics, and health check endpoints',
                      label: '+ Cache & metrics',
                    ),
                    M3eGroupItem(
                      value: 'CLI subcommands, config loader, and README',
                      label: '+ CLI & config',
                    ),
                  ],
                  selected: null,
                  onChanged: (val) {
                    if (val != null) {
                      setModalState(() => hintCtrl.text = val);
                    }
                  },
                ),
                if (modalError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    modalError!,
                    style: TextStyle(fontSize: 12.5, color: cs.error),
                  ),
                ],
                const SizedBox(height: 14),
                M3eButton.filled(
                  size: M3eButtonSize.medium,
                  icon: CupertinoIcons.plus_circle,
                  label: state.aiBusy ? 'Generating…' : 'Add 3–5 files to queue',
                  onPressed: proj == null || state.aiBusy
                      ? null
                      : () async {
                          setModalState(() => modalError = null);
                          try {
                            final count = await state.extendProjectWithAi(
                              hint: hintCtrl.text,
                            );
                            if (!context.mounted) return;
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  count > 0
                                      ? 'Added $count new files to queue'
                                      : 'No new files added',
                                ),
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          } catch (e) {
                            setModalState(() {
                              modalError = e
                                  .toString()
                                  .replaceFirst('Exception: ', '')
                                  .replaceFirst('StateError: ', '');
                            });
                          }
                        },
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

