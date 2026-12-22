import 'package:flutter/material.dart';
import '../models/na_ai_models.dart';
import 'na_ai_diagrams.dart';

class NaAiWhiteboard extends StatelessWidget {
  const NaAiWhiteboard({
    super.key,
    required this.lesson,
    required this.visibleCount,
    required this.activeBlockIndex,
    required this.onSelectBlock,
    this.speechProgress = -1.0,
    this.showCitations = true,
    this.onOpenCommunity,
  });

  final NaAiStructuredLesson lesson;
  final int visibleCount;
  final int activeBlockIndex;
  final double speechProgress; // -1.0 when idle, 0.0..1.0 exact char progress
  final ValueChanged<int> onSelectBlock;
  final bool showCitations;
  final VoidCallback? onOpenCommunity;

  static const _boardThemes = [
    (
      bg: Color(0x1FFF5A00),
      border: Color(0xFFFF5A00),
      badgeBg: Color(0xFFFF5A00),
      label: 'CONCEPT',
    ),
    (
      bg: Color(0x0FFFFFFF),
      border: Color(0xFFFF7A2F),
      badgeBg: Color(0xFFEA580C),
      label: 'KEY EXPLANATION',
    ),
    (
      bg: Color(0x1AFF7A2F),
      border: Color(0xFFFFA66B),
      badgeBg: Color(0xFFFF5A00),
      label: 'NEET PRACTICE',
    ),
    (
      bg: Color(0x14FFFFFF),
      border: Color(0xFFFFFFFF),
      badgeBg: Color(0xFFFF5A00),
      label: 'QUICK SUMMARY',
    ),
  ];

  Widget _buildSyncedText(
    String text, {
    required bool isActive,
    required String narrationText,
    double fontSize = 14.5,
    FontWeight fontWeight = FontWeight.normal,
    Color baseColor = Colors.white,
  }) {
    if (!isActive || speechProgress < 0 || text.isEmpty) {
      return Text(
        text,
        softWrap: true,
        style: TextStyle(
          color: baseColor,
          fontSize: fontSize,
          fontWeight: fontWeight,
          height: 1.6,
        ),
      );
    }

    // Map global narration character progress [0..1] onto the exact substring of `text` inside `narrationText`
    double startFrac = 0.0;
    double endFrac = 1.0;
    if (narrationText.isNotEmpty && narrationText != text) {
      final idx = narrationText.indexOf(text);
      if (idx >= 0) {
        startFrac = idx / narrationText.length;
        endFrac = (idx + text.length) / narrationText.length;
      } else {
        final narLen = narrationText.length;
        final textLen = text.length;
        if (narLen > textLen) {
          startFrac = ((narLen - textLen) / narLen).clamp(0.0, 0.85);
        }
      }
    }

    if (speechProgress < startFrac) {
      return Text(
        text,
        softWrap: true,
        style: TextStyle(
          color: baseColor,
          fontSize: fontSize,
          fontWeight: fontWeight,
          height: 1.6,
        ),
      );
    }

    final spanLen = (endFrac - startFrac).clamp(0.05, 1.0);
    final localProgress = ((speechProgress - startFrac) / spanLen).clamp(0.0, 1.0);
    final targetChar = localProgress * text.length;

    final matches = RegExp(r'\S+').allMatches(text).toList();
    if (matches.isEmpty) {
      return Text(
        text,
        softWrap: true,
        style: TextStyle(color: baseColor, fontSize: fontSize, fontWeight: fontWeight, height: 1.6),
      );
    }

    int activeWordIdx = matches.length - 1;
    for (int i = 0; i < matches.length; i++) {
      if (targetChar <= matches[i].end) {
        activeWordIdx = i;
        break;
      }
    }

    return Text.rich(
      softWrap: true,
      TextSpan(
        children: [
          for (int i = 0; i < matches.length; i++) ...[
            TextSpan(
              text: matches[i].group(0)!,
              style: TextStyle(
                color: i == activeWordIdx
                    ? Colors.white
                    : i < activeWordIdx
                        ? const Color(0xFFFFD2B8)
                        : baseColor,
                backgroundColor: i == activeWordIdx
                    ? const Color(0xFFFF5A00)
                    : i < activeWordIdx
                        ? const Color(0x40FF5A00)
                        : Colors.transparent,
                fontWeight: i == activeWordIdx ? FontWeight.w700 : fontWeight,
                fontSize: fontSize,
                height: 1.6,
              ),
            ),
            if (i < matches.length - 1) const TextSpan(text: ' '),
          ],
        ],
      ),
    );
  }

