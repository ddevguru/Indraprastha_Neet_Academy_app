import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'na_ai_diagrams.dart';

/// Renders crisp schematic vector/apparatus diagrams for presentation slides.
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
    final type = (diagram['type'] ?? '').toString().toLowerCase().trim();
    final title = (diagram['title'] ?? '').toString();
    final caption = (diagram['caption'] ?? '').toString();
    final resolvedDiagId = diagramId ?? diagram['diagram_id']?.toString();

    const validBioSvgIds = {
      'taxonomic_hierarchy',
      'binomial_nomenclature',
      'living_characteristics_flowchart',
      'chloroplast_structure',
      'photosynthesis_light_dark_reaction',
    };
    if (resolvedDiagId != null && validBioSvgIds.contains(resolvedDiagId)) {
      return NaAiBiologyDiagram(diagramId: resolvedDiagId, caption: caption);
    }

    Widget body;
    switch (type) {
      case 'scene':
      case 'schematic':
      case 'apparatus':
        body = _SceneCanvas(diagram: diagram, darkBoard: darkBoard);
        break;
      case 'gel_electrophoresis':
        body = _GelElectrophoresisCanvas(darkBoard: darkBoard);
        break;
      case 'pcr':
        body = _PcrCanvas(darkBoard: darkBoard);
        break;
      case 'plasmid_pbr322':
      case 'plasmid':
        body = _PlasmidCanvas(darkBoard: darkBoard);
        break;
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
        if ((diagram['elements'] is List) && (diagram['elements'] as List).isNotEmpty) {
          body = _SceneCanvas(diagram: diagram, darkBoard: darkBoard);
        } else {
          body = _FlowchartCanvas(diagram: diagram, darkBoard: darkBoard);
        }
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
          ],
          body,
          if (caption.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              caption,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: darkBoard ? const Color(0xFFFFA66B) : const Color(0xFF6B7280),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

Color _diagramColor(String? name, bool darkBoard) {
  switch ((name ?? '').toLowerCase().trim()) {
    case 'orange':
    case 'amber':
      return const Color(0xFFFF7A2F);
    case 'blue':
    case 'cyan':
      return darkBoard ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
    case 'green':
    case 'emerald':
      return darkBoard ? const Color(0xFF34D399) : const Color(0xFF059669);
    case 'red':
      return darkBoard ? const Color(0xFFFF5E5E) : const Color(0xFFDC2626);
    case 'purple':
    case 'violet':
      return darkBoard ? const Color(0xFFA78BFA) : const Color(0xFF7C3AED);
    case 'yellow':
      return const Color(0xFFFBBF24);
    case 'slate':
    case 'grey':
    case 'gray':
      return darkBoard ? const Color(0xFF64748B) : const Color(0xFF94A3B8);
    case 'white':
    default:
      return darkBoard ? Colors.white : const Color(0xFF1E293B);
  }
}

/// Universal 300x170 vector diagram renderer for ANY NCERT Physics/Chemistry/Biology apparatus or schematic.
class _SceneCanvas extends StatelessWidget {
  const _SceneCanvas({required this.diagram, required this.darkBoard});
  final Map<String, dynamic> diagram;
  final bool darkBoard;

  @override
  Widget build(BuildContext context) {
    final elements = (diagram['elements'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    return AspectRatio(
      aspectRatio: 300 / 170,
      child: CustomPaint(
        painter: _ScenePainter(elements: elements, darkBoard: darkBoard),
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter({required this.elements, required this.darkBoard});
  final List<Map<String, dynamic>> elements;
  final bool darkBoard;

  double _num(dynamic v, double fallback) =>
      double.tryParse(v?.toString() ?? '') ?? fallback;

  Offset? _toOffset(dynamic pt, double sx, double sy) {
    if (pt is List && pt.length >= 2) {
      return Offset(_num(pt[0], 0) * sx, _num(pt[1], 0) * sy);
    }
    if (pt is Map) {
      return Offset(_num(pt['x'], 0) * sx, _num(pt['y'], 0) * sy);
    }
    return null;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 300.0;
    final sy = size.height / 170.0;
    final sMin = math.min(sx, sy);

    for (final el in elements) {
      final shape = (el['shape'] ?? el['type'] ?? '').toString().toLowerCase();
      final col = _diagramColor(el['color']?.toString(), darkBoard);
      final fill = el['fill'] == true;
      final strokeW = _num(el['width'], 1.8);
      final label = (el['label'] ?? el['text'] ?? '').toString();

      switch (shape) {
        case 'rect':
        case 'box':
        case 'well':
          final x = _num(el['x'], 20) * sx;
          final y = _num(el['y'], 20) * sy;
          final w = _num(el['w'] ?? el['width_val'], 60) * sx;
          final h = _num(el['h'] ?? el['height'], 30) * sy;
          final r = _num(el['radius'], 4) * sMin;
          final rr = RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));
          if (fill || shape == 'well') {
            canvas.drawRRect(
              rr,
              Paint()..color = col.withValues(alpha: shape == 'well' ? 0.35 : 0.16),
            );
          }
          canvas.drawRRect(
            rr,
            Paint()
              ..color = col
              ..style = PaintingStyle.stroke
              ..strokeWidth = strokeW,
          );
          if (label.isNotEmpty) {
            _paintLabel(
              canvas,
              label,
              Offset(x + w / 2, y + h / 2),
              darkBoard ? Colors.white : const Color(0xFF1E293B),
              9.5,
              centered: true,
              maxWidth: w - 6,
            );
          }
          break;

        case 'band':
          final x = _num(el['x'], 100) * sx;
          final y = _num(el['y'], 50) * sy;
          final w = _num(el['w'], 7) * sx;
          final h = _num(el['h'], 18) * sy;
          final rr = RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), const Radius.circular(3));
          canvas.drawRRect(rr, Paint()..color = col);
          if (label.isNotEmpty) {
            _paintLabel(canvas, label, Offset(x + w / 2, y + h + 8), col, 8.5, centered: true);
          }
          break;

        case 'circle':
          final cx = _num(el['x'] ?? el['cx'], 150) * sx;
          final cy = _num(el['y'] ?? el['cy'], 85) * sy;
          final r = _num(el['r'] ?? el['radius'], 22) * sMin;
          if (fill) {
            canvas.drawCircle(Offset(cx, cy), r, Paint()..color = col.withValues(alpha: 0.18));
          }
          canvas.drawCircle(
            Offset(cx, cy),
            r,
            Paint()
              ..color = col
              ..style = PaintingStyle.stroke
              ..strokeWidth = strokeW,
          );
          if (label.isNotEmpty) {
            _paintLabel(
              canvas,
              label,
              Offset(cx, cy),
              darkBoard ? Colors.white : const Color(0xFF1E293B),
              9.5,
              centered: true,
              maxWidth: r * 1.8,
            );
          }
          break;

        case 'oval':
        case 'ellipse':
          final cx = _num(el['x'] ?? el['cx'], 150) * sx;
          final cy = _num(el['y'] ?? el['cy'], 85) * sy;
          final rx = _num(el['rx'], 40) * sx;
          final ry = _num(el['ry'], 22) * sy;
          final rect = Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2);
          if (fill) {
            canvas.drawOval(rect, Paint()..color = col.withValues(alpha: 0.16));
          }
          canvas.drawOval(
            rect,
            Paint()
              ..color = col
              ..style = PaintingStyle.stroke
              ..strokeWidth = strokeW,
          );
          if (label.isNotEmpty) {
            _paintLabel(
              canvas,
              label,
              Offset(cx, cy),
              darkBoard ? Colors.white : const Color(0xFF1E293B),
              9.5,
              centered: true,
              maxWidth: rx * 1.7,
            );
          }
          break;

        case 'polygon':
        case 'triangle':
          final rawVerts = (el['points'] ?? el['vertices'] as List? ?? []);
          if (rawVerts is List && rawVerts.length >= 3) {
            final path = Path();
            double sumX = 0, sumY = 0;
            int cnt = 0;
            for (final pt in rawVerts) {
              final off = _toOffset(pt, sx, sy);
              if (off != null) {
                sumX += off.dx;
                sumY += off.dy;
                if (cnt == 0) {
                  path.moveTo(off.dx, off.dy);
                } else {
                  path.lineTo(off.dx, off.dy);
                }
                cnt++;
              }
            }
            if (cnt >= 3) {
              path.close();
              if (fill) {
                canvas.drawPath(path, Paint()..color = col.withValues(alpha: 0.16));
              }
              canvas.drawPath(
                path,
                Paint()
                  ..color = col
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = strokeW,
              );
              if (label.isNotEmpty) {
                _paintLabel(
                  canvas,
                  label,
                  Offset(sumX / cnt, sumY / cnt),
                  darkBoard ? Colors.white : const Color(0xFF1E293B),
                  9.5,
                  centered: true,
                );
              }
            }
          }
          break;

        case 'arc':
          final cx = _num(el['x'] ?? el['cx'], 150) * sx;
          final cy = _num(el['y'] ?? el['cy'], 85) * sy;
          final r = _num(el['r'] ?? el['radius'], 30) * sMin;
          final startDeg = _num(el['start_deg'], 0) * math.pi / 180;
          final sweepDeg = _num(el['sweep_deg'], 180) * math.pi / 180;
          canvas.drawArc(
            Rect.fromCircle(center: Offset(cx, cy), radius: r),
            startDeg,
            sweepDeg,
            false,
            Paint()
              ..color = col
              ..style = PaintingStyle.stroke
              ..strokeWidth = strokeW,
          );
          break;

        case 'wave':
          final x1 = _num(el['x1'], 30) * sx;
          final y1 = _num(el['y1'], 85) * sy;
          final x2 = _num(el['x2'], 270) * sx;
          final amp = _num(el['amplitude'], 16) * sy;
          final cycles = _num(el['cycles'], 3).clamp(1, 10);
          final path = Path();
          const steps = 60;
          for (int i = 0; i <= steps; i++) {
            final t = i / steps;
            final px = x1 + (x2 - x1) * t;
            final py = y1 - amp * math.sin(t * cycles * 2 * math.pi);
            if (i == 0) {
              path.moveTo(px, py);
            } else {
              path.lineTo(px, py);
            }
          }
          canvas.drawPath(
            path,
            Paint()
              ..color = col
              ..style = PaintingStyle.stroke
              ..strokeWidth = strokeW,
          );
          if (label.isNotEmpty) {
            _paintLabel(canvas, label, Offset((x1 + x2) / 2, y1 - amp - 10), col, 9.5, centered: true, bold: true);
          }
          break;

        case 'line':
        case 'arrow':
          final p1 = Offset(_num(el['x1'], 20) * sx, _num(el['y1'], 85) * sy);
          final p2 = Offset(_num(el['x2'], 260) * sx, _num(el['y2'], 85) * sy);
          final paint = Paint()
            ..color = col
            ..strokeWidth = strokeW
            ..strokeCap = StrokeCap.round;
          if (el['dashed'] == true) {
            _drawDashedLine(canvas, p1, p2, paint);
          } else {
            canvas.drawLine(p1, p2, paint);
          }
          if (shape == 'arrow') {
            final angle = math.atan2(p2.dy - p1.dy, p2.dx - p1.dx);
            const head = 7.0;
            canvas.drawPath(
              Path()
                ..moveTo(p2.dx, p2.dy)
                ..lineTo(p2.dx - head * math.cos(angle - 0.48), p2.dy - head * math.sin(angle - 0.48))
                ..lineTo(p2.dx - head * math.cos(angle + 0.48), p2.dy - head * math.sin(angle + 0.48))
                ..close(),
              Paint()..color = col,
            );
          }
          if (label.isNotEmpty) {
            _paintLabel(
              canvas,
              label,
              Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2 - 10),
              col,
              9.5,
              centered: true,
              bold: true,
            );
          }
          break;

        case 'curve':
          final rawPts = (el['points'] as List? ?? []).whereType<List>().toList();
          if (rawPts.length >= 2) {
            final path = Path();
            for (int i = 0; i < rawPts.length; i++) {
              final px = _num(rawPts[i][0], 0) * sx;
              final py = _num(rawPts[i][1], 0) * sy;
              if (i == 0) {
                path.moveTo(px, py);
              } else {
                path.lineTo(px, py);
              }
            }
            canvas.drawPath(
              path,
              Paint()
                ..color = col
                ..style = PaintingStyle.stroke
                ..strokeWidth = strokeW,
            );
            if (label.isNotEmpty) {
              final mid = rawPts[rawPts.length ~/ 2];
              _paintLabel(canvas, label, Offset(_num(mid[0], 150) * sx, _num(mid[1], 60) * sy - 10), col, 9.5, centered: true, bold: true);
            }
          }
          break;

        case 'text':
        case 'label':
          final x = _num(el['x'], 150) * sx;
          final y = _num(el['y'], 20) * sy;
          final fSize = _num(el['size'], 10.0);
          _paintLabel(canvas, label, Offset(x, y), col, fSize, centered: true, bold: el['bold'] != false);
          break;
      }
    }
  }

  void _drawDashedLine(Canvas canvas, Offset p1, Offset p2, Paint paint) {
    final total = (p2 - p1).distance;
    if (total <= 0) return;
    final dir = (p2 - p1) / total;
    double d = 0;
    while (d < total) {
      final end = math.min(d + 5, total);
      canvas.drawLine(p1 + dir * d, p1 + dir * end, paint);
      d += 9;
    }
  }

  void _paintLabel(
    Canvas canvas,
    String txt,
    Offset pos,
    Color col,
    double size, {
    bool centered = false,
    bool bold = false,
    double maxWidth = 220,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: txt,
        style: TextStyle(
          color: col,
          fontSize: size,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          height: 1.15,
        ),
      ),
      textAlign: centered ? TextAlign.center : TextAlign.left,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth.clamp(30.0, 260.0));
    final offset = centered ? Offset(pos.dx - tp.width / 2, pos.dy - tp.height / 2) : pos;
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

/// Dedicated NCERT Class 12 Biotechnology Gel Electrophoresis Diagram
class _GelElectrophoresisCanvas extends StatelessWidget {
  const _GelElectrophoresisCanvas({required this.darkBoard});
  final bool darkBoard;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 300 / 168,
      child: CustomPaint(painter: _GelPainter(darkBoard: darkBoard)),
    );
  }
}

