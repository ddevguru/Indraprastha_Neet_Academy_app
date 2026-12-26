import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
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
    final imageUrl = (diagram['image_url'] ?? '').toString().trim();

    if ((type == 'image_url' || type == 'textbook_image' || imageUrl.isNotEmpty) && imageUrl.isNotEmpty) {
      final fallbackType = (diagram['fallback_type'] ?? '').toString().toLowerCase().trim();
      final fallbackKey = fallbackType.isNotEmpty ? fallbackType : (resolvedDiagId ?? '');
      final fallbackWidget = fallbackKey.isNotEmpty
          ? _buildVectorBody(fallbackKey, diagram, darkBoard)
          : const SizedBox(
              height: 150,
              child: Center(child: CircularProgressIndicator(color: Color(0xFFFF5A00), strokeWidth: 2.2)),
            );

      return _wrapDiagramCard(
        title: title,
        caption: caption,
        darkBoard: darkBoard,
        body: Container(
          constraints: const BoxConstraints(maxHeight: 195),
          width: double.infinity,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFFFAFBFD),
            borderRadius: BorderRadius.circular(12),
          ),
          child: CachedNetworkImage(
            imageUrl: imageUrl,
            httpHeaders: const {'User-Agent': 'IndraprasthaNEETAcademy/1.0'},
            fit: BoxFit.contain,
            placeholder: (ctx, url) => fallbackWidget,
            errorWidget: (ctx, url, err) => fallbackWidget,
          ),
        ),
      );
    }

    const validBioSvgIds = {
      'taxonomic_hierarchy',
      'binomial_nomenclature',
      'living_characteristics_flowchart',
      'photosynthesis_light_dark_reaction',
    };
    if (resolvedDiagId != null && validBioSvgIds.contains(resolvedDiagId)) {
      return NaAiBiologyDiagram(diagramId: resolvedDiagId, caption: caption);
    }

    final bioSwitchKey = resolvedDiagId ?? type;
    final body = _buildVectorBody(bioSwitchKey, diagram, darkBoard);
    return _wrapDiagramCard(title: title, caption: caption, darkBoard: darkBoard, body: body);
  }

  Widget _buildVectorBody(String key, Map<String, dynamic> diagram, bool darkBoard) {
    switch (key) {
      case 'nephron':
        return const _NephronCanvas();
      case 'human_heart':
      case 'heart':
      case 'cardiac_cycle':
        return const _HeartCanvas();
      case 'neuron':
      case 'synapse':
        return const _NeuronCanvas();
      case 'chloroplast':
      case 'chloroplast_structure':
        return const _ChloroplastBioCanvas();
      case 'mitochondria':
      case 'mitochondrion':
        return const _MitochondriaCanvas();
      case 'dna_replication':
      case 'replication_fork':
        return const _DnaReplicationCanvas();
      case 'antibody':
      case 'igg':
        return const _AntibodyCanvas();
      case 'convex_lens':
      case 'lens':
        return const _ConvexLensCanvas();
      case 'concave_lens':
        return const _ConcaveLensCanvas();
      case 'concave_mirror':
      case 'mirror':
        return const _ConcaveMirrorCanvas();
      case 'galvanic_cell':
      case 'daniell_cell':
      case 'electrochemical_cell':
        return const _GalvanicCellCanvas();
      case 'projectile':
        return const _ProjectileCanvas();
      case 'wheatstone_bridge':
      case 'circuit':
        return const _WheatstoneCanvas();
      case 'energy_profile':
        return const _EnergyProfileCanvas();
      case 'benzene':
        return const _BenzeneCanvas();
      case 'scene':
      case 'schematic':
      case 'apparatus':
        return _SceneCanvas(diagram: diagram, darkBoard: darkBoard);
      case 'gel_electrophoresis':
        return _GelElectrophoresisCanvas(darkBoard: darkBoard);
      case 'pcr':
        return _PcrCanvas(darkBoard: darkBoard);
      case 'plasmid_pbr322':
      case 'plasmid':
        return _PlasmidCanvas(darkBoard: darkBoard);
      case 'motion_1d':
        return _Motion1dCanvas(diagram: diagram, darkBoard: darkBoard);
      case 'vector':
        return _VectorCanvas(diagram: diagram, darkBoard: darkBoard);
      case 'graph':
        return _GraphCanvas(diagram: diagram, darkBoard: darkBoard);
      case 'reaction':
        return _ReactionCanvas(diagram: diagram, darkBoard: darkBoard);
      case 'comparison':
        return _ComparisonCanvas(diagram: diagram, darkBoard: darkBoard);
      case 'flowchart':
      default:
        if ((diagram['elements'] is List) && (diagram['elements'] as List).isNotEmpty) {
          return _SceneCanvas(diagram: diagram, darkBoard: darkBoard);
        }
        return _FlowchartCanvas(diagram: diagram, darkBoard: darkBoard);
    }
  }

  Widget _wrapDiagramCard({
    required String title,
    required String caption,
    required bool darkBoard,
    required Widget body,
  }) {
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
    case 'black':
      return darkBoard ? Colors.white70 : Colors.black87;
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
    final queuedLabels = <({String txt, Offset pos, Color col, double size, double maxW, bool pill})>[];

    void queueLabel(String txt, Offset pos, Color col, double fSize, {double maxWidth = 200, bool pill = false}) {
      if (txt.trim().isEmpty) return;
      queuedLabels.add((txt: txt.trim(), pos: pos, col: col, size: fSize, maxW: maxWidth, pill: pill));
    }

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
          queueLabel(
            label,
            Offset(x + w / 2, y + h / 2),
            darkBoard ? Colors.white : const Color(0xFF1E293B),
            9.5,
            maxWidth: math.max(36.0, w - 6),
          );
          break;

        case 'band':
          final x = _num(el['x'], 100) * sx;
          final y = _num(el['y'], 50) * sy;
          final w = _num(el['w'], 7) * sx;
          final h = _num(el['h'], 18) * sy;
          final rr = RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), const Radius.circular(3));
          canvas.drawRRect(rr, Paint()..color = col);
          queueLabel(label, Offset(x + w / 2, y + h + 10), col, 8.5, pill: true);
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
          queueLabel(
            label,
            Offset(cx, cy),
            darkBoard ? Colors.white : const Color(0xFF1E293B),
            9.5,
            maxWidth: math.max(36.0, r * 1.8),
          );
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
          queueLabel(
            label,
            Offset(cx, cy),
            darkBoard ? Colors.white : const Color(0xFF1E293B),
            9.5,
            maxWidth: math.max(36.0, rx * 1.7),
          );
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
              queueLabel(
                label,
                Offset(sumX / cnt, sumY / cnt),
                darkBoard ? Colors.white : const Color(0xFF1E293B),
                9.5,
                pill: true,
              );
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
          queueLabel(label, Offset((x1 + x2) / 2, y1 - amp - 12), col, 9.5, pill: true);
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
          final isMostlyVertical = (p2.dx - p1.dx).abs() < (p2.dy - p1.dy).abs();
          final lblOffset = isMostlyVertical
              ? Offset((p1.dx + p2.dx) / 2 + 18, (p1.dy + p2.dy) / 2)
              : Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2 - 12);
          queueLabel(label, lblOffset, col, 9.2, maxWidth: 110, pill: true);
          break;

        case 'curve':
          final rawPts = (el['points'] as List? ?? []);
          final pts = rawPts.map((pt) => _toOffset(pt, sx, sy)).whereType<Offset>().toList();
          if (pts.length >= 2) {
            final path = Path();
            for (int i = 0; i < pts.length; i++) {
              if (i == 0) {
                path.moveTo(pts[i].dx, pts[i].dy);
              } else {
                path.lineTo(pts[i].dx, pts[i].dy);
              }
            }
            canvas.drawPath(
              path,
              Paint()
                ..color = col
                ..style = PaintingStyle.stroke
                ..strokeWidth = strokeW,
            );
            final mid = pts[pts.length ~/ 2];
            queueLabel(label, Offset(mid.dx, mid.dy - 12), col, 9.2, maxWidth: 110, pill: true);
          }
          break;

        case 'text':
        case 'label':
          final x = _num(el['x'], 150) * sx;
          final y = _num(el['y'], 20) * sy;
          final fSize = _num(el['size'], 9.8).clamp(8.0, 12.5);
          queueLabel(label, Offset(x, y), col, fSize, maxWidth: 145, pill: true);
          break;
      }
    }

    // Pass 2: Draw labels with dark backdrop pills and collision nudging so text never overlaps lines or other labels
    final placedRects = <Rect>[];
    for (final item in queuedLabels) {
      final tp = TextPainter(
        text: TextSpan(
          text: item.txt,
          style: TextStyle(
            color: item.col,
            fontSize: item.size,
            fontWeight: FontWeight.w700,
            height: 1.15,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: item.maxW.clamp(36.0, 220.0));

      final cx = item.pos.dx.clamp(tp.width / 2 + 4.0, math.max(tp.width / 2 + 4.0, size.width - tp.width / 2 - 4.0)).toDouble();
      final cy = item.pos.dy.clamp(tp.height / 2 + 3.0, math.max(tp.height / 2 + 3.0, size.height - tp.height / 2 - 3.0)).toDouble();
      Rect box = Rect.fromCenter(center: Offset(cx, cy), width: tp.width + 8, height: tp.height + 4);

      if (item.pill) {
        for (int tries = 0; tries < 6; tries++) {
          if (!placedRects.any((r) => r.overlaps(box))) break;
          final stepY = (tries.isEven ? 1 : -1) * ((tries ~/ 2) + 1) * (tp.height + 6);
          final candY = (cy + stepY).clamp(tp.height / 2 + 3.0, math.max(tp.height / 2 + 3.0, size.height - tp.height / 2 - 3.0)).toDouble();
          box = Rect.fromCenter(center: Offset(cx, candY), width: tp.width + 8, height: tp.height + 4);
        }
      }
      placedRects.add(box);
      if (item.pill) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(box, const Radius.circular(4)),
          Paint()..color = (darkBoard ? const Color(0xFF0F131A) : Colors.white).withValues(alpha: 0.90),
        );
      }
      tp.paint(canvas, Offset(box.left + 4, box.top + 2));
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
    return AspectRatio(
      aspectRatio: 300 / 168,
      child: CustomPaint(painter: _PcrPainter()),
    );
  }
}

