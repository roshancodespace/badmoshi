// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:material_ui/material_ui.dart';

const Curve _kGroupSpring = Cubic(0.38, 1.45, 0.25, 1.0);
const Duration _kGroupDuration = Duration(milliseconds: 180);

class M3eGroupItem<T> {
  final T value;
  final String label;
  final IconData? icon;

  const M3eGroupItem({
    required this.value,
    required this.label,
    this.icon,
  });
}

/// Material 3 Expressive button group supporting single- or multi-chip
/// selection, connected segmented layout or wrapping chip flow, and spring
/// corner-radius morphing on selection and press.
class M3eButtonGroup<T> extends StatelessWidget {
  final List<M3eGroupItem<T>> items;
  final Set<T> selectedValues;
  final bool multiSelect;
  final bool allowDeselect;
  final bool connected;
  final bool showCheckmark;
  final ValueChanged<Set<T>> onSelectionChanged;

  const M3eButtonGroup({
    super.key,
    required this.items,
    required this.selectedValues,
    this.multiSelect = false,
    this.allowDeselect = false,
    this.connected = false,
    this.showCheckmark = true,
    required this.onSelectionChanged,
  });

  factory M3eButtonGroup.single({
    Key? key,
    required List<M3eGroupItem<T>> items,
    required T? selected,
    bool allowDeselect = false,
    bool connected = false,
    bool showCheckmark = true,
    required ValueChanged<T?> onChanged,
  }) {
    return M3eButtonGroup<T>(
      key: key,
      items: items,
      selectedValues: selected == null ? <T>{} : <T>{selected},
      multiSelect: false,
      allowDeselect: allowDeselect,
      connected: connected,
      showCheckmark: showCheckmark,
      onSelectionChanged: (next) {
        onChanged(next.isEmpty ? null : next.first);
      },
    );
  }

  factory M3eButtonGroup.multi({
    Key? key,
    required List<M3eGroupItem<T>> items,
    required Set<T> selected,
    bool connected = false,
    bool showCheckmark = true,
    required ValueChanged<Set<T>> onChanged,
  }) {
    return M3eButtonGroup<T>(
      key: key,
      items: items,
      selectedValues: selected,
      multiSelect: true,
      allowDeselect: true,
      connected: connected,
      showCheckmark: showCheckmark,
      onSelectionChanged: onChanged,
    );
  }

  void _handleTap(T value) {
    final currentlySelected = selectedValues.contains(value);
    if (multiSelect) {
      final next = Set<T>.from(selectedValues);
      if (currentlySelected) {
        next.remove(value);
      } else {
        next.add(value);
      }
      onSelectionChanged(next);
      return;
    }

    if (currentlySelected) {
      if (allowDeselect) {
        onSelectionChanged(<T>{});
      }
      return;
    }
    onSelectionChanged(<T>{value});
  }

  @override
  Widget build(BuildContext context) {
    if (connected) {
      return Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 3),
            Expanded(
              child: _M3eGroupChip<T>(
                item: items[i],
                selected: selectedValues.contains(items[i].value),
                connected: true,
                isFirst: i == 0,
                isLast: i == items.length - 1,
                showCheckmark: showCheckmark,
                onTap: () => _handleTap(items[i].value),
              ),
            ),
          ],
        ],
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < items.length; i++)
          _M3eGroupChip<T>(
            item: items[i],
            selected: selectedValues.contains(items[i].value),
            connected: false,
            isFirst: i == 0,
            isLast: i == items.length - 1,
            showCheckmark: showCheckmark,
            onTap: () => _handleTap(items[i].value),
          ),
      ],
    );
  }
}

class _M3eGroupChip<T> extends StatefulWidget {
  final M3eGroupItem<T> item;
  final bool selected;
  final bool connected;
  final bool isFirst;
  final bool isLast;
  final bool showCheckmark;
  final VoidCallback onTap;

  const _M3eGroupChip({
    required this.item,
    required this.selected,
    required this.connected,
    required this.isFirst,
    required this.isLast,
    required this.showCheckmark,
    required this.onTap,
  });

  @override
  State<_M3eGroupChip<T>> createState() => _M3eGroupChipState<T>();
}

class _M3eGroupChipState<T> extends State<_M3eGroupChip<T>> {
  bool _pressed = false;

  BorderRadius _resolveRadius() {
    if (!widget.connected) {
      if (_pressed) return BorderRadius.circular(10);
      return BorderRadius.circular(widget.selected ? 14 : 999);
    }

    if (widget.selected) {
      return BorderRadius.circular(_pressed ? 10 : 16);
    }

    final outer = _pressed ? 12.0 : 22.0;
    final inner = _pressed ? 8.0 : 6.0;
    return BorderRadius.horizontal(
      left: Radius.circular(widget.isFirst ? outer : inner),
      right: Radius.circular(widget.isLast ? outer : inner),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final selected = widget.selected;
    final radius = _resolveRadius();

    final bg = selected
        ? cs.primaryContainer
        : cs.surfaceContainerHigh.withValues(alpha: 0.78);
    final fg = selected ? cs.onPrimaryContainer : cs.onSurface;

    return AnimatedScale(
      scale: _pressed ? 0.96 : 1.0,
      duration: _kGroupDuration,
      curve: _kGroupSpring,
      child: AnimatedContainer(
        duration: _kGroupDuration,
        curve: _kGroupSpring,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: radius,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            onHighlightChanged: (v) {
              if (_pressed != v) setState(() => _pressed = v);
            },
            borderRadius: radius,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: widget.connected ? 10 : 13,
                vertical: 9,
              ),
              child: Row(
                mainAxisSize:
                    widget.connected ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (selected && widget.showCheckmark) ...[
                    Icon(
                      CupertinoIcons.checkmark_alt,
                      size: 14,
                      color: fg,
                    ),
                    const SizedBox(width: 6),
                  ] else if (widget.item.icon != null) ...[
                    Icon(
                      widget.item.icon,
                      size: 15,
                      color: selected ? fg : cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      widget.item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: fg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