class _GelPainter extends CustomPainter {
  _GelPainter({required this.darkBoard});
  final bool darkBoard;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 300.0;
    final sy = size.height / 168.0;

    // Agarose gel slab
    final gelRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(28 * sx, 28 * sy, 244 * sx, 102 * sy),
      const Radius.circular(8),
    );
    canvas.drawRRect(gelRect, Paint()..color = const Color(0xFF1E293B).withValues(alpha: darkBoard ? 0.85 : 0.08));
    canvas.drawRRect(
      gelRect,
      Paint()
        ..color = const Color(0xFF60A5FA)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    // Cathode (-) left & Anode (+) right
    _txt(canvas, 'Cathode (-)', Offset(42 * sx, 14 * sy), const Color(0xFFFF5E5E), 10, bold: true);
    _txt(canvas, 'Anode (+)', Offset(258 * sx, 14 * sy), const Color(0xFF34D399), 10, bold: true);

    // Sample wells on left
    for (int i = 0; i < 4; i++) {
      final wy = (38 + i * 21) * sy;
      final well = RRect.fromRectAndRadius(
        Rect.fromLTWH(40 * sx, wy, 14 * sx, 13 * sy),
        const Radius.circular(2),
      );
      canvas.drawRRect(well, Paint()..color = const Color(0xFF0F172A));
      canvas.drawRRect(
        well,
        Paint()
          ..color = const Color(0xFF94A3B8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
    _txt(canvas, 'Wells', Offset(47 * sx, 122 * sy), const Color(0xFFCBD5E1), 9, bold: true);

    // DNA bands sorted by size (largest near wells -> smallest farthest towards anode)
    final bandX = [74.0, 108.0, 146.0, 190.0, 232.0];
    final bandThick = [6.5, 5.2, 4.2, 3.4, 2.6];
    for (int lane = 0; lane < 4; lane++) {
      final wy = (39 + lane * 21) * sy;
      for (int b = 0; b < bandX.length; b++) {
        if ((lane + b) % 4 == 3) continue; // realistic variation across lanes
        final r = RRect.fromRectAndRadius(
          Rect.fromLTWH(bandX[b] * sx, wy, bandThick[b] * sx, 11 * sy),
          const Radius.circular(2),
        );
        canvas.drawRRect(r, Paint()..color = const Color(0xFFFF7A2F));
      }
    }

    // Labels for largest & smallest DNA fragments
    _txt(canvas, 'Largest\n(near wells)', Offset(82 * sx, 120 * sy), const Color(0xFFFFA66B), 8.5);
    _txt(canvas, 'Smallest\n(moves farthest)', Offset(228 * sx, 120 * sy), const Color(0xFF34D399), 8.5);

    // Migration direction arrow at bottom
    final a1 = Offset(66 * sx, 148 * sy);
    final a2 = Offset(236 * sx, 148 * sy);
    canvas.drawLine(a1, a2, Paint()..color = const Color(0xFFFF7A2F)..strokeWidth = 2.0);
    canvas.drawPath(
      Path()
        ..moveTo(a2.dx, a2.dy)
        ..lineTo(a2.dx - 7, a2.dy - 4.5)
        ..lineTo(a2.dx - 7, a2.dy + 4.5)
        ..close(),
      Paint()..color = const Color(0xFFFF7A2F),
    );
    _txt(canvas, 'DNA (-) moves towards Anode (+)', Offset(150 * sx, 160 * sy), Colors.white, 9.5, bold: true);
  }

  void _txt(Canvas canvas, String text, Offset center, Color col, double size, {bool bold = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: col, fontSize: size, fontWeight: bold ? FontWeight.w800 : FontWeight.w600, height: 1.1),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PcrCanvas extends StatelessWidget {
  const _PcrCanvas({required this.darkBoard});
  final bool darkBoard;

  @override
  Widget build(BuildContext context) {
    return _FlowchartCanvas(
      darkBoard: darkBoard,
      diagram: {
        'steps': [
          {'label': '1. Denaturation (~94°C)', 'sub': 'dsDNA separates into two single strands'},
          {'label': '2. Annealing (~54°C)', 'sub': '2 sets of primers bind to 3\' ends'},
          {'label': '3. Extension (~72°C, Taq Polymerase)', 'sub': 'Thermus aquaticus enzyme synthesizes new DNA (1 billion copies)'},
        ],
      },
    );
  }
}

class _PlasmidCanvas extends StatelessWidget {
  const _PlasmidCanvas({required this.darkBoard});
  final bool darkBoard;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 300 / 168,
      child: CustomPaint(painter: _PlasmidPainter()),
    );
  }
}

class _PlasmidPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = math.min(size.width, size.height) * 0.34;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = const Color(0xFF60A5FA)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
    // ampR & tetR arcs
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -2.5,
      1.1,
      false,
      Paint()
        ..color = const Color(0xFFFF7A2F)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7,
    );
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -0.6,
      1.1,
      false,
      Paint()
        ..color = const Color(0xFF34D399)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7,
    );

    _lbl(canvas, 'pBR322', c, Colors.white, 11.5, bold: true);
    _lbl(canvas, 'ampᴿ (PstI, PvuI)', Offset(c.dx - r - 42, c.dy - 26), const Color(0xFFFFA66B), 9);
    _lbl(canvas, 'tetᴿ (BamHI, SalI)', Offset(c.dx + r + 42, c.dy + 6), const Color(0xFF34D399), 9);
    _lbl(canvas, 'EcoRI / ClaI / HindIII', Offset(c.dx, c.dy - r - 12), const Color(0xFF60A5FA), 9);
    _lbl(canvas, 'ori  &  rop', Offset(c.dx, c.dy + r + 12), Colors.white70, 9);
  }

  void _lbl(Canvas canvas, String txt, Offset center, Color col, double s, {bool bold = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: txt,
        style: TextStyle(color: col, fontSize: s, fontWeight: bold ? FontWeight.w800 : FontWeight.w600),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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

    for (int i = 0; i < list.length; i++) {
      final v = list[i];
      final deg = (double.tryParse(v['angle_deg']?.toString() ?? '0') ?? 0) * math.pi / 180;
      final col = _diagramColor(v['color']?.toString(), darkBoard);
      const len = 70.0;
      final end = Offset(origin.dx + len * math.cos(deg), origin.dy - len * math.sin(deg));
      canvas.drawLine(origin, end, Paint()..color = col..strokeWidth = 2.4);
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
          style: TextStyle(color: col, fontSize: 11, fontWeight: FontWeight.w800),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(end.dx + 6, end.dy - 8 - (i * 10)));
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
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: steps.length >= 4 ? 4.5 : 7),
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
                    fontSize: steps.length >= 4 ? 11.2 : 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if ((steps[i]['sub'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 1.5),
                  Text(
                    steps[i]['sub'].toString(),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: darkBoard ? Colors.white70 : const Color(0xFF475569),
                      fontSize: steps.length >= 4 ? 9.8 : 10.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (i < steps.length - 1)
            Padding(
              padding: EdgeInsets.symmetric(vertical: steps.length >= 4 ? 1 : 2),
              child: Icon(
                Icons.arrow_downward_rounded,
                size: steps.length >= 4 ? 13 : 15,
                color: const Color(0xFFFF7A2F),
              ),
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
