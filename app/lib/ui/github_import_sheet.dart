// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import 'widgets/m3e_button.dart';
import 'widgets/m3e_button_group.dart';

const List<({String label, String url})> _starterRepos = [
  (label: 'fastapi/fastapi', url: 'https://github.com/fastapi/fastapi'),
  (label: 'pallets/flask', url: 'https://github.com/pallets/flask'),
  (label: 'gin-gonic/gin', url: 'https://github.com/gin-gonic/gin'),
  (label: 'expressjs/express', url: 'https://github.com/expressjs/express'),
];

void showGitHubImportSheet(BuildContext context, AppState state) {
  final urlCtrl = TextEditingController();
  final branchCtrl = TextEditingController();
  String? modalError;
  var loading = false;

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setModalState) {
        final cs = Theme.of(context).colorScheme;

        String buildTargetUrl() {
          var raw = urlCtrl.text.trim();
          if (raw.isEmpty) return '';
          if (!raw.startsWith('http://') && !raw.startsWith('https://')) {
            raw = 'https://github.com/$raw';
          }
          final branch = branchCtrl.text.trim();
          if (branch.isNotEmpty && !raw.contains('/tree/')) {
            raw = raw.endsWith('/') ? '${raw}tree/$branch' : '$raw/tree/$branch';
          }
          return raw;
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
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Import GitHub repo',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      M3eButton.tonal(
                        size: M3eButtonSize.small,
                        icon: CupertinoIcons.doc_on_clipboard,
                        label: 'Paste URL',
                        onPressed: loading
                            ? null
                            : () async {
                                final clip = await Clipboard.getData(
                                  Clipboard.kTextPlain,
                                );
                                final text = clip?.text?.trim() ?? '';
                                if (text.isNotEmpty) {
                                  setModalState(() {
                                    urlCtrl.text = text;
                                    modalError = null;
                                  });
                                }
                              },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Supports full GitHub URLs, owner/repo shorthand, or /tree/branch links.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: urlCtrl,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'Repository URL or owner/repo',
                      hintText: 'https://github.com/owner/repo',
                      prefixIcon: Icon(CupertinoIcons.link),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: branchCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Branch (optional)',
                      hintText: 'Default branch (HEAD)',
                      prefixIcon: Icon(CupertinoIcons.arrow_branch),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Quick picks',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 6),
                  M3eButtonGroup<String>.single(
                    allowDeselect: true,
                    showCheckmark: false,
                    items: [
                      for (final r in _starterRepos)
                        M3eGroupItem(value: r.url, label: r.label),
                    ],
                    selected: _starterRepos
                            .any((r) => r.url == urlCtrl.text.trim())
                        ? urlCtrl.text.trim()
                        : null,
                    onChanged: (val) {
                      if (val != null) {
                        setModalState(() {
                          urlCtrl.text = val;
                          modalError = null;
                        });
                      }
                    },
                  ),
                  if (loading) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: const LinearProgressIndicator(minHeight: 4),
                    ),
                  ] else if (modalError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      modalError!,
                      style: TextStyle(fontSize: 12.5, color: cs.error),
                    ),
                  ],
                  const SizedBox(height: 14),
                  M3eButton.filled(
                    size: M3eButtonSize.medium,
                    icon: CupertinoIcons.cloud_download,
                    label: loading ? 'Fetching repository…' : 'Import repository',
                    onPressed: loading
                        ? null
                        : () async {
                            final target = buildTargetUrl();
                            if (target.isEmpty) {
                              setModalState(
                                () => modalError = 'Enter a GitHub URL first.',
                              );
                              return;
                            }
                            setModalState(() {
                              loading = true;
                              modalError = null;
                            });
                            await state.fetchGitHubRepo(target);
                            if (!context.mounted) return;
                            if (state.importError != null) {
                              setModalState(() {
                                loading = false;
                                modalError = state.importError;
                              });
                            } else {
                              Navigator.pop(ctx);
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

