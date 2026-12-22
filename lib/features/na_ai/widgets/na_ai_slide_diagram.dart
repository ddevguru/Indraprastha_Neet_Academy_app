import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'na_ai_diagrams.dart';

/// Renders schematic vector/card diagrams for presentation slides (dark blackboard or light card).
class NaAiSlideDiagram extends StatelessWidget {
  const NaAiSlideDiagram({
    super.key,
    required this.diagram,
    this.diagramId,
    this.darkBoard = true,
  });

  final Map<String, dynamic> diagram;
  final String? diagramId;
  final bool darkBoard;

  @override
  Widget build(BuildContext context) {
    final type = (diagram['type'] ?? '').toString().toLowerCase();
    final title = (diagram['title'] ?? '').toString();
    final caption = (diagram['caption'] ?? '').toString();

    if (diagramId != null && diagramId!.isNotEmpty && type == 'biology_svg') {
      return NaAiBiologyDiagram(diagramId: diagramId!, caption: caption);
    }

    Widget body;
    switch (type) {
      case 'motion_1d':
        body = _Motion1dCanvas(diagram: diagram, darkBoard: darkBoard);
        break;
      case 'vector':
        body = _VectorCanvas(diagram: diagram, darkBoard: darkBoard);
        break;
      case 'graph':
        body = _GraphCanvas(diagram: diagram, darkBoard: darkBoard);
        break;
      case 'reaction':
        body = _ReactionCanvas(diagram: diagram, darkBoard: darkBoard);
        break;
      case 'comparison':
        body = _ComparisonCanvas(diagram: diagram, darkBoard: darkBoard);
        break;
      case 'flowchart':
      default:
        body = _FlowchartCanvas(diagram: diagram, darkBoard: darkBoard);
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: darkBoard ? const Color(0xFF0F131A) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: darkBoard ? const Color(0x88FF5A00) : const Color(0xFFF2B68E),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: (darkBoard ? Colors.black : const Color(0xFFFF5A00))
                .withValues(alpha: darkBoard ? 0.35 : 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title.isNotEmpty) ...[
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: darkBoard ? Colors.white : const Color(0xFF1F2937),
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
          ],
          body,
          if (caption.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              caption,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: darkBoard ? const Color(0xFFFFA66B) : const Color(0xFF6B7280),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Motion1dCanvas extends StatelessWidget {
  const _Motion1dCanvas({required this.diagram, required this.darkBoard});
  final Map<String, dynamic> diagram;
  final bool darkBoard;

  @override
  Widget build(BuildContext context) {
    final bodies = (diagram['bodies'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final highlightEq = (diagram['highlight_eq'] ?? '').toString();

    return SizedBox(
      height: 128,
      width: double.infinity,
      child: Stack(
        children: [
          CustomPaint(
            size: const Size(double.infinity, 128),
            painter: _Motion1dPainter(bodies: bodies, darkBoard: darkBoard),
          ),
          if (highlightEq.isNotEmpty)
            Positioned(
              right: 6,
              top: 24,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: darkBoard ? const Color(0x33FF5A00) : const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFFF5A00).withValues(alpha: 0.55)),
                ),
                child: Text(
                  highlightEq,
                  style: TextStyle(
                    color: darkBoard ? const Color(0xFFFFA66B) : const Color(0xFFD9531E),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Motion1dPainter extends CustomPainter {
  _Motion1dPainter({required this.bodies, required this.darkBoard});
  final List<Map<String, dynamic>> bodies;
  final bool darkBoard;

  @override
  void paint(Canvas canvas, Size size) {
    final trackPaint = Paint()
      ..color = darkBoard ? const Color(0xFF64748B) : const Color(0xFF475569)
      ..strokeWidth = 1.6;
    final boxFill = Paint()..color = darkBoard ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final boxStroke = Paint()
      ..color = darkBoard ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final arrowPaint = Paint()
      ..color = darkBoard ? Colors.white : const Color(0xFF0F172A)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    final textCol = darkBoard ? const Color(0xFFE2E8F0) : const Color(0xFF334155);

    final rowCount = bodies.isEmpty ? 2 : math.min(2, bodies.length);
    for (int i = 0; i < rowCount; i++) {
      final b = i < bodies.length
          ? bodies[i]
          : {'label': 'Body ${i + 1}', 'velocity': 'v', 'dir': i == 0 ? 'left' : 'right'};
      final yBase = i == 0 ? 44.0 : 98.0;

      canvas.drawLine(Offset(10, yBase), Offset(size.width - 10, yBase), trackPaint);

      final xCenter = i == 0 ? size.width * 0.56 : size.width * 0.40;
      final rect = Rect.fromCenter(center: Offset(xCenter, yBase - 14), width: 92, height: 22);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(3)), boxFill);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(3)), boxStroke);

      for (int w = 0; w < 4; w++) {
        final wx = rect.left + 10 + w * 20.0;
        canvas.drawRect(Rect.fromLTWH(wx, rect.top + 5, 12, 10), boxStroke);
      }

      if (b['observer'] == true) {
        canvas.drawCircle(
          Offset(rect.right - 22, rect.center.dy),
          4.5,
          Paint()..color = const Color(0xFFFF5A00),
        );
        _drawText(canvas, 'observer', Offset(rect.right - 40, rect.top - 14), textCol, 9.5);
      }

      final lbl = (b['label'] ?? '').toString();
      _drawText(
        canvas,
        lbl,
        Offset(xCenter - 20, i == 0 ? rect.top - 14 : yBase + 4),
        textCol,
        10,
      );

      final dir = (b['dir'] ?? 'right').toString().toLowerCase();
      final vel = (b['velocity'] ?? 'v').toString();
      if (dir == 'left') {
        final start = Offset(rect.left - 8, rect.center.dy);
        final end = Offset(rect.left - 44, rect.center.dy);
        _drawArrow(canvas, start, end, arrowPaint);
        _drawText(canvas, vel, Offset(end.dx + 10, end.dy - 14), arrowPaint.color, 10.5, bold: true);
      } else {
        final start = Offset(rect.right + 8, rect.center.dy);
        final end = Offset(rect.right + 44, rect.center.dy);
        _drawArrow(canvas, start, end, arrowPaint);
        _drawText(canvas, vel, Offset(start.dx + 8, start.dy - 14), arrowPaint.color, 10.5, bold: true);
      }
    }
  }

  void _drawArrow(Canvas canvas, Offset p1, Offset p2, Paint p) {
    canvas.drawLine(p1, p2, p);
    final angle = math.atan2(p2.dy - p1.dy, p2.dx - p1.dx);
    const head = 6.5;
    final path = Path()
      ..moveTo(p2.dx, p2.dy)
      ..lineTo(p2.dx - head * math.cos(angle - 0.5), p2.dy - head * math.sin(angle - 0.5))
      ..lineTo(p2.dx - head * math.cos(angle + 0.5), p2.dy - head * math.sin(angle + 0.5))
      ..close();
    canvas.drawPath(path, Paint()..color = p.color);
  }

  void _drawText(Canvas canvas, String txt, Offset offset, Color color, double size, {bool bold = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: txt,
        style: TextStyle(color: color, fontSize: size, fontWeight: bold ? FontWeight.w700 : FontWeight.w500),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _VectorCanvas extends StatelessWidget {
  const _VectorCanvas({required this.diagram, required this.darkBoard});
  final Map<String, dynamic> diagram;
  final bool darkBoard;

  @override
  Widget build(BuildContext context) {
    final vectors = (diagram['vectors'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final resultant = (diagram['resultant'] ?? '').toString();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 118,
          width: double.infinity,
          child: CustomPaint(painter: _VectorPainter(vectors: vectors, darkBoard: darkBoard)),
        ),
        if (resultant.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: darkBoard ? const Color(0x28FF5A00) : const Color(0xFFFFF7ED),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              resultant,
              style: TextStyle(
                color: darkBoard ? const Color(0xFFFFA66B) : const Color(0xFFD9531E),
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}

class _VectorPainter extends CustomPainter {
  _VectorPainter({required this.vectors, required this.darkBoard});
  final List<Map<String, dynamic>> vectors;
  final bool darkBoard;

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width * 0.28, size.height * 0.78);
    final axisPaint = Paint()
      ..color = darkBoard ? const Color(0xFF475569) : const Color(0xFFCBD5E1)
      ..strokeWidth = 1.2;
    canvas.drawLine(Offset(20, origin.dy), Offset(size.width - 20, origin.dy), axisPaint);
    canvas.drawLine(Offset(origin.dx, 14), Offset(origin.dx, size.height - 10), axisPaint);

    final list = vectors.isEmpty
        ? [
            {'label': 'A', 'angle_deg': 0, 'color': 'orange'},
            {'label': 'B', 'angle_deg': 55, 'color': 'blue'},
          ]
        : vectors;

    for (final v in list) {
      final deg = (double.tryParse(v['angle_deg']?.toString() ?? '0') ?? 0) * math.pi / 180;
      final cName = (v['color'] ?? 'orange').toString();
      final col = cName == 'blue'
          ? (darkBoard ? const Color(0xFF60A5FA) : const Color(0xFF2563EB))
          : cName == 'green'
              ? (darkBoard ? const Color(0xFF34D399) : const Color(0xFF059669))
              : const Color(0xFFFF7A2F);
      const len = 76.0;
      final end = Offset(origin.dx + len * math.cos(deg), origin.dy - len * math.sin(deg));
      final p = Paint()
        ..color = col
        ..strokeWidth = 2.4;
      canvas.drawLine(origin, end, p);
      final angle = math.atan2(end.dy - origin.dy, end.dx - origin.dx);
      const head = 7.5;
      canvas.drawPath(
        Path()
          ..moveTo(end.dx, end.dy)
          ..lineTo(end.dx - head * math.cos(angle - 0.45), end.dy - head * math.sin(angle - 0.45))
          ..lineTo(end.dx - head * math.cos(angle + 0.45), end.dy - head * math.sin(angle + 0.45))
          ..close(),
        Paint()..color = col,
      );

      final tp = TextPainter(
        text: TextSpan(
          text: (v['label'] ?? '').toString(),
          style: TextStyle(color: col, fontSize: 11.5, fontWeight: FontWeight.w800),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(end.dx + 4, end.dy - 10));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _GraphCanvas extends StatelessWidget {
  const _GraphCanvas({required this.diagram, required this.darkBoard});
  final Map<String, dynamic> diagram;
  final bool darkBoard;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 120,
      width: double.infinity,
      child: CustomPaint(
        painter: _GraphPainter(
          xLabel: (diagram['x_label'] ?? 'x').toString(),
          yLabel: (diagram['y_label'] ?? 'y').toString(),
          curve: (diagram['curve'] ?? 'linear_up').toString(),
          darkBoard: darkBoard,
        ),
      ),
    );
  }
}

class _GraphPainter extends CustomPainter {
  _GraphPainter({required this.xLabel, required this.yLabel, required this.curve, required this.darkBoard});
  final String xLabel;
  final String yLabel;
  final String curve;
  final bool darkBoard;

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(42, size.height - 24);
    final top = Offset(42, 14);
    final right = Offset(size.width - 20, size.height - 24);

    final axisPaint = Paint()
      ..color = darkBoard ? const Color(0xFFCBD5E1) : const Color(0xFF334155)
      ..strokeWidth = 1.6;
    canvas.drawLine(origin, top, axisPaint);
    canvas.drawLine(origin, right, axisPaint);

    final curvePaint = Paint()
      ..color = const Color(0xFFFF7A2F)
      ..strokeWidth = 2.6
      ..style = PaintingStyle.stroke;

    final path = Path();
    const steps = 40;
    final w = right.dx - origin.dx - 12;
    final h = origin.dy - top.dy - 10;

    for (int i = 0; i <= steps; i++) {
      final t = i / steps;
      double yNorm;
      switch (curve) {
        case 'linear_down':
          yNorm = 1.0 - t * 0.85;
          break;
        case 'parabola':
          yNorm = t * t;
          break;
        case 'hyperbola':
          yNorm = 0.12 + 0.85 / (1 + 4 * t);
          break;
        case 'sigmoid':
          yNorm = 1 / (1 + math.exp(-8 * (t - 0.5)));
          break;
        case 'linear_up':
        default:
          yNorm = 0.1 + t * 0.85;
          break;
      }
      final px = origin.dx + 6 + t * w;
      final py = origin.dy - yNorm * h;
      if (i == 0) {
        path.moveTo(px, py);
      } else {
        path.lineTo(px, py);
      }
    }
    canvas.drawPath(path, curvePaint);

    final labelCol = darkBoard ? const Color(0xFFE2E8F0) : const Color(0xFF475569);
    final tx = TextPainter(
      text: TextSpan(text: xLabel, style: TextStyle(color: labelCol, fontSize: 10.5, fontWeight: FontWeight.w700)),
      textDirection: TextDirection.ltr,
    )..layout();
    tx.paint(canvas, Offset(right.dx - tx.width, origin.dy + 4));

    final ty = TextPainter(
      text: TextSpan(text: yLabel, style: TextStyle(color: labelCol, fontSize: 10.5, fontWeight: FontWeight.w700)),
      textDirection: TextDirection.ltr,
    )..layout();
    ty.paint(canvas, Offset(6, top.dy));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _FlowchartCanvas extends StatelessWidget {
  const _FlowchartCanvas({required this.diagram, required this.darkBoard});
  final Map<String, dynamic> diagram;
  final bool darkBoard;

  @override
  Widget build(BuildContext context) {
    final steps = (diagram['steps'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    if (steps.isEmpty) return const SizedBox.shrink();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < steps.length; i++) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: darkBoard
                  ? (i == 0
                      ? const Color(0x28FF5A00)
                      : i == steps.length - 1
                          ? const Color(0x2410B981)
                          : const Color(0xFF1E293B))
                  : (i == 0
                      ? const Color(0xFFFFF7ED)
                      : i == steps.length - 1
                          ? const Color(0xFFECFDF5)
                          : const Color(0xFFF8FAFC)),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: i == 0
                    ? const Color(0xFFFF5A00).withValues(alpha: 0.65)
                    : i == steps.length - 1
                        ? const Color(0xFF10B981).withValues(alpha: 0.65)
                        : (darkBoard ? const Color(0xFF475569) : const Color(0xFFCBD5E1)),
              ),
            ),
            child: Column(
              children: [
                Text(
                  (steps[i]['label'] ?? '').toString(),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: darkBoard ? Colors.white : const Color(0xFF0F172A),
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if ((steps[i]['sub'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    steps[i]['sub'].toString(),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: darkBoard ? Colors.white70 : const Color(0xFF475569),
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (i < steps.length - 1)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 2),
              child: Icon(Icons.arrow_downward_rounded, size: 15, color: Color(0xFFFF7A2F)),
            ),
        ],
      ],
    );
  }
}

class _ReactionCanvas extends StatelessWidget {
  const _ReactionCanvas({required this.diagram, required this.darkBoard});
  final Map<String, dynamic> diagram;
  final bool darkBoard;

  @override
  Widget build(BuildContext context) {
    final reactants = (diagram['reactants'] ?? '').toString();
    final condition = (diagram['condition'] ?? '').toString();
    final products = (diagram['products'] ?? '').toString();
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: darkBoard ? const Color(0xFF1E293B) : const Color(0xFFFFFBF7),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: darkBoard ? const Color(0x66FF5A00) : const Color(0xFFFED7AA)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              reactants,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: darkBoard ? Colors.white : const Color(0xFF1E293B),
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(
              children: [
                if (condition.isNotEmpty)
                  Text(
                    condition,
                    style: const TextStyle(color: Color(0xFFFFA66B), fontSize: 10, fontWeight: FontWeight.w700),
                  ),
                const Icon(Icons.arrow_forward_rounded, color: Color(0xFFFF7A2F), size: 20),
              ],
            ),
          ),
          Expanded(
            child: Text(
              products,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: darkBoard ? const Color(0xFF34D399) : const Color(0xFF047857),
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ComparisonCanvas extends StatelessWidget {
  const _ComparisonCanvas({required this.diagram, required this.darkBoard});
  final Map<String, dynamic> diagram;
  final bool darkBoard;

  @override
  Widget build(BuildContext context) {
    final lTitle = (diagram['left_title'] ?? 'Case A').toString();
    final rTitle = (diagram['right_title'] ?? 'Case B').toString();
    final lItems = (diagram['left_items'] as List? ?? []).map((e) => e.toString()).toList();
    final rItems = (diagram['right_items'] as List? ?? []).map((e) => e.toString()).toList();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _col(lTitle, lItems, const Color(0xFFFF7A2F))),
        const SizedBox(width: 8),
        Expanded(child: _col(rTitle, rItems, darkBoard ? const Color(0xFF60A5FA) : const Color(0xFF2563EB))),
      ],
    );
  }

  Widget _col(String title, List<String> items, Color color) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: darkBoard ? 0.14 : 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          for (final it in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                '• $it',
                style: TextStyle(
                  color: darkBoard ? Colors.white.withValues(alpha: 0.9) : const Color(0xFF334155),
                  fontSize: 11,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
