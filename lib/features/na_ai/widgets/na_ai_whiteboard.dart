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
    this.showCitations = true,
  });

  final NaAiStructuredLesson lesson;
  final int visibleCount;
  final int activeBlockIndex;
  final ValueChanged<int> onSelectBlock;
  final bool showCitations;

  static const _badgeColors = <String, (Color bg, Color border, String label)>{
    'heading': (Color(0x1FFF5A00), Color(0xFFFF5A00), 'TOPIC'),
    'definition': (Color(0x1F0EA5E9), Color(0xFF0EA5E9), 'CONCEPT'),
    'bullet_list': (Color(0x14FFFFFF), Color(0xFFFF7A2F), 'KEY FACTS'),
    'numbered_steps': (Color(0x14FFFFFF), Color(0xFFFF7A2F), 'STEPS'),
    'important_point': (Color(0x1FFF5A00), Color(0xFFFF5A00), 'NEET PRACTICE'),
    'diagram': (Color(0x1A10B981), Color(0xFF10B981), 'DIAGRAM'),
    'summary': (Color(0x14FFFFFF), Color(0xFFFFFFFF), 'SUMMARY'),
    'source_reference': (Color(0x1A6366F1), Color(0xFF818CF8), 'SOURCES'),
  };

  @override
  Widget build(BuildContext context) {
    final blocks = lesson.blocks.take(visibleCount).toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFFFF5A00).withValues(alpha: 0.4),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Whiteboard Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF5A00),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.auto_awesome, color: Colors.white, size: 14),
                    SizedBox(width: 5),
                    Text(
                      'NA AI WHITEBOARD',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${lesson.subject} • ${lesson.chapter}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: lesson.isGrounded
                      ? const Color(0xFF10B981).withValues(alpha: 0.2)
                      : Colors.amber.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: lesson.isGrounded ? const Color(0xFF10B981) : Colors.amber,
                  ),
                ),
                child: Text(
                  lesson.isGrounded ? 'NCERT Grounded ✓' : 'Notice',
                  style: TextStyle(
                    color: lesson.isGrounded ? const Color(0xFF6EE7B7) : Colors.amberAccent,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Render visible blocks
          ...blocks.asMap().entries.map((entry) {
            final idx = entry.key;
            final blk = entry.value;
            final isActive = idx == activeBlockIndex;
            final style = _badgeColors[blk.type] ??
                (const Color(0x14FFFFFF), const Color(0xFFFF7A2F), blk.type.toUpperCase());

            return GestureDetector(
              onTap: () => onSelectBlock(idx),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isActive
                      ? style.$2.withValues(alpha: 0.14)
                      : style.$1,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isActive ? const Color(0xFFFF5A00) : style.$2.withValues(alpha: 0.45),
                    width: isActive ? 1.8 : 1.0,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: style.$2,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            style.$3,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (blk.title != null && blk.title!.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              blk.title!,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (blk.content != null && blk.content!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        blk.content!,
                        style: const TextStyle(
                          color: Color(0xFFF1F5F9),
                          fontSize: 14,
                          height: 1.6,
                        ),
                      ),
                    ],
                    if (blk.items.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      ...blk.items.asMap().entries.map((it) {
                        final prefix = blk.type == 'numbered_steps' ? '${it.key + 1}. ' : '• ';
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                prefix,
                                style: const TextStyle(
                                  color: Color(0xFFFFA66B),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  it.value,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13.8,
                                    height: 1.55,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                    if (blk.diagramId != null && blk.diagramId!.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      NaAiBiologyDiagram(
                        diagramId: blk.diagramId!,
                        caption: blk.diagramCaption,
                      ),
                    ],
                    if (showCitations && blk.sourceRefs.isNotEmpty && blk.type != 'source_reference') ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: blk.sourceRefs.map((ref) {
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              ref.citationLabel,
                              style: const TextStyle(color: Colors.white60, fontSize: 10.5),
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
    );
  }
}

