import 'package:material_ui/material_ui.dart';

enum M3eButtonVariant { filled, tonal, outlined, text, danger }

enum M3eButtonSize { small, medium, large }

const Curve _kExpressiveSpring = Cubic(0.38, 1.45, 0.25, 1.0);
const Duration _kMorphDuration = Duration(milliseconds: 170);

class M3eButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final M3eButtonVariant variant;
  final M3eButtonSize size;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final double elevation;

  const M3eButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.variant = M3eButtonVariant.tonal,
    this.size = M3eButtonSize.medium,
    this.backgroundColor,
    this.foregroundColor,
    this.elevation = 0,
  });

  const M3eButton.filled({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.size = M3eButtonSize.medium,
    this.backgroundColor,
    this.foregroundColor,
    this.elevation = 0,
  }) : variant = M3eButtonVariant.filled;

  const M3eButton.tonal({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.size = M3eButtonSize.medium,
    this.backgroundColor,
    this.foregroundColor,
    this.elevation = 0,
  }) : variant = M3eButtonVariant.tonal;

  const M3eButton.outlined({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.size = M3eButtonSize.medium,
    this.backgroundColor,
    this.foregroundColor,
    this.elevation = 0,
  }) : variant = M3eButtonVariant.outlined;

  const M3eButton.text({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.size = M3eButtonSize.medium,
    this.backgroundColor,
    this.foregroundColor,
    this.elevation = 0,
  }) : variant = M3eButtonVariant.text;

  @override
  State<M3eButton> createState() => _M3eButtonState();
}

class _M3eButtonState extends State<M3eButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final enabled = widget.onPressed != null;

    final (height, padH, fontSize, iconSize, restRadius, pressedRadius) =
        switch (widget.size) {
      M3eButtonSize.small => (36.0, 14.0, 13.0, 16.0, 18.0, 9.0),
      M3eButtonSize.medium => (44.0, 18.0, 14.0, 18.0, 22.0, 11.0),
      M3eButtonSize.large => (54.0, 24.0, 15.0, 20.0, 27.0, 14.0),
    };

    final (defaultBg, defaultFg, borderColor) = switch (widget.variant) {
      M3eButtonVariant.filled => (
          enabled ? cs.primary : cs.surfaceContainerHighest,
          enabled ? cs.onPrimary : cs.onSurfaceVariant,
          null,
        ),
      M3eButtonVariant.tonal => (
          enabled ? cs.secondaryContainer : cs.surfaceContainerHighest,
          enabled ? cs.onSecondaryContainer : cs.onSurfaceVariant,
          null,
        ),
      M3eButtonVariant.outlined => (
          Colors.transparent,
          enabled ? cs.onSurface : cs.onSurfaceVariant,
          cs.outline.withValues(alpha: enabled ? 0.55 : 0.25),
        ),
      M3eButtonVariant.text => (
          Colors.transparent,
          enabled ? cs.primary : cs.onSurfaceVariant,
          null,
        ),
      M3eButtonVariant.danger => (
          enabled ? cs.errorContainer : cs.surfaceContainerHighest,
          enabled ? cs.onErrorContainer : cs.onSurfaceVariant,
          null,
        ),
    };

    final bg = widget.backgroundColor ?? defaultBg;
    final fg = widget.foregroundColor ?? defaultFg;
    final radius = (_pressed && enabled) ? pressedRadius : restRadius;

    return AnimatedScale(
      scale: (_pressed && enabled) ? 0.96 : 1.0,
      duration: _kMorphDuration,
      curve: _kExpressiveSpring,
      child: AnimatedContainer(
        duration: _kMorphDuration,
        curve: _kExpressiveSpring,
        height: height,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(radius),
          border: borderColor != null ? Border.all(color: borderColor) : null,
          boxShadow: widget.elevation > 0
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.28),
                    blurRadius: widget.elevation * 3,
                    offset: Offset(0, widget.elevation),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(radius),
          child: InkWell(
            onTap: widget.onPressed,
            onHighlightChanged: (v) {
              if (_pressed != v) setState(() => _pressed = v);
            },
            borderRadius: BorderRadius.circular(radius),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: padH),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (widget.icon != null) ...[
                    Icon(
                      widget.icon,
                      size: iconSize,
                      color: widget.variant == M3eButtonVariant.outlined &&
                              widget.foregroundColor == null &&
                              enabled
                          ? cs.primary
                          : fg,
                    ),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: fontSize,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.1,
                      color: fg,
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

/// Interactive container with Material 3 Expressive corner-radius morphing
/// and subtle spring scale feedback on press.
class M3eMorphSurface extends StatefulWidget {
  final Widget child;
  final Color color;
  final VoidCallback? onTap;
  final double restRadius;
  final double pressedRadius;
  final EdgeInsetsGeometry padding;

  const M3eMorphSurface({
    super.key,
    required this.child,
    required this.color,
    this.onTap,
    this.restRadius = 30,
    this.pressedRadius = 16,
    this.padding = EdgeInsets.zero,
  });

  @override
  State<M3eMorphSurface> createState() => _M3eMorphSurfaceState();
}

class _M3eMorphSurfaceState extends State<M3eMorphSurface> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final radius = _pressed ? widget.pressedRadius : widget.restRadius;
    return AnimatedScale(
      scale: _pressed ? 0.98 : 1.0,
      duration: _kMorphDuration,
      curve: _kExpressiveSpring,
      child: AnimatedContainer(
        duration: _kMorphDuration,
        curve: _kExpressiveSpring,
        decoration: BoxDecoration(
          color: widget.color,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(radius),
          child: InkWell(
            onTap: widget.onTap,
            onHighlightChanged: (v) {
              if (_pressed != v) setState(() => _pressed = v);
            },
            borderRadius: BorderRadius.circular(radius),
            child: Padding(
              padding: widget.padding,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
