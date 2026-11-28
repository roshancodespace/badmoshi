// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/zip_filter.dart';
import 'widgets/m3e_button.dart';

void showFileTreeSheet(BuildContext context, AppState state) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _FileTreeScreen(state: state),
    ),
  );
}

class _TreeFolder {
  final String name;
  final String path;
  final Map<String, _TreeFolder> folders = {};
  final List<ProjectFile> files = [];

  _TreeFolder(this.name, this.path);

  int totalCount = 0;
  int selectedCount = 0;

  void finalizeCounts() {
    var total = files.length;
    var sel = files.where((f) => f.included).length;
    for (final sub in folders.values) {
      sub.finalizeCounts();
      total += sub.totalCount;
      sel += sub.selectedCount;
    }
    totalCount = total;
    selectedCount = sel;
  }
}

sealed class _VisibleRow {
  final int depth;
  const _VisibleRow(this.depth);
}

class _FolderRow extends _VisibleRow {
  final _TreeFolder folder;
  final bool expanded;
  const _FolderRow(super.depth, this.folder, this.expanded);
}

class _FileRow extends _VisibleRow {
  final ProjectFile file;
  final String displayName;
  const _FileRow(super.depth, this.file, this.displayName);
}

_TreeFolder _buildTree(List<ProjectFile> files) {
  final root = _TreeFolder('', '');
  for (final f in files) {
    final parts = f.path.split('/');
    var node = root;
    for (var i = 0; i < parts.length - 1; i++) {
      final dir = parts[i];
      final subPath = node.path.isEmpty ? dir : '${node.path}/$dir';
      node = node.folders.putIfAbsent(dir, () => _TreeFolder(dir, subPath));
    }
    node.files.add(f);
  }
  root.finalizeCounts();
  return root;
}

void _flattenVisible(
  _TreeFolder node,
  int depth,
  Set<String> expandedDirs,
  bool forceExpandAll,
  List<_VisibleRow> out,
) {
  final subDirs = node.folders.values.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  for (final dir in subDirs) {
    final isOpen = forceExpandAll || expandedDirs.contains(dir.path);
    out.add(_FolderRow(depth, dir, isOpen));
    if (isOpen) {
      _flattenVisible(dir, depth + 1, expandedDirs, forceExpandAll, out);
    }
  }
  final sortedFiles = List<ProjectFile>.from(node.files)
    ..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
  for (final f in sortedFiles) {
    final slash = f.path.lastIndexOf('/');
    final name = slash == -1 ? f.path : f.path.substring(slash + 1);
    out.add(_FileRow(depth, f, name));
  }
}

void _collectAllDirPaths(_TreeFolder node, Set<String> out) {
  for (final sub in node.folders.values) {
    out.add(sub.path);
    _collectAllDirPaths(sub, out);
  }
}

class _FileTreeScreen extends StatefulWidget {
  final AppState state;

  const _FileTreeScreen({required this.state});

  @override
  State<_FileTreeScreen> createState() => _FileTreeScreenState();
}

