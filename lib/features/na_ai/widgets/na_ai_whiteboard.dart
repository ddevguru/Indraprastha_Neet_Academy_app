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
    this.activeWordIndex = -1,
    this.showCitations = true,
  });

  final NaAiStructuredLesson lesson;
  final int visibleCount;
  final int activeBlockIndex;
  final int activeWordIndex;
  final ValueChanged<int> onSelectBlock;
  final bool showCitations;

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
    if (!isActive || activeWordIndex < 0) {
      return Text(
        text,
        style: TextStyle(
          color: baseColor,
          fontSize: fontSize,
          fontWeight: fontWeight,
          height: 1.6,
        ),
      );
    }

    final narWords = narrationText.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final textWords = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (textWords.isEmpty) {
      return const SizedBox.shrink();
    }

    final prefixOffset = (narWords.length - textWords.length).clamp(0, narWords.length);
    final adjustedIdx = activeWordIndex - prefixOffset;
    if (adjustedIdx < 0) {
      return Text(
        text,
        style: TextStyle(
          color: baseColor,
          fontSize: fontSize,
          fontWeight: fontWeight,
          height: 1.6,
        ),
      );
    }

    final denom = (narWords.length - prefixOffset).clamp(1, 100000);
    final ratio = adjustedIdx / denom;
    final mappedIdx = (ratio * textWords.length).floor().clamp(0, textWords.length - 1);

    return Text.rich(
      TextSpan(
        children: [
          for (int i = 0; i < textWords.length; i++) ...[
            TextSpan(
              text: textWords[i],
              style: TextStyle(
                color: i == mappedIdx
                    ? Colors.white
                    : i < mappedIdx
                        ? const Color(0xFFFFD2B8)
                        : baseColor,
                backgroundColor: i == mappedIdx
                    ? const Color(0xFFFF5A00)
                    : i < mappedIdx
                        ? const Color(0x40FF5A00)
                        : Colors.transparent,
                fontWeight: i == mappedIdx ? FontWeight.w700 : fontWeight,
                fontSize: fontSize,
                height: 1.6,
              ),
            ),
            if (i < textWords.length - 1) const TextSpan(text: ' '),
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
      padding: const EdgeInsets.only(top: 10),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 14),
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
            left: 16,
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
                  Text(
                    title.toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                    ),
                  ),
                ],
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
            _buildSyncedText(
              (blk.title != null && blk.title!.isNotEmpty) ? blk.title! : (blk.content ?? ''),
              isActive: isActive,
              narrationText: blk.narration,
              fontSize: 18,
              fontWeight: FontWeight.w800,
              baseColor: const Color(0xFFFF7A2F),
            ),
            const SizedBox(height: 6),
            Container(height: 2, width: double.infinity, color: const Color(0xFFFF5A00)),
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
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                lesson.missingInfo ? Icons.error_outline_rounded : Icons.auto_awesome,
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
      padding: const EdgeInsets.all(9),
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
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 18),
        decoration: BoxDecoration(
          color: const Color(0xFF16191E),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Stack(
          children: [
            // Subtle centered NA watermark
            Positioned.fill(
              child: IgnorePointer(
                child: Center(
                  child: Text(
                    'NA',
                    style: TextStyle(
                      fontSize: 120,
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
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF5A00),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          'NA',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFF5A00),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${lesson.subject} • ${lesson.mode.toUpperCase()}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(
                              lesson.chapter,
                              style: const TextStyle(color: Color(0xFFD1D5DB), fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        'Note ${blocks.length} / ${lesson.blocks.length}',
                        style: const TextStyle(
                          color: Color(0xFFFFA66B),
                          fontSize: 11.5,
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
                                      Text(
                                        ref.citationLabel,
                                        style: const TextStyle(color: Color(0xFFFFA66B), fontSize: 10.5),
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
    );
  }
}
