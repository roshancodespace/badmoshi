// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:material_ui/material_ui.dart';

/// Shared top-right workspace status pill used across Keyboard and Auto typer.
class WorkspaceStatusPill extends StatelessWidget {
  final bool connected;
  final String? workspaceName;
  final VoidCallback? onTap;

  const WorkspaceStatusPill({
    super.key,
    required this.connected,
    this.workspaceName,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = connected ? cs.primaryContainer : cs.surfaceContainerLow;
    final fg = connected ? cs.onPrimaryContainer : cs.onSurfaceVariant;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                connected ? CupertinoIcons.bolt_fill : Icons.link_off_rounded,
                size: 13,
                color: fg,
              ),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 135),
                child: Text(
                  connected ? (workspaceName ?? 'Linked') : 'Offline',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

