import 'package:material_ui/material_ui.dart';

/// Crisp GitHub Octocat mark rendered without external icon-font assets.
class GitHubIcon extends StatelessWidget {
  final double size;
  final Color? color;

  const GitHubIcon({super.key, this.size = 16, this.color});

  @override
  Widget build(BuildContext context) {
    final resolvedColor = color ?? IconTheme.of(context).color ?? Colors.white;
    return CustomPaint(
      size: Size.square(size),
      painter: _GitHubMarkPainter(resolvedColor),
    );
  }
}

class _GitHubMarkPainter extends CustomPainter {
  final Color color;

  const _GitHubMarkPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    canvas.save();
    canvas.scale(s, s);

    final path = Path()
      ..moveTo(12, 2)
      ..cubicTo(6.48, 2, 2, 6.48, 2, 12)
      ..cubicTo(2, 16.42, 4.87, 20.17, 8.84, 21.49)
      ..cubicTo(9.34, 21.58, 9.52, 21.27, 9.52, 21.01)
      ..cubicTo(9.52, 20.77, 9.51, 20.14, 9.51, 19.31)
      ..cubicTo(6.73, 19.91, 6.14, 17.97, 6.14, 17.97)
      ..cubicTo(5.68, 16.81, 5.03, 16.5, 5.03, 16.5)
      ..cubicTo(4.12, 15.88, 5.1, 15.9, 5.1, 15.9)
      ..cubicTo(6.1, 15.97, 6.63, 16.93, 6.63, 16.93)
      ..cubicTo(7.52, 18.45, 8.97, 18.01, 9.54, 17.76)
      ..cubicTo(9.63, 17.11, 9.89, 16.67, 10.17, 16.42)
      ..cubicTo(7.95, 16.17, 5.62, 15.31, 5.62, 11.48)
      ..cubicTo(5.62, 10.39, 6.01, 9.5, 6.65, 8.8)
      ..cubicTo(6.55, 8.55, 6.2, 7.52, 6.75, 6.14)
      ..cubicTo(6.75, 6.14, 7.59, 5.87, 9.5, 7.17)
      ..cubicTo(10.3, 6.95, 11.15, 6.84, 12, 6.84)
      ..cubicTo(12.85, 6.84, 13.7, 6.95, 14.5, 7.17)
      ..cubicTo(16.41, 5.87, 17.25, 6.14, 17.25, 6.14)
      ..cubicTo(17.8, 7.52, 17.45, 8.55, 17.35, 8.8)
      ..cubicTo(17.99, 9.5, 18.38, 10.39, 18.38, 11.48)
      ..cubicTo(18.38, 15.32, 16.04, 16.16, 13.81, 16.41)
      ..cubicTo(14.17, 16.72, 14.49, 17.33, 14.49, 18.26)
      ..cubicTo(14.49, 19.6, 14.48, 20.67, 14.48, 21.01)
      ..cubicTo(14.48, 21.28, 14.66, 21.59, 15.17, 21.49)
      ..cubicTo(19.14, 20.16, 22, 16.42, 22, 12)
      ..cubicTo(22, 6.48, 17.52, 2, 12, 2)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GitHubMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}

