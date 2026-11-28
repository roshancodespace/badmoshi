import 'dart:async';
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
  List<_TreeFolder> sortedFolders = const [];
  List<ProjectFile> sortedFiles = const [];

  _TreeFolder(this.name, this.path);

  int totalCount = 0;
  int selectedCount = 0;

  /// Sorts children once when the tree is constructed, instead of on every build.
  void sortAndFinalize() {
    sortedFolders = folders.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    sortedFiles = List<ProjectFile>.from(files)
      ..sort((a, b) => a.path.toLowerCase().compareTo(b.path.toLowerCase()));
    for (final sub in sortedFolders) {
      sub.sortAndFinalize();
    }
    refreshCounts();
  }

  /// Fast O(N) integer-only count refresh when file inclusion flags change.
  void refreshCounts() {
    var total = sortedFiles.length;
    var sel = 0;
    for (final f in sortedFiles) {
      if (f.included) sel++;
    }
    for (final sub in sortedFolders) {
      sub.refreshCounts();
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
  final String extension;
  const _FileRow(super.depth, this.file, this.displayName, this.extension);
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
  root.sortAndFinalize();
  return root;
}

void _flattenVisible(
  _TreeFolder node,
  int depth,
  Set<String> expandedDirs,
  bool forceExpandAll,
  List<_VisibleRow> out,
) {
  for (final dir in node.sortedFolders) {
    final isOpen = forceExpandAll || expandedDirs.contains(dir.path);
    out.add(_FolderRow(depth, dir, isOpen));
    if (isOpen) {
      _flattenVisible(dir, depth + 1, expandedDirs, forceExpandAll, out);
    }
  }
  for (final f in node.sortedFiles) {
    final slash = f.path.lastIndexOf('/');
    final name = slash == -1 ? f.path : f.path.substring(slash + 1);
    final dot = name.lastIndexOf('.');
    final ext = dot > 0 ? name.substring(dot + 1).toLowerCase() : '';
    out.add(_FileRow(depth, f, name, ext));
  }
}

void _collectAllDirPaths(_TreeFolder node, Set<String> out) {
  for (final sub in node.sortedFolders) {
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
  Timer? _searchDebounce;
  bool _initializedExpanded = false;
  String _query = '';
  String? _extFilter;

  // Cached tree structures so 1,000+ file repos never re-parse/re-sort on every tap.
  List<ProjectFile>? _cachedSourceFiles;
  List<String> _cachedLowerPaths = const [];
  List<String> _cachedExts = const [];
  List<String> _topExtensions = const [];
  Set<String> _allDirPaths = const {};
  String? _cachedBuiltKey;
  _TreeFolder? _cachedRoot;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _ensureIndexCache(List<ProjectFile> allFiles) {
    if (identical(_cachedSourceFiles, allFiles)) return;
    _cachedSourceFiles = allFiles;
    final lowers = List<String>.filled(allFiles.length, '');
    final exts = List<String>.filled(allFiles.length, '');
    final extCounts = <String, int>{};

    for (var i = 0; i < allFiles.length; i++) {
      final p = allFiles[i].path;
      lowers[i] = p.toLowerCase();
      final slash = p.lastIndexOf('/');
      final name = slash == -1 ? p : p.substring(slash + 1);
      final dot = name.lastIndexOf('.');
      if (dot > 0) {
        final ext = name.substring(dot + 1).toLowerCase();
        exts[i] = ext;
        extCounts[ext] = (extCounts[ext] ?? 0) + 1;
      }
    }

    _cachedLowerPaths = lowers;
    _cachedExts = exts;
    final sortedExts = extCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    _topExtensions = sortedExts.take(6).map((e) => e.key).toList();

    final fullTree = _buildTree(allFiles);
    final dirs = <String>{};
    _collectAllDirPaths(fullTree, dirs);
    _allDirPaths = dirs;
    _cachedBuiltKey = null;
  }

  _TreeFolder _getTree(List<ProjectFile> allFiles, String q, String? ext) {
    _ensureIndexCache(allFiles);
    final key = '${allFiles.length}|$q|${ext ?? ''}';
    if (_cachedBuiltKey == key && _cachedRoot != null) {
      _cachedRoot!.refreshCounts();
      return _cachedRoot!;
    }

    final List<ProjectFile> filtered;
    if (q.isEmpty && ext == null) {
      filtered = allFiles;
    } else {
      filtered = <ProjectFile>[];
      for (var i = 0; i < allFiles.length; i++) {
        if (ext != null && _cachedExts[i] != ext) continue;
        if (q.isNotEmpty && !_cachedLowerPaths[i].contains(q)) continue;
        filtered.add(allFiles[i]);
      }
    }

    final root = _buildTree(filtered);
    _cachedBuiltKey = key;
    _cachedRoot = root;
    return root;
  }

  void _initExpandedIfNeeded(_TreeFolder root) {
    if (_initializedExpanded) return;
    _initializedExpanded = true;
    for (final sub in root.sortedFolders) {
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
        final treeRoot = _getTree(project.allFiles, q, _extFilter);
        _initExpandedIfNeeded(treeRoot);

        final rows = <_VisibleRow>[];
        _flattenVisible(
          treeRoot,
          0,
          _expanded,
          q.isNotEmpty || _extFilter != null,
          rows,
        );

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
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(CupertinoIcons.search),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(CupertinoIcons.xmark),
                            onPressed: () {
                              _searchDebounce?.cancel();
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                          )
                        : null,
                    hintText: 'Search ${project.allFiles.length} files…',
                    isDense: true,
                  ),
                  onChanged: (v) {
                    _searchDebounce?.cancel();
                    _searchDebounce = Timer(
                      const Duration(milliseconds: 110),
                      () {
                        if (mounted) setState(() => _query = v);
                      },
                    );
                  },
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
                      label: 'Auto-exclude',
                      onPressed: () => widget.state.applyDefaultExcludes(),
                    ),
                    const SizedBox(width: 8),
                    M3eButton.outlined(
                      size: M3eButtonSize.small,
                      icon: Icons.done_all_rounded,
                      label: 'All',
                      onPressed: () => widget.state.setAllFilesIncluded(true),
                    ),
                    const SizedBox(width: 8),
                    M3eButton.outlined(
                      size: M3eButtonSize.small,
                      icon: Icons.deselect_rounded,
                      label: 'None',
                      onPressed: () => widget.state.setAllFilesIncluded(false),
                    ),
                    if (_allDirPaths.isNotEmpty) ...[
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
                            _expanded.addAll(_allDirPaths);
                          }
                        }),
                      ),
                    ],
                  ],
                ),
              ),
              if (_topExtensions.length > 1) ...[
                const SizedBox(height: 6),
                SizedBox(
                  height: 34,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      FilterChip(
                        selected: _extFilter == null,
                        showCheckmark: false,
                        label: const Text('All types',
                            style: TextStyle(fontSize: 12)),
                        onSelected: (_) => setState(() => _extFilter = null),
                      ),
                      for (final ext in _topExtensions) ...[
                        const SizedBox(width: 6),
                        FilterChip(
                          selected: _extFilter == ext,
                          showCheckmark: false,
                          label: Text('.$ext',
                              style: const TextStyle(fontSize: 12)),
                          onSelected: (_) => setState(() {
                            _extFilter = _extFilter == ext ? null : ext;
                          }),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 6),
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
                        itemExtent: 54.0,
                        itemCount: rows.length,
                        itemBuilder: (ctx, idx) {
                          final row = rows[idx];
                          return switch (row) {
                            _FolderRow(:final depth, :final folder, :final expanded) =>
                              _buildFolderTile(context, cs, depth, folder, expanded),
                            _FileRow(
                              :final depth,
                              :final file,
                              :final displayName,
                              :final extension,
                            ) =>
                              _buildFileTile(
                                context,
                                cs,
                                depth,
                                file,
                                displayName,
                                extension,
                              ),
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
    final indent = (depth.clamp(0, 6)) * 12.0;

    return Padding(
      padding: EdgeInsets.only(left: indent, bottom: 4),
      child: Material(
        color: expanded
            ? cs.surfaceContainerLow
            : cs.surfaceContainer.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() {
            if (expanded) {
              _expanded.remove(folder.path);
            } else {
              _expanded.add(folder.path);
            }
          }),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 4, 0),
            child: Row(
              children: [
                AnimatedRotation(
                  turns: expanded ? 0.25 : 0.0,
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  child: Icon(
                    CupertinoIcons.chevron_right,
                    size: 16,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  expanded
                      ? CupertinoIcons.folder_open
                      : CupertinoIcons.folder_fill,
                  size: 19,
                  color: !noneSelected ? cs.primary : cs.onSurfaceVariant,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          folder.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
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
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: !noneSelected
                              ? cs.primaryContainer
                              : cs.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${folder.selectedCount}/${folder.totalCount}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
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
    String extension,
  ) {
    final isDone = widget.state.progress.completedPaths.contains(file.path);
    final partialOffset = widget.state.progress.fileOffsets[file.path] ?? 0;
    final partialPct = !isDone && partialOffset > 0 && file.charCount > 0
        ? (partialOffset * 100 ~/ file.charCount).clamp(1, 99)
        : 0;
    final indent = (depth.clamp(0, 6)) * 12.0 + 10.0;

    return Padding(
      padding: EdgeInsets.only(left: indent, bottom: 2),
      child: Material(
        color: file.included
            ? cs.primaryContainer.withValues(alpha: 0.16)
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
            padding: const EdgeInsets.fromLTRB(10, 0, 4, 0),
            child: Row(
              children: [
                if (isDone)
                  Icon(
                    CupertinoIcons.checkmark_circle_fill,
                    size: 18,
                    color: cs.primary,
                  )
                else
                  Container(
                    width: 26,
                    height: 20,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: file.included
                          ? cs.primaryContainer
                          : cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      extension.isEmpty
                          ? '•'
                          : extension.length > 3
                              ? extension.substring(0, 3)
                              : extension,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: file.included
                            ? cs.onPrimaryContainer
                            : cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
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
                            ? '${file.lineCount} ln · ${file.unmappableCount} non-ASCII'
                            : '${file.lineCount} ln',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (isDone || partialPct > 0)
                  Container(
                    margin: const EdgeInsets.only(right: 4),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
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
