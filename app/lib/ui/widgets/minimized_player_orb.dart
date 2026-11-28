import 'dart:math' as math;
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:material_ui/material_ui.dart';

/// Reusable rotating Material 3 Expressive 8-lobed scalloped orb with an
/// integrated circular progress ring and center child.
class M3eScallopedOrb extends StatefulWidget {
  final double size;
  final double? progress;
  final bool spinning;
  final Color? fillColor;
  final Color? progressColor;
  final Color? trackColor;
  final bool elevated;
  final Widget child;

  const M3eScallopedOrb({
    super.key,
    this.size = 48,
    required this.progress,
    required this.spinning,
    this.fillColor,
    this.progressColor,
    this.trackColor,
    this.elevated = false,
    required this.child,
  });

  @override
  State<M3eScallopedOrb> createState() => _M3eScallopedOrbState();
}

class _M3eScallopedOrbState extends State<M3eScallopedOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spinCtrl;

  @override
  void initState() {
    super.initState();
    _spinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    );
    if (widget.spinning) _spinCtrl.repeat();
  }

  @override
  void didUpdateWidget(covariant M3eScallopedOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.spinning && _spinCtrl.isAnimating) {
      _spinCtrl.stop(canceled: false);
    } else if (widget.spinning && !_spinCtrl.isAnimating) {
      _spinCtrl.repeat();
    }
  }

  @override
  void dispose() {
    _spinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final shell = widget.fillColor ?? cs.primaryContainer;
    final ringSize = widget.size * 0.64;

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          RotationTransition(
            turns: _spinCtrl,
            child: CustomPaint(
              size: Size.square(widget.size),
              painter: _ScallopedBadgePainter(
                fillColor: shell,
                shadowColor: widget.elevated
                    ? Colors.black.withValues(alpha: 0.28)
                    : Colors.transparent,
              ),
            ),
          ),
          SizedBox(
            width: ringSize,
            height: ringSize,
            child: CircularProgressIndicator(
              value: widget.progress,
              strokeWidth: 2.3,
              backgroundColor:
                  widget.trackColor ?? cs.onPrimaryContainer.withValues(alpha: 0.14),
              color: widget.progressColor ?? cs.primary,
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

/// Compact floating minimized player orb shown on non-Auto-Typer tabs.
class MinimizedPlayerOrb extends StatefulWidget {
  final double? progress;
  final int percent;
  final bool isPaused;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const MinimizedPlayerOrb({
    super.key,
    required this.progress,
    required this.percent,
    required this.isPaused,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  State<MinimizedPlayerOrb> createState() => _MinimizedPlayerOrbState();
}

class _MinimizedPlayerOrbState extends State<MinimizedPlayerOrb> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = widget.isPaused ? cs.onSurfaceVariant : cs.onPrimaryContainer;

    return AnimatedScale(
      scale: _pressed ? 0.90 : 1.0,
      duration: const Duration(milliseconds: 160),
      curve: const Cubic(0.38, 1.45, 0.25, 1.0),
      child: GestureDetector(
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        child: M3eScallopedOrb(
          size: 58,
          progress: widget.progress,
          spinning: !widget.isPaused,
          elevated: true,
          fillColor:
              widget.isPaused ? cs.surfaceContainerHighest : cs.primaryContainer,
          progressColor: widget.isPaused ? cs.outline : cs.primary,
          trackColor: fg.withValues(alpha: 0.14),
          child: widget.isPaused
              ? Icon(CupertinoIcons.pause_fill, size: 15, color: fg)
              : Text(
                  '${widget.percent}%',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: fg,
                  ),
                ),
        ),
      ),
    );
  }
}

class _ScallopedBadgePainter extends CustomPainter {
  final Color fillColor;
  final Color shadowColor;

  const _ScallopedBadgePainter({
    required this.fillColor,
    required this.shadowColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseR = size.width * 0.43;
    const lobes = 8;
    final amp = size.width * 0.048;
    const steps = 96;

    final path = Path();
    for (var i = 0; i <= steps; i++) {
      final t = (i / steps) * 2 * math.pi;
      final r = baseR + amp * math.cos(lobes * t);
      final pt = Offset(
        center.dx + r * math.cos(t),
        center.dy + r * math.sin(t),
      );
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();

    if (shadowColor.a > 0) {
      canvas.drawShadow(path, shadowColor, 5, false);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(covariant _ScallopedBadgePainter oldDelegate) =>
      oldDelegate.fillColor != fillColor ||
      oldDelegate.shadowColor != shadowColor;
}