class _PcrPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 300.0;
    final sy = size.height / 168.0;
    final blue = Paint()..color = const Color(0xFF60A5FA)..strokeWidth = 2.4..strokeCap = StrokeCap.round;
    final orange = Paint()..color = const Color(0xFFFF7A2F)..strokeWidth = 2.2..strokeCap = StrokeCap.round;
    final green = Paint()..color = const Color(0xFF34D399)..strokeWidth = 2.2..strokeCap = StrokeCap.round;

    // Stage 1: dsDNA -> Denaturation 94°C
    _lbl(canvas, 'dsDNA', Offset(50 * sx, 14 * sy), Colors.white, 9.5, bold: true);
    canvas.drawLine(Offset(20 * sx, 28 * sy), Offset(82 * sx, 28 * sy), blue);
    canvas.drawLine(Offset(20 * sx, 34 * sy), Offset(82 * sx, 34 * sy), blue);
    _lbl(canvas, '1. Denaturation (94°C)', Offset(190 * sx, 31 * sy), const Color(0xFFFF7A2F), 9.5, bold: true);

    // Stage 2: Separated strands + Primers annealing 54°C
    canvas.drawLine(Offset(20 * sx, 68 * sy), Offset(82 * sx, 68 * sy), blue);
    canvas.drawLine(Offset(20 * sx, 92 * sy), Offset(82 * sx, 92 * sy), blue);
    canvas.drawLine(Offset(20 * sx, 74 * sy), Offset(42 * sx, 74 * sy), orange); // forward primer
    canvas.drawLine(Offset(60 * sx, 86 * sy), Offset(82 * sx, 86 * sy), orange); // reverse primer
    _lbl(canvas, 'Primers', Offset(51 * sx, 80 * sy), const Color(0xFFFFA66B), 8.2);
    _lbl(canvas, '2. Annealing (54°C)', Offset(190 * sx, 80 * sy), const Color(0xFF60A5FA), 9.5, bold: true);

    // Stage 3: Taq polymerase extension 72°C -> 2 dsDNA copies
    canvas.drawLine(Offset(20 * sx, 122 * sy), Offset(82 * sx, 122 * sy), blue);
    canvas.drawLine(Offset(20 * sx, 128 * sy), Offset(82 * sx, 128 * sy), green);
    canvas.drawLine(Offset(20 * sx, 144 * sy), Offset(82 * sx, 144 * sy), green);
    canvas.drawLine(Offset(20 * sx, 150 * sy), Offset(82 * sx, 150 * sy), blue);
    _lbl(canvas, '3. Extension (72°C, Taq pol)', Offset(190 * sx, 130 * sy), const Color(0xFF34D399), 9.5, bold: true);
    _lbl(canvas, '30 cycles → ~1 billion DNA copies', Offset(190 * sx, 150 * sy), Colors.white70, 8.8);

    // Vertical stage arrows
    for (final y in [43.0, 99.0]) {
      canvas.drawLine(Offset(51 * sx, y * sy), Offset(51 * sx, (y + 15) * sy), orange);
    }
  }

  void _lbl(Canvas canvas, String t, Offset c, Color col, double s, {bool bold = false}) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(color: col, fontSize: s, fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(c.dx - tp.width / 2, c.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

void _bioTxt(Canvas canvas, String t, Offset center, Color col, double size, {bool bold = false}) {
  final tp = TextPainter(
    text: TextSpan(text: t, style: TextStyle(color: col, fontSize: size, fontWeight: bold ? FontWeight.w800 : FontWeight.w600, height: 1.1)),
    textAlign: TextAlign.center,
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: 110);
  tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
}

class _NephronCanvas extends StatelessWidget {
  const _NephronCanvas();
  @override
  Widget build(BuildContext context) => const AspectRatio(aspectRatio: 300 / 168, child: CustomPaint(painter: _NephronPainter()));
}

class _NephronPainter extends CustomPainter {
  const _NephronPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 300.0;
    final sy = size.height / 168.0;
    final sMin = math.min(sx, sy);

    // Cortical vs Medullary divider line
    canvas.drawLine(Offset(10 * sx, 84 * sy), Offset(290 * sx, 84 * sy), Paint()..color = Colors.white24..strokeWidth = 1.0);
    _bioTxt(canvas, 'Cortex', Offset(268 * sx, 74 * sy), Colors.white54, 8.2);
    _bioTxt(canvas, 'Medulla', Offset(268 * sx, 94 * sy), Colors.white54, 8.2);

    // Double-walled Bowman's capsule cup
    canvas.drawArc(
      Rect.fromCircle(center: Offset(58 * sx, 44 * sy), radius: 23 * sMin),
      -2.25,
      4.5,
      false,
      Paint()..color = const Color(0xFFFBBF24)..style = PaintingStyle.stroke..strokeWidth = 2.4,
    );
    canvas.drawArc(
      Rect.fromCircle(center: Offset(58 * sx, 44 * sy), radius: 18 * sMin),
      -2.15,
      4.3,
      false,
      Paint()..color = const Color(0xFFFBBF24).withValues(alpha: 0.55)..style = PaintingStyle.stroke..strokeWidth = 1.5,
    );
    // Glomerulus capillary loops inside cup
    canvas.drawCircle(Offset(55 * sx, 44 * sy), 11 * sMin, Paint()..color = const Color(0xFFFF5E5E).withValues(alpha: 0.38));
    canvas.drawCircle(Offset(55 * sx, 44 * sy), 11 * sMin, Paint()..color = const Color(0xFFFF5E5E)..style = PaintingStyle.stroke..strokeWidth = 1.7);
    canvas.drawArc(Rect.fromCircle(center: Offset(55 * sx, 44 * sy), radius: 6 * sMin), 0.2, 4.2, false, Paint()..color = const Color(0xFFFCA5A5)..style = PaintingStyle.stroke..strokeWidth = 1.4);

    // Afferent (wider) & Efferent (narrower) arterioles
    canvas.drawLine(Offset(14 * sx, 36 * sy), Offset(46 * sx, 38 * sy), Paint()..color = const Color(0xFFFF5E5E)..strokeWidth = 3.2);
    canvas.drawLine(Offset(46 * sx, 50 * sy), Offset(18 * sx, 56 * sy), Paint()..color = const Color(0xFFFB7185)..strokeWidth = 1.7);

    // PCT (convoluted thick upper left) -> Thin Descending Limb -> Hairpin -> Thick Ascending Limb -> DCT
    final pctPath = Path()
      ..moveTo(77 * sx, 44 * sy)
      ..cubicTo(94 * sx, 22 * sy, 108 * sx, 68 * sy, 126 * sx, 46 * sy)
      ..lineTo(132 * sx, 84 * sy);
    canvas.drawPath(pctPath, Paint()..color = const Color(0xFFFFA66B)..style = PaintingStyle.stroke..strokeWidth = 4.2..strokeCap = StrokeCap.round);

    final descLoop = Path()
      ..moveTo(132 * sx, 84 * sy)
      ..lineTo(134 * sx, 140 * sy)
      ..quadraticBezierTo(150 * sx, 158 * sy, 166 * sx, 140 * sy)
      ..lineTo(168 * sx, 110 * sy);
    canvas.drawPath(descLoop, Paint()..color = const Color(0xFF34D399)..style = PaintingStyle.stroke..strokeWidth = 2.2..strokeCap = StrokeCap.round);

    final ascDct = Path()
      ..moveTo(168 * sx, 110 * sy)
      ..lineTo(171 * sx, 52 * sy)
      ..cubicTo(186 * sx, 30 * sy, 206 * sx, 68 * sy, 226 * sx, 46 * sy);
    canvas.drawPath(ascDct, Paint()..color = const Color(0xFFFFA66B)..style = PaintingStyle.stroke..strokeWidth = 4.2..strokeCap = StrokeCap.round);

    // Collecting duct + tributary branches
    canvas.drawLine(Offset(226 * sx, 24 * sy), Offset(226 * sx, 152 * sy), Paint()..color = const Color(0xFF60A5FA)..strokeWidth = 5.5..strokeCap = StrokeCap.round);
    canvas.drawLine(Offset(214 * sx, 92 * sy), Offset(226 * sx, 98 * sy), Paint()..color = const Color(0xFF60A5FA)..strokeWidth = 2.4);

    _bioTxt(canvas, "Bowman's\nCapsule", Offset(48 * sx, 15 * sy), const Color(0xFFFBBF24), 8.2, bold: true);
    _bioTxt(canvas, 'Glomerulus', Offset(48 * sx, 74 * sy), const Color(0xFFFF5E5E), 8.2, bold: true);
    _bioTxt(canvas, 'PCT', Offset(112 * sx, 24 * sy), const Color(0xFFFFA66B), 8.8, bold: true);
    _bioTxt(canvas, 'Loop of\nHenle', Offset(150 * sx, 122 * sy), const Color(0xFF34D399), 8.4, bold: true);
    _bioTxt(canvas, 'DCT', Offset(196 * sx, 24 * sy), const Color(0xFFFFA66B), 8.8, bold: true);
    _bioTxt(canvas, 'Collecting\nDuct', Offset(260 * sx, 128 * sy), const Color(0xFF60A5FA), 8.4, bold: true);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _HeartCanvas extends StatelessWidget {
  const _HeartCanvas();
  @override
  Widget build(BuildContext context) => const AspectRatio(aspectRatio: 300 / 168, child: CustomPaint(painter: _HeartPainter()));
}

class _HeartPainter extends CustomPainter {
  const _HeartPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 300.0;
    final sy = size.height / 168.0;

    // Superior/Inferior Vena Cava -> Right Atrium (blue vessels)
    canvas.drawLine(Offset(112 * sx, 16 * sy), Offset(116 * sx, 46 * sy), Paint()..color = const Color(0xFF60A5FA)..strokeWidth = 6);
    canvas.drawLine(Offset(112 * sx, 126 * sy), Offset(116 * sx, 98 * sy), Paint()..color = const Color(0xFF60A5FA)..strokeWidth = 5);

    // Muscular rounded Right Heart (RA + RV, deoxygenated blue)
    final rightHeart = Path()
      ..moveTo(150 * sx, 44 * sy)
      ..cubicTo(110 * sx, 38 * sy, 86 * sx, 68 * sy, 102 * sx, 108 * sy)
      ..quadraticBezierTo(116 * sx, 138 * sy, 149 * sx, 150 * sy)
      ..close();
    canvas.drawPath(rightHeart, Paint()..color = const Color(0xFF3B82F6).withValues(alpha: 0.25));
    canvas.drawPath(rightHeart, Paint()..color = const Color(0xFF60A5FA)..style = PaintingStyle.stroke..strokeWidth = 2.4);

    // Muscular rounded Left Heart (LA + LV, oxygenated red, thicker wall apex)
    final leftHeart = Path()
      ..moveTo(150 * sx, 44 * sy)
      ..cubicTo(192 * sx, 38 * sy, 214 * sx, 68 * sy, 198 * sx, 108 * sy)
      ..quadraticBezierTo(182 * sx, 140 * sy, 149 * sx, 150 * sy)
      ..close();
    canvas.drawPath(leftHeart, Paint()..color = const Color(0xFFEF4444).withValues(alpha: 0.25));
    canvas.drawPath(leftHeart, Paint()..color = const Color(0xFFFF5E5E)..style = PaintingStyle.stroke..strokeWidth = 2.8);

    // Atrio-ventricular septum line + Valve notches
    canvas.drawLine(Offset(102 * sx, 80 * sy), Offset(144 * sx, 80 * sy), Paint()..color = Colors.white54..strokeWidth = 1.6);
    canvas.drawLine(Offset(156 * sx, 80 * sy), Offset(198 * sx, 80 * sy), Paint()..color = Colors.white54..strokeWidth = 1.6);

    // Systemic Aortic Arch curving out of LV
    final aorta = Path()
      ..moveTo(160 * sx, 48 * sy)
      ..cubicTo(160 * sx, 12 * sy, 128 * sx, 10 * sy, 126 * sx, 36 * sy);
    canvas.drawPath(aorta, Paint()..color = const Color(0xFFFF5E5E)..style = PaintingStyle.stroke..strokeWidth = 4.2..strokeCap = StrokeCap.round);

    // Pulmonary Artery & Veins
    canvas.drawLine(Offset(142 * sx, 46 * sy), Offset(182 * sx, 26 * sy), Paint()..color = const Color(0xFF60A5FA)..strokeWidth = 3.2..strokeCap = StrokeCap.round);
    canvas.drawLine(Offset(204 * sx, 58 * sy), Offset(234 * sx, 56 * sy), Paint()..color = const Color(0xFFFF5E5E)..strokeWidth = 3.0);
    canvas.drawLine(Offset(204 * sx, 70 * sy), Offset(234 * sx, 70 * sy), Paint()..color = const Color(0xFFFF5E5E)..strokeWidth = 3.0);

    _bioTxt(canvas, 'Aortic Arch', Offset(148 * sx, 10 * sy), const Color(0xFFFF5E5E), 8.5, bold: true);
    _bioTxt(canvas, 'Pulmonary\nArtery', Offset(208 * sx, 24 * sy), const Color(0xFF60A5FA), 8.0);
    _bioTxt(canvas, 'RA', Offset(124 * sx, 64 * sy), const Color(0xFF93C5FD), 10, bold: true);
    _bioTxt(canvas, 'RV', Offset(128 * sx, 104 * sy), const Color(0xFF93C5FD), 10, bold: true);
    _bioTxt(canvas, 'LA', Offset(176 * sx, 64 * sy), const Color(0xFFFCA5A5), 10, bold: true);
    _bioTxt(canvas, 'LV', Offset(172 * sx, 104 * sy), const Color(0xFFFCA5A5), 10, bold: true);
    _bioTxt(canvas, 'Vena Cava', Offset(56 * sx, 42 * sy), const Color(0xFF60A5FA), 8.4, bold: true);
    _bioTxt(canvas, 'Pulmonary\nVeins', Offset(260 * sx, 64 * sy), const Color(0xFFFF5E5E), 8.2);
    _bioTxt(canvas, 'Septum', Offset(150 * sx, 159 * sy), Colors.white70, 8.2);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _NeuronCanvas extends StatelessWidget {
  const _NeuronCanvas();
  @override
  Widget build(BuildContext context) => const AspectRatio(aspectRatio: 300 / 168, child: CustomPaint(painter: _NeuronPainter()));
}

class _NeuronPainter extends CustomPainter {
  const _NeuronPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 300.0;
    final sy = size.height / 168.0;
    final c = Offset(66 * sx, 84 * sy);

    // Dendrite branches around Soma
    final dendPaint = Paint()..color = const Color(0xFFFFA66B)..strokeWidth = 2.0..strokeCap = StrokeCap.round;
    for (final ang in [-2.5, -1.9, -1.3, 1.3, 1.9, 2.5]) {
      final p1 = Offset(c.dx + 18 * math.cos(ang) * sx, c.dy + 18 * math.sin(ang) * sy);
      final p2 = Offset(c.dx + 36 * math.cos(ang) * sx, c.dy + 36 * math.sin(ang) * sy);
      canvas.drawLine(p1, p2, dendPaint);
      canvas.drawLine(p2, Offset(p2.dx + 8 * math.cos(ang - 0.4) * sx, p2.dy + 8 * math.sin(ang - 0.4) * sy), dendPaint);
    }

    // Cell body (Cyton) + Nucleus
    canvas.drawCircle(c, 22 * math.min(sx, sy), Paint()..color = const Color(0xFFFF7A2F).withValues(alpha: 0.25));
    canvas.drawCircle(c, 22 * math.min(sx, sy), Paint()..color = const Color(0xFFFF7A2F)..style = PaintingStyle.stroke..strokeWidth = 2.2);
    canvas.drawCircle(c, 8 * math.min(sx, sy), Paint()..color = const Color(0xFFA78BFA));

    // Axon shaft
    canvas.drawLine(Offset(88 * sx, 84 * sy), Offset(246 * sx, 84 * sy), Paint()..color = const Color(0xFFFFA66B)..strokeWidth = 2.8);

    // Myelin sheath segments (Schwann cells) separated by Nodes of Ranvier
    for (int i = 0; i < 4; i++) {
      final mx = (100 + i * 36) * sx;
      final rr = RRect.fromRectAndRadius(Rect.fromLTWH(mx, 73 * sy, 28 * sx, 22 * sy), const Radius.circular(8));
      canvas.drawRRect(rr, Paint()..color = const Color(0xFF60A5FA).withValues(alpha: 0.30));
      canvas.drawRRect(rr, Paint()..color = const Color(0xFF60A5FA)..style = PaintingStyle.stroke..strokeWidth = 1.6);
    }

    // Axon terminals & Synaptic knobs
    for (final dy in [-24.0, 0.0, 24.0]) {
      final end = Offset(276 * sx, (84 + dy) * sy);
      canvas.drawLine(Offset(246 * sx, 84 * sy), end, dendPaint);
      canvas.drawCircle(end, 4 * math.min(sx, sy), Paint()..color = const Color(0xFF34D399));
    }

    _bioTxt(canvas, 'Dendrites', Offset(32 * sx, 28 * sy), const Color(0xFFFFA66B), 8.5, bold: true);
    _bioTxt(canvas, 'Cyton + Nucleus', Offset(66 * sx, 122 * sy), Colors.white, 8.5, bold: true);
    _bioTxt(canvas, 'Myelin Sheath', Offset(152 * sx, 54 * sy), const Color(0xFF60A5FA), 8.5, bold: true);
    _bioTxt(canvas, 'Node of Ranvier', Offset(164 * sx, 110 * sy), Colors.white70, 8.2);
    _bioTxt(canvas, 'Synaptic\nKnobs', Offset(268 * sx, 38 * sy), const Color(0xFF34D399), 8.4, bold: true);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ChloroplastBioCanvas extends StatelessWidget {
  const _ChloroplastBioCanvas();
  @override
  Widget build(BuildContext context) => const AspectRatio(aspectRatio: 300 / 168, child: CustomPaint(painter: _ChloroplastPainter()));
}

class _ChloroplastPainter extends CustomPainter {
  const _ChloroplastPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 300.0;
    final sy = size.height / 168.0;
    // Double membrane oval
    final outer = Rect.fromCenter(center: Offset(150 * sx, 84 * sy), width: 256 * sx, height: 112 * sy);
    final inner = Rect.fromCenter(center: Offset(150 * sx, 84 * sy), width: 242 * sx, height: 98 * sy);
    canvas.drawOval(outer, Paint()..color = const Color(0xFF10B981).withValues(alpha: 0.14));
    canvas.drawOval(outer, Paint()..color = const Color(0xFF34D399)..style = PaintingStyle.stroke..strokeWidth = 2.4);
    canvas.drawOval(inner, Paint()..color = const Color(0xFF34D399)..style = PaintingStyle.stroke..strokeWidth = 1.4);

    // Stroma lamellae
    canvas.drawLine(Offset(76 * sx, 84 * sy), Offset(224 * sx, 84 * sy), Paint()..color = const Color(0xFFA7F3D0)..strokeWidth = 2.0);
    // Stacked Thylakoid Grana coins
    for (final gx in [86.0, 150.0, 214.0]) {
      for (int j = -2; j <= 2; j++) {
        final r = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(gx * sx, (84 + j * 9) * sy), width: 32 * sx, height: 6 * sy), const Radius.circular(3));
        canvas.drawRRect(r, Paint()..color = const Color(0xFF10B981));
      }
    }
    _bioTxt(canvas, 'Outer & Inner Membrane', Offset(150 * sx, 16 * sy), const Color(0xFF6EE7B7), 8.6, bold: true);
    _bioTxt(canvas, 'Grana (Light Reaction)', Offset(86 * sx, 152 * sy), const Color(0xFF34D399), 8.5, bold: true);
    _bioTxt(canvas, 'Stroma (Calvin Cycle)', Offset(214 * sx, 152 * sy), const Color(0xFFA78BFA), 8.5, bold: true);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MitochondriaCanvas extends StatelessWidget {
  const _MitochondriaCanvas();
  @override
  Widget build(BuildContext context) => const AspectRatio(aspectRatio: 300 / 168, child: CustomPaint(painter: _MitochondriaPainter()));
}

class _MitochondriaPainter extends CustomPainter {
  const _MitochondriaPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 300.0;
    final sy = size.height / 168.0;
    final outer = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(150 * sx, 84 * sy), width: 252 * sx, height: 108 * sy), const Radius.circular(52));
    canvas.drawRRect(outer, Paint()..color = const Color(0xFFFF7A2F).withValues(alpha: 0.14));
    canvas.drawRRect(outer, Paint()..color = const Color(0xFFFF7A2F)..style = PaintingStyle.stroke..strokeWidth = 2.6);

    // Folded inner membrane Cristae
    final cristae = Path()
      ..moveTo(42 * sx, 84 * sy)
      ..lineTo(66 * sx, 54 * sy)
      ..lineTo(82 * sx, 114 * sy)
      ..lineTo(106 * sx, 46 * sy)
      ..lineTo(126 * sx, 120 * sy)
      ..lineTo(150 * sx, 46 * sy)
      ..lineTo(174 * sx, 120 * sy)
      ..lineTo(196 * sx, 46 * sy)
      ..lineTo(216 * sx, 114 * sy)
      ..lineTo(234 * sx, 56 * sy)
      ..lineTo(258 * sx, 84 * sy);
    canvas.drawPath(cristae, Paint()..color = const Color(0xFFFBBF24)..style = PaintingStyle.stroke..strokeWidth = 2.2..strokeJoin = StrokeJoin.round);

    _bioTxt(canvas, 'Outer Membrane', Offset(150 * sx, 18 * sy), const Color(0xFFFFA66B), 8.6, bold: true);
    _bioTxt(canvas, 'Cristae (F₀-F₁ ATP Synthase)', Offset(104 * sx, 152 * sy), const Color(0xFFFBBF24), 8.5, bold: true);
    _bioTxt(canvas, 'Matrix (Krebs Cycle)', Offset(228 * sx, 152 * sy), const Color(0xFF60A5FA), 8.5, bold: true);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _DnaReplicationCanvas extends StatelessWidget {
  const _DnaReplicationCanvas();
  @override
  Widget build(BuildContext context) => const AspectRatio(aspectRatio: 300 / 168, child: CustomPaint(painter: _DnaReplicationPainter()));
}

class _DnaReplicationPainter extends CustomPainter {
  const _DnaReplicationPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 300.0;
    final sy = size.height / 168.0;
    final parent = Paint()..color = const Color(0xFF60A5FA)..strokeWidth = 2.6..strokeCap = StrokeCap.round;
    final lead = Paint()..color = const Color(0xFF34D399)..strokeWidth = 2.6..strokeCap = StrokeCap.round;
    final lag = Paint()..color = const Color(0xFFFF7A2F)..strokeWidth = 2.6..strokeCap = StrokeCap.round;

    // Y-shaped replication fork
    canvas.drawLine(Offset(150 * sx, 22 * sy), Offset(150 * sx, 76 * sy), parent);
    canvas.drawLine(Offset(150 * sx, 76 * sy), Offset(54 * sx, 146 * sy), parent);
    canvas.drawLine(Offset(150 * sx, 76 * sy), Offset(246 * sx, 146 * sy), parent);
    // Helicase oval at fork
    canvas.drawOval(Rect.fromCenter(center: Offset(150 * sx, 76 * sy), width: 26 * sx, height: 16 * sy), Paint()..color = const Color(0xFFA78BFA));
    // Leading strand (continuous)
    canvas.drawLine(Offset(68 * sx, 146 * sy), Offset(144 * sx, 90 * sy), lead);
    // Lagging strand (Okazaki fragments)
    canvas.drawLine(Offset(162 * sx, 94 * sy), Offset(184 * sx, 110 * sy), lag);
    canvas.drawLine(Offset(194 * sx, 117 * sy), Offset(214 * sx, 132 * sy), lag);
    canvas.drawLine(Offset(224 * sx, 139 * sy), Offset(240 * sx, 150 * sy), lag);

    _bioTxt(canvas, 'Helicase', Offset(194 * sx, 72 * sy), const Color(0xFFA78BFA), 8.6, bold: true);
    _bioTxt(canvas, "Leading Strand (5'→3')\nContinuous", Offset(58 * sx, 98 * sy), const Color(0xFF34D399), 8.3, bold: true);
    _bioTxt(canvas, 'Okazaki Fragments\n(Lagging Strand)', Offset(240 * sx, 98 * sy), const Color(0xFFFF7A2F), 8.3, bold: true);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _AntibodyCanvas extends StatelessWidget {
  const _AntibodyCanvas();
  @override
  Widget build(BuildContext context) => const AspectRatio(aspectRatio: 300 / 168, child: CustomPaint(painter: _AntibodyPainter()));
}

class _AntibodyPainter extends CustomPainter {
  const _AntibodyPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 300.0;
    final sy = size.height / 168.0;
    final heavy = Paint()..color = const Color(0xFF60A5FA)..strokeWidth = 4.2..strokeCap = StrokeCap.round;
    final light = Paint()..color = const Color(0xFFFF7A2F)..strokeWidth = 3.4..strokeCap = StrokeCap.round;
    final bond = Paint()..color = const Color(0xFFFBBF24)..strokeWidth = 1.6;

    // 2 Heavy chains (Y arms)
    canvas.drawLine(Offset(142 * sx, 142 * sy), Offset(142 * sx, 84 * sy), heavy);
    canvas.drawLine(Offset(142 * sx, 84 * sy), Offset(98 * sx, 38 * sy), heavy);
    canvas.drawLine(Offset(158 * sx, 142 * sy), Offset(158 * sx, 84 * sy), heavy);
    canvas.drawLine(Offset(158 * sx, 84 * sy), Offset(202 * sx, 38 * sy), heavy);
    // 2 Light chains
    canvas.drawLine(Offset(124 * sx, 74 * sy), Offset(86 * sx, 36 * sy), light);
    canvas.drawLine(Offset(176 * sx, 74 * sy), Offset(214 * sx, 36 * sy), light);
    // Disulfide bridges
    canvas.drawLine(Offset(142 * sx, 92 * sy), Offset(158 * sx, 92 * sy), bond);
    canvas.drawLine(Offset(118 * sx, 68 * sy), Offset(128 * sx, 70 * sy), bond);
    canvas.drawLine(Offset(172 * sx, 70 * sy), Offset(182 * sx, 68 * sy), bond);

    _bioTxt(canvas, 'Antigen-Binding Site', Offset(84 * sx, 20 * sy), const Color(0xFF34D399), 8.6, bold: true);
    _bioTxt(canvas, 'Light Chain (L)', Offset(62 * sx, 66 * sy), const Color(0xFFFFA66B), 8.4, bold: true);
    _bioTxt(canvas, 'Heavy Chain (H)', Offset(234 * sx, 66 * sy), const Color(0xFF60A5FA), 8.4, bold: true);
    _bioTxt(canvas, '-S-S- Disulfide Bonds', Offset(150 * sx, 155 * sy), const Color(0xFFFBBF24), 8.4, bold: true);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
    final r = math.min(size.width * 0.25, size.height * 0.30);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = const Color(0xFF60A5FA)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5,
    );
    // ampR & tetR arcs
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -2.55,
      1.15,
      false,
      Paint()
        ..color = const Color(0xFFFF7A2F)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7,
    );
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -0.55,
      1.15,
      false,
      Paint()
        ..color = const Color(0xFF34D399)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7,
    );

    _lbl(canvas, 'pBR322', c, Colors.white, 11, bold: true);
    _lbl(canvas, 'ampᴿ\n(PstI, PvuI)', Offset(math.max(38, c.dx - r - 38), c.dy - 14), const Color(0xFFFFA66B), 9);
    _lbl(canvas, 'tetᴿ\n(BamHI, SalI)', Offset(math.min(size.width - 42, c.dx + r + 38), c.dy + 4), const Color(0xFF34D399), 9);
    _lbl(canvas, 'EcoRI / ClaI / HindIII', Offset(c.dx, math.max(10, c.dy - r - 14)), const Color(0xFF60A5FA), 9);
    _lbl(canvas, 'ori  &  rop', Offset(c.dx, math.min(size.height - 10, c.dy + r + 14)), Colors.white70, 9);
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

class _ConvexLensCanvas extends StatelessWidget {
  const _ConvexLensCanvas();
  @override
  Widget build(BuildContext context) => const AspectRatio(aspectRatio: 300 / 168, child: CustomPaint(painter: _ConvexLensPainter()));
}

class _ConvexLensPainter extends CustomPainter {
  const _ConvexLensPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 300.0;
    final sy = size.height / 168.0;
    final axisY = 86 * sy;
    final lensX = 150 * sx;

    // Principal axis
    canvas.drawLine(Offset(14 * sx, axisY), Offset(286 * sx, axisY), Paint()..color = Colors.white54..strokeWidth = 1.4);

    // Biconvex lens shape
    final lens = Path()
      ..moveTo(lensX, 24 * sy)
      ..quadraticBezierTo(lensX + 16 * sx, axisY, lensX, 148 * sy)
      ..quadraticBezierTo(lensX - 16 * sx, axisY, lensX, 24 * sy)
      ..close();
    canvas.drawPath(lens, Paint()..color = const Color(0xFF60A5FA).withValues(alpha: 0.22));
    canvas.drawPath(lens, Paint()..color = const Color(0xFF60A5FA)..style = PaintingStyle.stroke..strokeWidth = 2.0);
    canvas.drawLine(Offset(lensX, 24 * sy), Offset(lensX, 148 * sy), Paint()..color = Colors.white24..strokeWidth = 1.0);

    // Focal markers F1, 2F1, F2, 2F2
    for (final pt in [
      (58.0, '2F₁'),
      (104.0, 'F₁'),
      (196.0, 'F₂'),
      (242.0, '2F₂'),
    ]) {
      canvas.drawCircle(Offset(pt.$1 * sx, axisY), 2.5, Paint()..color = const Color(0xFFFBBF24));
      _bioTxt(canvas, pt.$2, Offset(pt.$1 * sx, axisY + 12 * sy), const Color(0xFFFBBF24), 8.2, bold: true);
    }
    _bioTxt(canvas, 'O', Offset(lensX - 8 * sx, axisY + 10 * sy), Colors.white70, 8.2);

    // Upright object AB beyond 2F1 (x=52) & Inverted real image A'B' between F2 and 2F2 (x=236)
    final objTop = Offset(52 * sx, 44 * sy);
    final imgTip = Offset(236 * sx, 126 * sy);
    canvas.drawLine(Offset(52 * sx, axisY), objTop, Paint()..color = const Color(0xFFFF7A2F)..strokeWidth = 2.8);
    canvas.drawLine(Offset(236 * sx, axisY), imgTip, Paint()..color = const Color(0xFF34D399)..strokeWidth = 2.8);

    // Ray 1: parallel -> lens -> F2 -> image tip; Ray 2: straight through O
    final ray1 = Paint()..color = const Color(0xFFFBBF24)..strokeWidth = 1.6;
    canvas.drawLine(objTop, Offset(lensX, objTop.dy), ray1);
    canvas.drawLine(Offset(lensX, objTop.dy), imgTip, ray1);
    canvas.drawLine(objTop, imgTip, Paint()..color = const Color(0xFFA78BFA)..strokeWidth = 1.6);

    _bioTxt(canvas, 'Object (u)', Offset(52 * sx, 30 * sy), const Color(0xFFFF7A2F), 8.5, bold: true);
    _bioTxt(canvas, 'Real Image (v)', Offset(238 * sx, 144 * sy), const Color(0xFF34D399), 8.5, bold: true);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ConcaveLensCanvas extends StatelessWidget {
  const _ConcaveLensCanvas();
  @override
  Widget build(BuildContext context) => const AspectRatio(aspectRatio: 300 / 168, child: CustomPaint(painter: _ConcaveLensPainter()));
}

class _ConcaveLensPainter extends CustomPainter {
  const _ConcaveLensPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 300.0;
    final sy = size.height / 168.0;
    final axisY = 88 * sy;
    final lensX = 160 * sx;

    canvas.drawLine(Offset(14 * sx, axisY), Offset(286 * sx, axisY), Paint()..color = Colors.white54..strokeWidth = 1.4);
    final lens = Path()
      ..moveTo(lensX - 11 * sx, 26 * sy)
      ..lineTo(lensX + 11 * sx, 26 * sy)
      ..quadraticBezierTo(lensX + 3 * sx, axisY, lensX + 11 * sx, 150 * sy)
      ..lineTo(lensX - 11 * sx, 150 * sy)
      ..quadraticBezierTo(lensX - 3 * sx, axisY, lensX - 11 * sx, 26 * sy)
      ..close();
    canvas.drawPath(lens, Paint()..color = const Color(0xFF60A5FA).withValues(alpha: 0.22));
    canvas.drawPath(lens, Paint()..color = const Color(0xFF60A5FA)..style = PaintingStyle.stroke..strokeWidth = 2.0);

    final f1X = 104 * sx;
    canvas.drawCircle(Offset(f1X, axisY), 2.5, Paint()..color = const Color(0xFFFBBF24));
    _bioTxt(canvas, 'F₁', Offset(f1X, axisY + 12 * sy), const Color(0xFFFBBF24), 8.5, bold: true);

    final objTop = Offset(58 * sx, 42 * sy);
    canvas.drawLine(Offset(58 * sx, axisY), objTop, Paint()..color = const Color(0xFFFF7A2F)..strokeWidth = 2.8);
    // Diverging rays
    canvas.drawLine(objTop, Offset(lensX, objTop.dy), Paint()..color = const Color(0xFFFBBF24)..strokeWidth = 1.6);
    canvas.drawLine(Offset(lensX, objTop.dy), Offset(260 * sx, 22 * sy), Paint()..color = const Color(0xFFFBBF24)..strokeWidth = 1.6);
    canvas.drawLine(Offset(f1X, axisY), Offset(lensX, objTop.dy), Paint()..color = const Color(0xFFFBBF24).withValues(alpha: 0.45)..strokeWidth = 1.2);
    canvas.drawLine(objTop, Offset(250 * sx, 124 * sy), Paint()..color = const Color(0xFFA78BFA)..strokeWidth = 1.6);

    // Virtual erect diminished image
    canvas.drawLine(Offset(124 * sx, axisY), Offset(124 * sx, 68 * sy), Paint()..color = const Color(0xFF34D399)..strokeWidth = 2.6);
    _bioTxt(canvas, 'Object', Offset(58 * sx, 28 * sy), const Color(0xFFFF7A2F), 8.5, bold: true);
    _bioTxt(canvas, 'Virtual Image', Offset(120 * sx, 56 * sy), const Color(0xFF34D399), 8.2, bold: true);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ConcaveMirrorCanvas extends StatelessWidget {
  const _ConcaveMirrorCanvas();
  @override
  Widget build(BuildContext context) => const AspectRatio(aspectRatio: 300 / 168, child: CustomPaint(painter: _ConcaveMirrorPainter()));
}

class _ConcaveMirrorPainter extends CustomPainter {
  const _ConcaveMirrorPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 300.0;
    final sy = size.height / 168.0;
    final axisY = 86 * sy;

    canvas.drawLine(Offset(16 * sx, axisY), Offset(268 * sx, axisY), Paint()..color = Colors.white54..strokeWidth = 1.4);
    canvas.drawArc(Rect.fromCircle(center: Offset(172 * sx, axisY), radius: 74 * math.min(sx, sy)), -0.95, 1.9, false, Paint()..color = const Color(0xFF60A5FA)..style = PaintingStyle.stroke..strokeWidth = 3.2);

    for (final pt in [(98.0, 'C'), (172.0, 'F'), (246.0, 'P')]) {
      canvas.drawCircle(Offset(pt.$1 * sx, axisY), 2.5, Paint()..color = const Color(0xFFFBBF24));
      _bioTxt(canvas, pt.$2, Offset(pt.$1 * sx, axisY + 12 * sy), const Color(0xFFFBBF24), 8.5, bold: true);
    }

    final objTop = Offset(66 * sx, 44 * sy);
    final imgTip = Offset(136 * sx, 114 * sy);
    canvas.drawLine(Offset(66 * sx, axisY), objTop, Paint()..color = const Color(0xFFFF7A2F)..strokeWidth = 2.8);
    canvas.drawLine(Offset(136 * sx, axisY), imgTip, Paint()..color = const Color(0xFF34D399)..strokeWidth = 2.6);
    canvas.drawLine(objTop, Offset(240 * sx, 44 * sy), Paint()..color = const Color(0xFFFBBF24)..strokeWidth = 1.6);
    canvas.drawLine(Offset(240 * sx, 44 * sy), imgTip, Paint()..color = const Color(0xFFFBBF24)..strokeWidth = 1.6);
    _bioTxt(canvas, 'Object', Offset(66 * sx, 30 * sy), const Color(0xFFFF7A2F), 8.5, bold: true);
    _bioTxt(canvas, 'Image', Offset(136 * sx, 128 * sy), const Color(0xFF34D399), 8.5, bold: true);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GalvanicCellCanvas extends StatelessWidget {
  const _GalvanicCellCanvas();
  @override
  Widget build(BuildContext context) => const AspectRatio(aspectRatio: 300 / 168, child: CustomPaint(painter: _GalvanicCellPainter()));
}

class _GalvanicCellPainter extends CustomPainter {
  const _GalvanicCellPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 300.0;
    final sy = size.height / 168.0;

    // Two beakers (left ZnSO4, right CuSO4)
    for (final bx in [30.0, 174.0]) {
      final beaker = RRect.fromRectAndRadius(Rect.fromLTWH(bx * sx, 68 * sy, 96 * sx, 76 * sy), const Radius.circular(6));
      canvas.drawRRect(beaker, Paint()..color = const Color(0xFF60A5FA).withValues(alpha: 0.16));
      canvas.drawRRect(beaker, Paint()..color = const Color(0xFF60A5FA)..style = PaintingStyle.stroke..strokeWidth = 1.8);
    }

    // Zinc anode (-) & Copper cathode (+) rods
    canvas.drawRect(Rect.fromLTWH(52 * sx, 46 * sy, 14 * sx, 80 * sy), Paint()..color = const Color(0xFF94A3B8));
    canvas.drawRect(Rect.fromLTWH(234 * sx, 46 * sy, 14 * sx, 80 * sy), Paint()..color = const Color(0xFFFF7A2F));

    // Inverted U-tube Salt Bridge
    final bridge = Path()
      ..moveTo(106 * sx, 108 * sy)
      ..lineTo(106 * sx, 54 * sy)
      ..lineTo(194 * sx, 54 * sy)
      ..lineTo(194 * sx, 108 * sy);
    canvas.drawPath(bridge, Paint()..color = const Color(0xFF34D399)..style = PaintingStyle.stroke..strokeWidth = 8..strokeJoin = StrokeJoin.round);

    // External circuit wire + Voltmeter V
    canvas.drawLine(Offset(59 * sx, 46 * sy), Offset(59 * sx, 22 * sy), Paint()..color = const Color(0xFFFBBF24)..strokeWidth = 2.0);
    canvas.drawLine(Offset(59 * sx, 22 * sy), Offset(241 * sx, 22 * sy), Paint()..color = const Color(0xFFFBBF24)..strokeWidth = 2.0);
    canvas.drawLine(Offset(241 * sx, 22 * sy), Offset(241 * sx, 46 * sy), Paint()..color = const Color(0xFFFBBF24)..strokeWidth = 2.0);
    canvas.drawCircle(Offset(150 * sx, 22 * sy), 12 * math.min(sx, sy), Paint()..color = const Color(0xFF0F131A));
    canvas.drawCircle(Offset(150 * sx, 22 * sy), 12 * math.min(sx, sy), Paint()..color = const Color(0xFFFBBF24)..style = PaintingStyle.stroke..strokeWidth = 1.8);

    _bioTxt(canvas, 'V', Offset(150 * sx, 22 * sy), const Color(0xFFFBBF24), 9.5, bold: true);
    _bioTxt(canvas, 'e⁻ flow →', Offset(104 * sx, 12 * sy), const Color(0xFFFBBF24), 8.2, bold: true);
    _bioTxt(canvas, 'Salt Bridge (KCl)', Offset(150 * sx, 43 * sy), const Color(0xFF34D399), 8.2, bold: true);
    _bioTxt(canvas, 'Zn (-)\nAnode', Offset(59 * sx, 155 * sy), Colors.white, 8.2, bold: true);
    _bioTxt(canvas, 'ZnSO₄', Offset(84 * sx, 130 * sy), const Color(0xFF93C5FD), 8.2);
    _bioTxt(canvas, 'Cu (+)\nCathode', Offset(241 * sx, 155 * sy), const Color(0xFFFFA66B), 8.2, bold: true);
    _bioTxt(canvas, 'CuSO₄', Offset(214 * sx, 130 * sy), const Color(0xFF93C5FD), 8.2);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ProjectileCanvas extends StatelessWidget {
  const _ProjectileCanvas();
  @override
  Widget build(BuildContext context) => const AspectRatio(aspectRatio: 300 / 168, child: CustomPaint(painter: _ProjectilePainter()));
}

class _ProjectilePainter extends CustomPainter {
  const _ProjectilePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 300.0;
    final sy = size.height / 168.0;
    final ox = 34 * sx;
    final oy = 142 * sy;

    canvas.drawLine(Offset(ox, 20 * sy), Offset(ox, oy), Paint()..color = Colors.white54..strokeWidth = 1.6);
    canvas.drawLine(Offset(ox, oy), Offset(280 * sx, oy), Paint()..color = Colors.white54..strokeWidth = 1.6);

    // Parabolic path
    final traj = Path()
      ..moveTo(ox, oy)
      ..quadraticBezierTo(150 * sx, 4 * sy, 266 * sx, oy);
    canvas.drawPath(traj, Paint()..color = const Color(0xFFFF7A2F)..style = PaintingStyle.stroke..strokeWidth = 2.6);

    // Initial velocity vector u & Hmax line
    canvas.drawLine(Offset(ox, oy), Offset(86 * sx, 76 * sy), Paint()..color = const Color(0xFF34D399)..strokeWidth = 2.4);
    canvas.drawLine(Offset(150 * sx, 73 * sy), Offset(150 * sx, oy), Paint()..color = const Color(0xFF60A5FA)..strokeWidth = 1.4);

    _bioTxt(canvas, 'u', Offset(64 * sx, 94 * sy), const Color(0xFF34D399), 9.5, bold: true);
    _bioTxt(canvas, 'θ', Offset(54 * sx, 132 * sy), Colors.white, 8.8, bold: true);
    _bioTxt(canvas, 'Hₘₐₓ = u²sin²θ / 2g', Offset(150 * sx, 56 * sy), const Color(0xFF60A5FA), 8.2, bold: true);
    _bioTxt(canvas, 'Range R = u²sin2θ / g', Offset(152 * sx, 156 * sy), const Color(0xFFFFA66B), 8.6, bold: true);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _WheatstoneCanvas extends StatelessWidget {
  const _WheatstoneCanvas();
  @override
  Widget build(BuildContext context) => const AspectRatio(aspectRatio: 300 / 168, child: CustomPaint(painter: _WheatstonePainter()));
}

class _WheatstonePainter extends CustomPainter {
  const _WheatstonePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 300.0;
    final sy = size.height / 168.0;
    final left = Offset(62 * sx, 78 * sy);
    final top = Offset(150 * sx, 22 * sy);
    final right = Offset(238 * sx, 78 * sy);
    final bot = Offset(150 * sx, 134 * sy);

    final wire = Paint()..color = const Color(0xFF60A5FA)..strokeWidth = 2.2;
    canvas.drawLine(left, top, wire);
    canvas.drawLine(top, right, wire);
    canvas.drawLine(left, bot, wire);
    canvas.drawLine(bot, right, wire);
    canvas.drawLine(top, bot, Paint()..color = const Color(0xFFFF7A2F)..strokeWidth = 2.0);
    canvas.drawCircle(Offset(150 * sx, 78 * sy), 12 * math.min(sx, sy), Paint()..color = const Color(0xFF0F131A));
    canvas.drawCircle(Offset(150 * sx, 78 * sy), 12 * math.min(sx, sy), Paint()..color = const Color(0xFFFF7A2F)..style = PaintingStyle.stroke..strokeWidth = 1.8);

    _bioTxt(canvas, 'G', Offset(150 * sx, 78 * sy), const Color(0xFFFFA66B), 9.5, bold: true);
    _bioTxt(canvas, 'P', Offset(96 * sx, 42 * sy), Colors.white, 9.5, bold: true);
    _bioTxt(canvas, 'Q', Offset(204 * sx, 42 * sy), Colors.white, 9.5, bold: true);
    _bioTxt(canvas, 'R', Offset(96 * sx, 114 * sy), Colors.white, 9.5, bold: true);
    _bioTxt(canvas, 'S', Offset(204 * sx, 114 * sy), Colors.white, 9.5, bold: true);
    _bioTxt(canvas, 'Balanced: P / Q = R / S', Offset(150 * sx, 155 * sy), const Color(0xFF34D399), 8.8, bold: true);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _EnergyProfileCanvas extends StatelessWidget {
  const _EnergyProfileCanvas();
  @override
  Widget build(BuildContext context) => const AspectRatio(aspectRatio: 300 / 168, child: CustomPaint(painter: _EnergyProfilePainter()));
}

class _EnergyProfilePainter extends CustomPainter {
  const _EnergyProfilePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 300.0;
    final sy = size.height / 168.0;
    canvas.drawLine(Offset(38 * sx, 18 * sy), Offset(38 * sx, 144 * sy), Paint()..color = Colors.white54..strokeWidth = 1.6);
    canvas.drawLine(Offset(38 * sx, 144 * sy), Offset(282 * sx, 144 * sy), Paint()..color = Colors.white54..strokeWidth = 1.6);

    final curve = Path()
      ..moveTo(46 * sx, 92 * sy)
      ..lineTo(86 * sx, 92 * sy)
      ..cubicTo(118 * sx, 92 * sy, 126 * sx, 28 * sy, 152 * sx, 28 * sy)
      ..cubicTo(178 * sx, 28 * sy, 190 * sx, 124 * sy, 224 * sx, 124 * sy)
      ..lineTo(270 * sx, 124 * sy);
    canvas.drawPath(curve, Paint()..color = const Color(0xFFFF7A2F)..style = PaintingStyle.stroke..strokeWidth = 2.6);

    canvas.drawLine(Offset(152 * sx, 28 * sy), Offset(152 * sx, 92 * sy), Paint()..color = const Color(0xFFFBBF24)..strokeWidth = 1.6);
    canvas.drawLine(Offset(214 * sx, 92 * sy), Offset(214 * sx, 124 * sy), Paint()..color = const Color(0xFF34D399)..strokeWidth = 1.8);

    _bioTxt(canvas, 'Reactants', Offset(66 * sx, 80 * sy), Colors.white, 8.4, bold: true);
    _bioTxt(canvas, 'Transition State ‡', Offset(152 * sx, 16 * sy), const Color(0xFFFBBF24), 8.2, bold: true);
    _bioTxt(canvas, 'Eₐ', Offset(164 * sx, 60 * sy), const Color(0xFFFBBF24), 9.2, bold: true);
    _bioTxt(canvas, 'ΔH', Offset(228 * sx, 108 * sy), const Color(0xFF34D399), 8.8, bold: true);
    _bioTxt(canvas, 'Products', Offset(248 * sx, 112 * sy), const Color(0xFF34D399), 8.4, bold: true);
    _bioTxt(canvas, 'Reaction Coordinate →', Offset(160 * sx, 157 * sy), Colors.white70, 8.2);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _BenzeneCanvas extends StatelessWidget {
  const _BenzeneCanvas();
  @override
  Widget build(BuildContext context) => const AspectRatio(aspectRatio: 300 / 168, child: CustomPaint(painter: _BenzenePainter()));
}

class _BenzenePainter extends CustomPainter {
  const _BenzenePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = math.min(size.width, size.height) * 0.34;
    final path = Path();
    for (int i = 0; i < 6; i++) {
      final a = (i * 60 - 90) * math.pi / 180;
      final pt = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = const Color(0xFF60A5FA)..style = PaintingStyle.stroke..strokeWidth = 2.6);
    canvas.drawCircle(c, r * 0.58, Paint()..color = const Color(0xFFFF7A2F)..style = PaintingStyle.stroke..strokeWidth = 2.0);
    _bioTxt(canvas, 'C₆H₆', c, Colors.white, 11, bold: true);
    _bioTxt(canvas, 'sp² Hybridised • Planar • 6 π e⁻', Offset(c.dx, size.height - 12), const Color(0xFF34D399), 8.8, bold: true);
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
