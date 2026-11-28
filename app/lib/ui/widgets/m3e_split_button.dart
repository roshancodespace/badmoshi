import 'package:material_ui/material_ui.dart';

class M3eSplitButtonGroup<T> extends StatelessWidget {
  final List<ButtonSegment<T>> segments;
  final Set<T> selected;
  final void Function(Set<T>)? onSelectionChanged;
  final bool expandSegments;
  final double height;

  const M3eSplitButtonGroup({
    super.key,
    required this.segments,
    required this.selected,
    this.onSelectionChanged,
    this.expandSegments = false,
    this.height = 40,
  });

  @override
  Widget build(BuildContext context) {
    if (segments.isEmpty) return const SizedBox.shrink();

    final children = <Widget>[];
    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      final pill = _M3eSegmentPill(
        icon: seg.icon,
        label: seg.label,
        isSelected: selected.contains(seg.value),
        isFirst: i == 0,
        isLast: i == segments.length - 1,
        enabled: seg.enabled && onSelectionChanged != null,
        height: height,
        onTap: onSelectionChanged == null || !seg.enabled
            ? null
            : () => onSelectionChanged!({seg.value}),
      );

      if (i > 0) children.add(const SizedBox(width: 3));
      children.add(expandSegments ? Expanded(child: pill) : pill);
    }

    return Row(
      mainAxisSize: expandSegments ? MainAxisSize.max : MainAxisSize.min,
      children: children,
    );
  }
}

class M3eActionButtonItem {
  final IconData? icon;
  final String label;
  final VoidCallback? onTap;
  final bool primary;

  const M3eActionButtonItem({
    this.icon,
    required this.label,
    this.onTap,
    this.primary = false,
  });
}

class M3eSplitActionRow extends StatelessWidget {
  final List<M3eActionButtonItem> items;
  final double height;
  final bool expand;

  const M3eSplitActionRow({
    super.key,
    required this.items,
    this.height = 40,
    this.expand = true,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final children = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final pill = _M3eSegmentPill(
        icon: item.icon != null ? Icon(item.icon) : null,
        label: item.label.isEmpty ? null : Text(item.label),
        isSelected: item.primary,
        isFirst: i == 0,
        isLast: i == items.length - 1,
        enabled: item.onTap != null,
        height: height,
        onTap: item.onTap,
      );
      if (i > 0) children.add(const SizedBox(width: 3));
      children.add(expand ? Expanded(child: pill) : pill);
    }
    return Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: children,
    );
  }
}

class _M3eSegmentPill extends StatefulWidget {
  final Widget? icon;
  final Widget? label;
  final bool isSelected;
  final bool isFirst;
  final bool isLast;
  final bool enabled;
  final double height;
  final VoidCallback? onTap;

  const _M3eSegmentPill({
    this.icon,
    this.label,
    required this.isSelected,
    required this.isFirst,
    required this.isLast,
    required this.enabled,
    required this.height,
    this.onTap,
  });

  @override
  State<_M3eSegmentPill> createState() => _M3eSegmentPillState();
}

class _M3eSegmentPillState extends State<_M3eSegmentPill> {
  bool _pressed = false;
  bool _hovered = false;

  BorderRadius _resolveRadius() {
    const pill = Radius.circular(20);
    const inner = Radius.circular(8);
    if (widget.isSelected || _pressed) {
      return const BorderRadius.all(pill);
    }
    if (widget.isFirst && widget.isLast) {
      return const BorderRadius.all(pill);
    }
    if (widget.isFirst) {
      return const BorderRadius.horizontal(left: pill, right: inner);
    }
    if (widget.isLast) {
      return const BorderRadius.horizontal(left: inner, right: pill);
    }
    return const BorderRadius.all(inner);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final radius = _resolveRadius();

    final baseBg = widget.isSelected ? cs.primary : cs.surfaceContainerHighest;
    final bg = (_hovered || _pressed) && widget.enabled
        ? Color.alphaBlend(
            (widget.isSelected ? cs.onPrimary : cs.onSurface)
                .withValues(alpha: _pressed ? 0.14 : 0.08),
            baseBg,
          )
        : baseBg;
    final fg = !widget.enabled
        ? cs.onSurface.withValues(alpha: 0.38)
        : widget.isSelected
            ? cs.onPrimary
            : cs.onSurfaceVariant;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      height: widget.height,
      decoration: BoxDecoration(color: bg, borderRadius: radius),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: radius,
          splashFactory: NoSplash.splashFactory,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          onHighlightChanged:
              widget.enabled ? (v) => setState(() => _pressed = v) : null,
          onHover: widget.enabled ? (v) => setState(() => _hovered = v) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: IconTheme(
              data: IconThemeData(color: fg, size: 17),
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  color: fg,
                  fontSize: 13,
                  fontWeight:
                      widget.isSelected ? FontWeight.w700 : FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (widget.icon != null) ...[
                      widget.icon!,
                      if (widget.label != null) const SizedBox(width: 6),
                    ],
                    if (widget.label != null) Flexible(child: widget.label!),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

