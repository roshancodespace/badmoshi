import 'package:material_ui/material_ui.dart';
import 'm3e_dropdown.dart';
import 'm3e_slider.dart';
import 'm3e_split_button.dart';

const _outerRadius = 24.0;
const _innerRadius = 8.0;
const _badgeRadius = 14.0;
const _groupGap = 3.0;
const _minTileHeight = 62.0;

enum _GroupPos { single, first, middle, last }

extension on _GroupPos {
  BorderRadius get radius {
    const outer = Radius.circular(_outerRadius);
    const inner = Radius.circular(_innerRadius);
    return switch (this) {
      _GroupPos.single => const BorderRadius.all(outer),
      _GroupPos.first => const BorderRadius.vertical(top: outer, bottom: inner),
      _GroupPos.middle => const BorderRadius.all(inner),
      _GroupPos.last => const BorderRadius.vertical(top: inner, bottom: outer),
    };
  }
}

class _GroupScope extends InheritedWidget {
  final _GroupPos pos;

  const _GroupScope({required this.pos, required super.child});

  static _GroupPos of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_GroupScope>()?.pos ??
      _GroupPos.single;

  @override
  bool updateShouldNotify(_GroupScope old) => pos != old.pos;
}

class M3eSection extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> children;

  const M3eSection({
    super.key,
    required this.title,
    this.subtitle,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: cs.primary,
            ),
          ),
        ),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              subtitle!,
              style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
            ),
          ),
        M3eGroup(children: children),
        const SizedBox(height: 12),
      ],
    );
  }
}

class M3eGroup extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  const M3eGroup({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.symmetric(horizontal: 12),
  });

  _GroupPos _posOf(int index) {
    if (children.length <= 1) return _GroupPos.single;
    if (index == 0) return _GroupPos.first;
    if (index == children.length - 1) return _GroupPos.last;
    return _GroupPos.middle;
  }

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: _groupGap),
            _GroupScope(pos: _posOf(i), child: children[i]),
          ],
        ],
      ),
    );
  }
}

class M3eValueChip extends StatelessWidget {
  final String label;
  final Color? background;
  final Color? foreground;

  const M3eValueChip({
    super.key,
    required this.label,
    this.background,
    this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background ?? cs.secondaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: foreground ?? cs.onSecondaryContainer,
          ),
        ),
      ),
    );
  }
}

class _IconBadge extends StatelessWidget {
  final IconData icon;

  const _IconBadge({required this.icon});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: 40,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: cs.secondaryContainer,
          borderRadius: BorderRadius.circular(_badgeRadius),
        ),
        child: Icon(icon, size: 21, color: cs.onSecondaryContainer),
      ),
    );
  }
}

class M3eTile extends StatefulWidget {
  final IconData? icon;
  final Widget? leading;
  final String? title;
  final String? subtitle;
  final Widget? body;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? color;
  final Color? foregroundColor;
  final EdgeInsetsGeometry? padding;

  const M3eTile({
    super.key,
    this.icon,
    this.leading,
    this.title,
    this.subtitle,
    this.body,
    this.trailing,
    this.onTap,
    this.color,
    this.foregroundColor,
    this.padding,
  });

  @override
  State<M3eTile> createState() => _M3eTileState();
}

class _M3eTileState extends State<M3eTile> {
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final radius = _pressed
        ? BorderRadius.circular(_outerRadius)
        : _GroupScope.of(context).radius;
    final base = widget.color ?? cs.surfaceContainerHigh;
    final overlay = _pressed ? 0.12 : (_hovered ? 0.08 : 0.0);
    final fill = overlay == 0
        ? base
        : Color.alphaBlend(cs.onSurface.withValues(alpha: overlay), base);
    final leadingWidget = widget.leading ??
        (widget.icon != null ? _IconBadge(icon: widget.icon!) : null);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(color: fill, borderRadius: radius),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: radius,
          splashFactory: NoSplash.splashFactory,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          onHighlightChanged:
              widget.onTap == null ? null : (v) => setState(() => _pressed = v),
          onHover:
              widget.onTap == null ? null : (v) => setState(() => _hovered = v),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: _minTileHeight),
            child: Padding(
              padding: widget.padding ??
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  if (leadingWidget != null) ...[
                    leadingWidget,
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.title != null)
                          Text(
                            widget.title!,
                            style: TextStyle(
                              fontSize: 15.5,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                              color: widget.foregroundColor ?? cs.onSurface,
                            ),
                          ),
                        if (widget.subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            widget.subtitle!,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.3,
                              color: widget.foregroundColor?.withValues(alpha: 0.8) ??
                                  cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (widget.body != null) ...[
                          if (widget.title != null || widget.subtitle != null)
                            const SizedBox(height: 8),
                          widget.body!,
                        ],
                      ],
                    ),
                  ),
                  if (widget.trailing != null) ...[
                    const SizedBox(width: 12),
                    widget.trailing!,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class M3eSwitchTile extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const M3eSwitchTile({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return M3eTile(
      icon: icon,
      title: title,
      subtitle: subtitle,
      trailing: Switch.adaptive(
        value: value,
        onChanged: onChanged,
        thumbIcon: WidgetStateProperty.resolveWith<Icon?>(
          (states) => states.contains(WidgetState.selected)
              ? const Icon(Icons.check_rounded)
              : null,
        ),
      ),
      onTap: onChanged == null ? null : () => onChanged!(!value),
    );
  }
}

class M3eDropdownTile<T> extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;

  const M3eDropdownTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.items,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 380;
        final dropdown = M3eDropdown<T>(
          value: value,
          items: items,
          onChanged: onChanged,
        );
        return M3eTile(
          icon: icon,
          title: title,
          subtitle: subtitle,
          body: narrow ? dropdown : null,
          trailing: narrow
              ? null
              : SizedBox(width: 170, child: dropdown),
        );
      },
    );
  }
}

class M3eSegmentedTile<T> extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String? subtitle;
  final List<ButtonSegment<T>> segments;
  final Set<T> selected;
  final void Function(Set<T>)? onSelectionChanged;

  const M3eSegmentedTile({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    required this.segments,
    required this.selected,
    this.onSelectionChanged,
  });

  @override
  Widget build(BuildContext context) {
    return M3eTile(
      icon: icon,
      title: title,
      subtitle: subtitle,
      body: M3eSplitButtonGroup<T>(
        segments: segments,
        selected: selected,
        onSelectionChanged: onSelectionChanged,
        expandSegments: true,
      ),
    );
  }
}

class M3eSliderTile extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String? subtitle;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String label;
  final ValueChanged<double>? onChanged;

  const M3eSliderTile({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.label,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return M3eTile(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                _IconBadge(icon: icon!),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              M3eValueChip(label: label),
            ],
          ),
          const SizedBox(height: 6),
          M3eSlider(
            value: value,
            min: min,
            max: max,
            divisions: divisions,
            label: label,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class M3eRangeSliderTile extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String? subtitle;
  final RangeValues values;
  final double min;
  final double max;
  final int divisions;
  final String label;
  final ValueChanged<RangeValues>? onChanged;

  const M3eRangeSliderTile({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    required this.values,
    required this.min,
    required this.max,
    required this.divisions,
    required this.label,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return M3eTile(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                _IconBadge(icon: icon!),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              M3eValueChip(label: label),
            ],
          ),
          const SizedBox(height: 6),
          M3eRangeSlider(
            values: values,
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
