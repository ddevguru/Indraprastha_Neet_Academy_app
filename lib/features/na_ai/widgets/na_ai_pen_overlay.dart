import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/na_ai_models.dart';

/// Draws Jeet-AI style live teacher pen strokes (underline, circle, arrow,
/// checkmark) and handwritten-style margin annotations synced to `progress`.
class NaAiPenOverlay extends StatelessWidget {
  const NaAiPenOverlay({
    super.key,
    required this.annotations,
    required this.progress,
    required this.targetRects,
    this.darkBoard = true,
  });

  final List<NaAiSlideAnnotation> annotations;
  final double progress;
  final Map<String, Rect> targetRects;
  final bool darkBoard;

  Color _resolveColor(String c) {
    switch (c.toLowerCase()) {
      case 'blue':
        return darkBoard ? const Color(0xFF60A5FA) : const Color(0xFF1D6CE0);
      case 'green':
        return darkBoard ? const Color(0xFF34D399) : const Color(0xFF1B8A4B);
      case 'orange':
        return darkBoard ? const Color(0xFFFF8A3D) : const Color(0xFFFF5A00);
      case 'red':
      default:
        return darkBoard ? const Color(0xFFFF5E5E) : const Color(0xFFC81E1E);
    }
  }

  Rect? _resolveBaseRect(String target) {
    if (targetRects.containsKey(target)) return targetRects[target];
    final clean = target
        .replaceAll('_right', '')
        .replaceAll('_left', '')
        .replaceAll('_below', '')
        .replaceAll('_center', '');
    return targetRects[clean];
  }