class _FileTreeScreenState extends State<_FileTreeScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final Set<String> _expanded = {};
  bool _initializedExpanded = false;
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _initExpandedIfNeeded(_TreeFolder root) {
    if (_initializedExpanded) return;
    _initializedExpanded = true;
    // Open top-level folders that actually have active code files so junk stays collapsed.
    for (final sub in root.folders.values) {
      if (sub.selectedCount > 0) {
        _expanded.add(sub.path);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        final project = widget.state.project;
        if (project == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Project files')),
            body: const Center(child: Text('No project imported.')),
          );
        }

        final q = _query.trim().toLowerCase();
        final filtered = q.isEmpty
            ? project.allFiles
            : project.allFiles
                .where((f) => f.path.toLowerCase().contains(q))
                .toList();

        final treeRoot = _buildTree(filtered);
        _initExpandedIfNeeded(treeRoot);

        final rows = <_VisibleRow>[];
        _flattenVisible(treeRoot, 0, _expanded, q.isNotEmpty, rows);

        final allDirs = <String>{};
        _collectAllDirPaths(_buildTree(project.allFiles), allDirs);
        final anyExpanded = _expanded.isNotEmpty;

        return Scaffold(
          appBar: AppBar(
            backgroundColor: cs.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  project.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(
                  '${project.selectedFiles.length} of ${project.allFiles.length} selected',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(CupertinoIcons.search),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(CupertinoIcons.xmark),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                          )
                        : null,
                    hintText: 'Search files or folders…',
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    M3eButton.tonal(
                      size: M3eButtonSize.small,
                      icon: Icons.auto_fix_high_rounded,
                      label: 'Auto-exclude junk',
                      onPressed: () => widget.state.applyDefaultExcludes(),
                    ),
                    const SizedBox(width: 8),
                    M3eButton.outlined(
                      size: M3eButtonSize.small,
                      icon: Icons.done_all_rounded,
                      label: 'Select all',
                      onPressed: () => widget.state.setAllFilesIncluded(true),
                    ),
                    const SizedBox(width: 8),
                    M3eButton.outlined(
                      size: M3eButtonSize.small,
                      icon: Icons.deselect_rounded,
                      label: 'None',
                      onPressed: () => widget.state.setAllFilesIncluded(false),
                    ),
                    if (allDirs.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      M3eButton.outlined(
                        size: M3eButtonSize.small,
                        icon: anyExpanded
                            ? Icons.unfold_less_rounded
                            : Icons.unfold_more_rounded,
                        label: anyExpanded ? 'Collapse' : 'Expand all',
                        onPressed: () => setState(() {
                          if (anyExpanded) {
                            _expanded.clear();
                          } else {
                            _expanded.addAll(allDirs);
                          }
                        }),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: rows.isEmpty
                    ? Center(
                        child: Text(
                          'No matching files',
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                        itemCount: rows.length,
                        itemBuilder: (ctx, idx) {
                          final row = rows[idx];
                          return switch (row) {
                            _FolderRow(:final depth, :final folder, :final expanded) =>
                              _buildFolderTile(context, cs, depth, folder, expanded),
                            _FileRow(:final depth, :final file, :final displayName) =>
                              _buildFileTile(context, cs, depth, file, displayName),
                          };
                        },
                      ),
              ),
              Container(
                padding: EdgeInsets.fromLTRB(
                  18,
                  14,
                  18,
                  14 + MediaQuery.of(context).padding.bottom,
                ),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLow,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${project.selectedFiles.length} files · ${project.totalSelectedLines} lines',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          if (project.selectedUnmappableChars > 0)
                            Text(
                              '${project.selectedUnmappableChars} non-ASCII chars skipped',
                              style: TextStyle(fontSize: 12, color: cs.error),
                            ),
                        ],
                      ),
                    ),
                    M3eButton.filled(
                      size: M3eButtonSize.medium,
                      icon: CupertinoIcons.checkmark_alt,
                      label: 'Done',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFolderTile(
    BuildContext context,
    ColorScheme cs,
    int depth,
    _TreeFolder folder,
    bool expanded,
  ) {
    final allSelected =
        folder.totalCount > 0 && folder.selectedCount == folder.totalCount;
    final noneSelected = folder.selectedCount == 0;
    final bool? triValue = allSelected ? true : (noneSelected ? false : null);
    final isIgnoredDefault = defaultExcludedSegments.contains(folder.name);

    return Padding(
      padding: EdgeInsets.only(left: depth * 14.0, bottom: 4),
      child: Material(
        color: expanded
            ? cs.surfaceContainerLow
            : cs.surfaceContainer.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => setState(() {
            if (expanded) {
              _expanded.remove(folder.path);
            } else {
              _expanded.add(folder.path);
            }
          }),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
            child: Row(
              children: [
                AnimatedRotation(
                  turns: expanded ? 0.25 : 0.0,
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  child: Icon(
                    CupertinoIcons.chevron_right,
                    size: 18,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  expanded
                      ? CupertinoIcons.folder_open
                      : CupertinoIcons.folder_fill,
                  size: 20,
                  color: !noneSelected ? cs.primary : cs.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          folder.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: isIgnoredDefault && noneSelected
                                ? cs.onSurfaceVariant
                                : cs.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: !noneSelected
                              ? cs.primaryContainer
                              : cs.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${folder.selectedCount}/${folder.totalCount}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: !noneSelected
                                ? cs.onPrimaryContainer
                                : cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Checkbox(
                  tristate: true,
                  value: triValue,
                  onChanged: (_) => widget.state
                      .toggleFolderIncluded(folder.path, !allSelected),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFileTile(
    BuildContext context,
    ColorScheme cs,
    int depth,
    ProjectFile file,
    String displayName,
  ) {
    final isDone = widget.state.progress.completedPaths.contains(file.path);
    final partialOffset = widget.state.progress.fileOffsets[file.path] ?? 0;
    final partialPct = !isDone && partialOffset > 0 && file.charCount > 0
        ? (partialOffset * 100 ~/ file.charCount).clamp(1, 99)
        : 0;

    return Padding(
      padding: EdgeInsets.only(left: depth * 14.0 + 14.0, bottom: 2),
      child: Material(
        color: file.included
            ? cs.primaryContainer.withValues(alpha: 0.18)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => widget.state.toggleFileIncluded(file, !file.included),
          onLongPress: () {
            widget.state.toggleFileCompleted(file, !isDone);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  !isDone
                      ? 'Marked $displayName completed'
                      : 'Reset progress for $displayName',
                ),
                duration: const Duration(seconds: 2),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
            child: Row(
              children: [
                Icon(
                  isDone
                      ? CupertinoIcons.checkmark_circle_fill
                      : CupertinoIcons.doc_text,
                  size: 18,
                  color: isDone
                      ? cs.primary
                      : file.included
                          ? cs.primary
                          : cs.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight:
                              file.included ? FontWeight.w600 : FontWeight.w400,
                          color: file.included
                              ? cs.onSurface
                              : cs.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        file.unmappableCount > 0
                            ? '${file.lineCount} lines · ${file.unmappableCount} non-ASCII'
                            : '${file.lineCount} lines',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (isDone || partialPct > 0)
                  Container(
                    margin: const EdgeInsets.only(right: 4),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      isDone ? 'Done' : '$partialPct%',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: cs.onPrimaryContainer,
                      ),
                    ),
                  ),
                Checkbox(
                  value: file.included,
                  onChanged: (v) =>
                      widget.state.toggleFileIncluded(file, v ?? false),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
