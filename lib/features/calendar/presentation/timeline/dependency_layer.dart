import 'package:flutter/material.dart';

import '../../domain/calendar_models.dart';

final class DependencyLayer extends StatelessWidget {
  const DependencyLayer({
    required this.dependencies,
    required this.cardRects,
    super.key,
  });

  final List<DependencyLink> dependencies;
  final Map<String, Rect> cardRects;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: DependencyPainter(
        dependencies: dependencies,
        cardRects: cardRects,
      ),
      size: Size.infinite,
    );
  }
}

final class DependencyPainter extends CustomPainter {
  const DependencyPainter({
    required this.dependencies,
    required this.cardRects,
  });

  final List<DependencyLink> dependencies;
  final Map<String, Rect> cardRects;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF94A3B8)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    for (final dependency in dependencies) {
      final source = cardRects[dependency.sourceCardId];
      final target = cardRects[dependency.targetCardId];
      if (source == null || target == null) {
        continue;
      }
      final start = Offset(source.right, source.center.dy);
      final end = Offset(target.left, target.center.dy);
      final midpoint = (start.dx + end.dx) / 2;
      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..cubicTo(midpoint, start.dy, midpoint, end.dy, end.dx, end.dy);
      canvas.drawPath(path, paint);
      canvas.drawCircle(end, 3, paint..style = PaintingStyle.fill);
      paint.style = PaintingStyle.stroke;
    }
  }

  @override
  bool shouldRepaint(covariant DependencyPainter oldDelegate) {
    return oldDelegate.dependencies != dependencies ||
        oldDelegate.cardRects != cardRects;
  }
}
