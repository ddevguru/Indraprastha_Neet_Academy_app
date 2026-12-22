import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/na_ai_models.dart';
import 'na_ai_slide_player_screen.dart';

class NaAiCourseDetailScreen extends StatefulWidget {
  const NaAiCourseDetailScreen({
    super.key,
    required this.course,
    this.language = 'hinglish',
    this.onRefreshCatalog,
  });

  final NaAiCourse course;
  final String language;
  final VoidCallback? onRefreshCatalog;

  @override
  State<NaAiCourseDetailScreen> createState() => _NaAiCourseDetailScreenState();
}

class _NaAiCourseDetailScreenState extends State<NaAiCourseDetailScreen> {
  int _subjectIndex = 0;
  final Set<String> _expandedChapters = {};

  @override
  void initState() {
    super.initState();
    if (widget.course.subjects.isNotEmpty &&
        widget.course.subjects[0].chapters.isNotEmpty) {
      _expandedChapters.add(widget.course.subjects[0].chapters[0].id);
    }
  }

  Future<void> _launchSession(NaAiCourseSubject subj, NaAiCourseChapter ch, NaAiSessionItem item) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => NaAiSlidePlayerScreen(
          sessionId: item.id,
          courseId: widget.course.id,
          subjectSlug: subj.slug,
          topic: item.title,
          subject: subj.name,
          chapter: ch.name,
          mode: 'session',
          language: widget.language,
        ),
      ),
    );
    widget.onRefreshCatalog?.call();
  }

  @override
  Widget build(BuildContext context) {
    final subjects = widget.course.subjects;
    final activeSubj = subjects.isNotEmpty
        ? subjects[_subjectIndex.clamp(0, subjects.length - 1)]
        : null;
    final pct = widget.course.progressPercent.clamp(0, 100);

    return Scaffold(
      backgroundColor: const Color(0xFFFFFBF7),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: const Color(0xFF111827),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Course Header + Progress Ring
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.course.title,
                        style: const TextStyle(
                          color: Color(0xFF111827),
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${widget.course.completedSessions}/${widget.course.totalSessions} AI Sessions • '
                        '${widget.course.practicePapers} Practice Papers • '
                        '${widget.course.testsCount} Tests',
                        style: const TextStyle(
                          color: Color(0xFF6B7280),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 52,
                  height: 52,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: pct / 100.0,
                        strokeWidth: 4,
                        backgroundColor: const Color(0xFFE5E7EB),
                        color: const Color(0xFFFF5A00),
                      ),
                      Text(
                        '$pct%',
                        style: const TextStyle(
                          color: Color(0xFF111827),
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Subject Tabs (Physics | Chemistry | Biology)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFE5E7EB))),
            ),
            child: Row(
              children: [
                for (int i = 0; i < subjects.length; i++)
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          _subjectIndex = i;
                          if (subjects[i].chapters.isNotEmpty) {
                            _expandedChapters.add(subjects[i].chapters[0].id);
                          }
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: _subjectIndex == i
                                  ? const Color(0xFFFF5A00)
                                  : Colors.transparent,
                              width: 2.5,
                            ),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          subjects[i].name,
                          style: TextStyle(
                            color: _subjectIndex == i
                                ? const Color(0xFF111827)
                                : const Color(0xFF6B7280),
                            fontSize: 13.5,
                            fontWeight: _subjectIndex == i ? FontWeight.w800 : FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          if (activeSubj != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Text(
                'Includes ${activeSubj.totalSessions} AI Sessions, ${activeSubj.practicePapers} Practice Papers & ${activeSubj.testsCount} Tests',
                style: const TextStyle(
                  color: Color(0xFF374151),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),

            // Chapters Accordion List
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                itemCount: activeSubj.chapters.length,
                itemBuilder: (context, idx) {
                  final ch = activeSubj.chapters[idx];
                  final isOpen = _expandedChapters.contains(ch.id);

                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFF3E8DF)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            setState(() {
                              if (isOpen) {
                                _expandedChapters.remove(ch.id);
                              } else {
                                _expandedChapters.add(ch.id);
                              }
                            });
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        ch.name,
                                        style: const TextStyle(
                                          color: Color(0xFF111827),
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'Includes ${ch.sessions.length} AI Sessions and ${ch.practicePapers} Practice Papers',
                                        style: const TextStyle(
                                          color: Color(0xFF6B7280),
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  isOpen
                                      ? Icons.keyboard_arrow_up_rounded
                                      : Icons.keyboard_arrow_down_rounded,
                                  color: const Color(0xFF6B7280),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (isOpen) ...[
                          const Divider(height: 1, color: Color(0xFFF3F4F6)),
                          for (final s in ch.sessions)
                            InkWell(
                              onTap: () => _launchSession(activeSubj, ch, s),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                child: Row(
                                  children: [
                                    // Miniature Slide Preview Card
                                    Container(
                                      width: 58,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFF7ED),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: const Color(0xFFFF5A00).withValues(alpha: 0.45),
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.play_circle_fill_rounded,
                                        color: Color(0xFFFF5A00),
                                        size: 22,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            s.title,
                                            style: const TextStyle(
                                              color: Color(0xFF111827),
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Row(
                                            children: [
                                              Text(
                                                'AI Session  |  ${s.durationMin} Minutes',
                                                style: const TextStyle(
                                                  color: Color(0xFF6B7280),
                                                  fontSize: 11.5,
                                                ),
                                              ),
                                              if (s.completed) ...[
                                                const SizedBox(width: 8),
                                                const Icon(
                                                  Icons.check_circle_rounded,
                                                  size: 14,
                                                  color: Color(0xFF10B981),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      color: Color(0xFF9CA3AF),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          // Practice Paper Link Row (like Jeet AI)
                          InkWell(
                            onTap: () => context.go('/dashboard/2'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                              decoration: const BoxDecoration(
                                color: Color(0xFFFAF8FF),
                                borderRadius: BorderRadius.vertical(bottom: Radius.circular(14)),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 58,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEDE9FE),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(
                                      Icons.description_rounded,
                                      color: Color(0xFF7C3AED),
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  const Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Chapter Practice Paper',
                                          style: TextStyle(
                                            color: Color(0xFF111827),
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        Text(
                                          'Practice Paper  |  NEET MCQs',
                                          style: TextStyle(color: Color(0xFF6B7280), fontSize: 11.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.arrow_forward_ios_rounded, size: 13, color: Color(0xFF7C3AED)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