  @override
  Widget build(BuildContext context) {
    if (annotations.isEmpty || targetRects.isEmpty) {
      return const SizedBox.shrink();
    }

    final diagRect = targetRects['diagram'];
    final placedNotes = <Rect>[];
    final noteWidgets = <Widget>[];
    for (final ann in annotations) {
      if (ann.type != 'note' || ann.text.isEmpty) continue;
      final startAt = (ann.atProgress - 0.04).clamp(0.02, 0.90);
      if (progress < startAt) continue;

      final rect = _resolveBaseRect(ann.target);
      if (rect == null) continue;

      final t = ((progress - startAt) / 0.07).clamp(0.0, 1.0);
      final color = _resolveColor(ann.color);

      double left = rect.left;
      double top = rect.bottom + 2;
      if (ann.target.endsWith('_right')) {
        final candRightLeft = rect.right + 12;
        final hitsDiagram = diagRect != null && (candRightLeft + 90) > (diagRect.left - 8);
        if (hitsDiagram) {
          left = rect.left + 8;
          top = rect.bottom + 2;
        } else {
          left = candRightLeft;
          top = rect.top + (rect.height - 22) / 2;
        }
      } else if (ann.target.endsWith('_left')) {
        left = math.max(8.0, rect.left - 18);
        top = rect.bottom + 2;
      } else if (ann.target.endsWith('_below')) {
        left = rect.left + 4;
        top = rect.bottom + 4;
      }

      final estBox = Rect.fromLTWH(left, top, math.min(200, ann.text.length * 8.5 + 16), 22);
      if (diagRect != null && estBox.overlaps(diagRect.inflate(6))) {
        continue;
      }
      if (placedNotes.any((r) => r.overlaps(estBox))) {
        top += 20;
      }
      placedNotes.add(Rect.fromLTWH(left, top, estBox.width, 22));

      noteWidgets.add(
        Positioned(
          left: left,
          top: top,
          child: IgnorePointer(
            child: ClipRect(
              child: Align(
                alignment: Alignment.centerLeft,
                widthFactor: t.clamp(0.05, 1.0),
                child: Text(
                  ann.text,
                  maxLines: 1,
                  softWrap: false,
                  style: GoogleFonts.caveat(
                    color: color,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    height: 1.05,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return IgnorePointer(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _PenStrokesPainter(
                annotations: annotations,
                progress: progress,
                targetRects: targetRects,
                resolveColor: _resolveColor,
                resolveBaseRect: _resolveBaseRect,
              ),
            ),
          ),
          ...noteWidgets,
        ],
      ),
    );
  }
}

class _PenStrokesPainter extends CustomPainter {
  _PenStrokesPainter({
    required this.annotations,
    required this.progress,
    required this.targetRects,
    required this.resolveColor,
    required this.resolveBaseRect,
  });

  final List<NaAiSlideAnnotation> annotations;
  final double progress;
  final Map<String, Rect> targetRects;
  final Color Function(String) resolveColor;
  final Rect? Function(String) resolveBaseRect;

  @override
  void paint(Canvas canvas, Size size) {
    Offset? activePenTip;
    Color activePenColor = const Color(0xFFC81E1E);

    for (final ann in annotations) {
      final startAt = (ann.atProgress - 0.04).clamp(0.02, 0.90);
      if (progress < startAt) continue;
      final rect = resolveBaseRect(ann.target);
      if (rect == null) continue;

      final t = ((progress - startAt) / 0.07).clamp(0.0, 1.0);
      final color = resolveColor(ann.color);

      if (ann.type == 'note') {
        // Also draw a small curved arrow if it's a left margin callout like MAIN GOAL
        if (ann.target.endsWith('_left')) {
          final arrowPath = Path()
            ..moveTo(rect.left + 12, rect.bottom + 4)
            ..quadraticBezierTo(rect.left - 2, rect.bottom - 4, rect.left - 4, rect.top + rect.height * 0.55);
          final tip = _drawAnimatedPath(canvas, arrowPath, color, t, strokeWidth: 1.8);
          if (t < 0.99 && tip != null) {
            activePenTip = tip;
            activePenColor = color;
          }
        }
        continue;
      }

      Path? path;
      switch (ann.type) {
        case 'underline':
          final y = rect.bottom + 1.5;
          final x1 = rect.left + 4;
          final x2 = math.min(size.width - 16, rect.left + math.min(rect.width * 0.85, 280));
          path = Path()
            ..moveTo(x1, y)
            ..quadraticBezierTo((x1 + x2) / 2, y + 2.5, x2, y - 0.8);
          break;

        case 'circle':
          // Disabled per user feedback: avoid intrusive ovals/boxes over questions and diagrams.
          break;

        case 'checkmark':
          final start = Offset(rect.right - 34, rect.top + 28);
          path = Path()
            ..moveTo(start.dx, start.dy)
            ..lineTo(start.dx + 8, start.dy + 10)
            ..lineTo(start.dx + 22, start.dy - 14);
          break;

        case 'arrow':
          final start = Offset(math.max(12, rect.left - 24), rect.center.dy);
          final end = Offset(rect.left + 6, rect.center.dy);
          path = Path()
            ..moveTo(start.dx, start.dy)
            ..lineTo(end.dx, end.dy)
            ..lineTo(end.dx - 7, end.dy - 5)
            ..moveTo(end.dx, end.dy)
            ..lineTo(end.dx - 7, end.dy + 5);
          break;
      }

      if (path != null) {
        final tip = _drawAnimatedPath(canvas, path, color, t, strokeWidth: 2.2);
        if (t < 0.99 && tip != null) {
          activePenTip = tip;
          activePenColor = color;
        }
      }
    }

    // Draw moving teacher stylus pen at the active stroke tip
    if (activePenTip != null) {
      _drawStylusPen(canvas, activePenTip, activePenColor);
    }
  }

  Offset? _drawAnimatedPath(
    Canvas canvas,
    Path fullPath,
    Color color,
    double t, {
    double strokeWidth = 2.0,
  }) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    Offset? lastTip;
    for (final metric in fullPath.computeMetrics()) {
      final extractLen = metric.length * t;
      final sub = metric.extractPath(0, extractLen);
      canvas.drawPath(sub, paint);
      final tangent = metric.getTangentForOffset(extractLen);
      if (tangent != null) lastTip = tangent.position;
    }
    return lastTip;
  }

  void _drawStylusPen(Canvas canvas, Offset tip, Color nibColor) {
    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    canvas.rotate(0.55); // natural tilted teacher pen angle

    // Nib
    final nib = Path()
      ..moveTo(0, 0)
      ..lineTo(-3.5, -9)
      ..lineTo(3.5, -9)
      ..close();
    canvas.drawPath(nib, Paint()..color = nibColor);

    // Metallic collar
    canvas.drawRect(
      const Rect.fromLTWH(-4, -13, 8, 4),
      Paint()..color = const Color(0xFFCBD5E1),
    );

    // Pen body
    final body = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-4.5, -42, 9, 29),
      const Radius.circular(3),
    );
    canvas.drawRRect(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-4, -42),
          const Offset(4, -13),
          [const Color(0xFF334155), const Color(0xFF0F172A)],
        ),
    );

    // Top cap
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-4.5, -47, 9, 5), const Radius.circular(2.5)),
      Paint()..color = nibColor,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PenStrokesPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.annotations != annotations;
  }
}