  Widget _buildStickyNote({
    required int themeIdx,
    required String title,
    required Widget child,
  }) {
    final theme = _boardThemes[themeIdx % _boardThemes.length];
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 20, 14, 14),
            decoration: BoxDecoration(
              color: theme.bg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: theme.border, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: child,
          ),
          Positioned(
            top: -11,
            left: 12,
            right: 12,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: theme.badgeBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.push_pin_rounded, color: Colors.white, size: 11),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        title.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBlockBody(NaAiWhiteboardBlock blk, int idx, bool isActive) {
    switch (blk.type) {
      case 'heading':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: const Color(0x33FF5A00),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFFF5A00), width: 1),
              ),
              child: const Text(
                'QUESTION',
                style: TextStyle(
                  color: Color(0xFFFFA66B),
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ),
            Text(
              (blk.title != null && blk.title!.isNotEmpty) ? blk.title! : (blk.content ?? ''),
              softWrap: true,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 10),
            Container(height: 1.8, width: double.infinity, color: const Color(0xFFFF5A00)),
          ],
        );

      case 'definition':
      case 'paragraph':
        return _buildStickyNote(
          themeIdx: 0,
          title: blk.title ?? 'CORE CONCEPT',
          child: _buildSyncedText(
            blk.content ?? '',
            isActive: isActive,
            narrationText: blk.narration,
            fontSize: 14.5,
          ),
        );

      case 'important_point':
        return _buildStickyNote(
          themeIdx: 2,
          title: blk.title ?? 'IMPORTANT POINT',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    lesson.missingInfo ? Icons.forum_rounded : Icons.auto_awesome,
                    color: const Color(0xFFFF7A2F),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildSyncedText(
                      blk.content ?? '',
                      isActive: isActive,
                      narrationText: blk.narration,
                      fontSize: 14.2,
                    ),
                  ),
                ],
              ),
              if (lesson.missingInfo && onOpenCommunity != null) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: onOpenCommunity,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFFF5A00),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.forum_outlined, size: 17),
                  label: const Text('Ask in Community', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ],
          ),
        );

      case 'bullet_list':
      case 'numbered_steps':
      case 'source_reference':
        final isOrdered = blk.type == 'numbered_steps';
        final themeIdx = blk.type == 'numbered_steps' ? 2 : 1;
        return _buildStickyNote(
          themeIdx: themeIdx,
          title: blk.title ?? (blk.type == 'source_reference' ? 'GROUNDED SOURCES' : 'KEY EXPLANATION'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: blk.items.asMap().entries.map((it) {
              final prefix = isOrdered ? '${it.key + 1}. ' : '• ';
              return Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      prefix,
                      style: const TextStyle(
                        color: Color(0xFFFFA66B),
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        it.value,
                        softWrap: true,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          height: 1.55,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        );

      case 'diagram':
      case 'diagram_label':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (blk.title != null && blk.title!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  blk.title!,
                  softWrap: true,
                  style: const TextStyle(
                    color: Color(0xFFFF7A2F),
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                  ),
                ),
              ),
            if (blk.diagramId != null && blk.diagramId!.isNotEmpty)
              NaAiBiologyDiagram(
                diagramId: blk.diagramId!,
                caption: blk.diagramCaption ?? blk.content,
              ),
          ],
        );

      case 'equation':
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0x29FF5A00),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFFF5A00), width: 1.4),
          ),
          child: Center(
            child: _buildSyncedText(
              blk.content ?? '',
              isActive: isActive,
              narrationText: blk.narration,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              baseColor: Colors.white,
            ),
          ),
        );

      case 'summary':
        return _buildStickyNote(
          themeIdx: 3,
          title: blk.title ?? 'QUICK SUMMARY',
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.check_circle_outline_rounded, color: Color(0xFFFF7A2F), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: _buildSyncedText(
                  blk.content ?? '',
                  isActive: isActive,
                  narrationText: blk.narration,
                  fontSize: 14.2,
                ),
              ),
            ],
          ),
        );

      default:
        return _buildStickyNote(
          themeIdx: idx,
          title: blk.title ?? blk.type.toUpperCase(),
          child: _buildSyncedText(
            blk.content ?? '',
            isActive: isActive,
            narrationText: blk.narration,
            fontSize: 14.2,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final blocks = lesson.blocks.take(visibleCount).toList();

    // Wood-framed dark blackboard matching NA AI website DigitalWhiteboard.tsx
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFD99B52),
            Color(0xFFB87333),
            Color(0xFFE6B373),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 16),
          color: const Color(0xFF16191E),
          child: Stack(
            children: [
              // Subtle centered NA watermark
              Positioned.fill(
                child: IgnorePointer(
                  child: Center(
                    child: Text(
                      'NA',
                      style: TextStyle(
                        fontSize: 110,
                        fontWeight: FontWeight.w900,
                        color: Colors.white.withValues(alpha: 0.03),
                        letterSpacing: 6,
                      ),
                    ),
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top bar inside board: NA Orange Logo + Subject/Mode + Note count
                  Container(
                    padding: const EdgeInsets.only(bottom: 12),
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF5A00),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          alignment: Alignment.center,
                          child: const Text(
                            'NA',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFF5A00),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${lesson.subject} • ${lesson.mode.toUpperCase()}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Note ${blocks.length}/${lesson.blocks.length}',
                          style: const TextStyle(
                            color: Color(0xFFFFA66B),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Board Content
                  ...blocks.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final blk = entry.value;
                    final isActive = idx == activeBlockIndex;
                    return GestureDetector(
                      onTap: () => onSelectBlock(idx),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: isActive
                              ? Border.all(color: const Color(0xFFFF5A00), width: 1.8)
                              : Border.all(color: Colors.transparent, width: 1.8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildBlockBody(blk, idx, isActive),
                            if (showCitations &&
                                blk.sourceRefs.isNotEmpty &&
                                blk.type != 'source_reference') ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: blk.sourceRefs.map((ref) {
                                  return Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0x24FF5A00),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(color: const Color(0x59FF5A00)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.menu_book_rounded, size: 11, color: Color(0xFFFFA66B)),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            ref.citationLabel,
                                            softWrap: true,
                                            style: const TextStyle(color: Color(0xFFFFA66B), fontSize: 10.5),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
