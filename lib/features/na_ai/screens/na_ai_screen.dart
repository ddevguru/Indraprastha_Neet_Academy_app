import 'dart:async';
import 'package:flutter/material.dart';

import '../../../theme/app_tokens.dart';
import '../models/na_ai_models.dart';
import '../services/na_ai_repository.dart';
import '../widgets/na_ai_whiteboard.dart';

class NaAiScreen extends StatefulWidget {
  const NaAiScreen({super.key});

  @override
  State<NaAiScreen> createState() => _NaAiScreenState();
}

class _NaAiScreenState extends State<NaAiScreen> {
  final _repo = NaAiRepository();
  final _questionCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  bool _loadingInit = true;
  bool _sending = false;
  String? _error;

  List<NaAiSubject> _subjects = [];
  List<NaAiClass> _classes = [];
  List<NaAiChapter> _chapters = [];
  List<NaAiConversationSummary> _conversations = [];

  int? _selectedSubjectId;
  int? _selectedClassId;
  int? _selectedChapterId;
  String _mode = 'learn'; // learn | doubt | revision

  int? _activeConvId;
  NaAiStructuredLesson? _activeLesson;
  int _visibleCount = 1;
  int _activeBlockIndex = 0;
  bool _showCitations = true;
  bool _feedbackSent = false;

  Timer? _autoStepTimer;
  bool _autoPlaying = false;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _autoStepTimer?.cancel();
    _questionCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loadingInit = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _repo.fetchSubjects(),
        _repo.fetchConversations(),
      ]);
      final subjs = results[0] as List<NaAiSubject>;
      final convs = results[1] as List<NaAiConversationSummary>;

      int? subjId;
      if (subjs.isNotEmpty) {
        final bio = subjs.firstWhere(
          (s) => s.slug == 'biology',
          orElse: () => subjs.first,
        );
        subjId = bio.id;
      }

      if (!mounted) return;
      setState(() {
        _subjects = subjs;
        _conversations = convs;
        _selectedSubjectId = subjId;
        _loadingInit = false;
      });

      if (subjId != null) {
        await _loadClassesAndChapters(subjId);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingInit = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _loadClassesAndChapters(int subjectId) async {
    try {
      final clsList = await _repo.fetchClasses(subjectId);
      final classId = clsList.isNotEmpty ? clsList.first.id : null;
      final chList = await _repo.fetchChapters(subjectId, classId: classId);
      if (!mounted) return;
      setState(() {
        _classes = clsList;
        _selectedClassId = classId;
        _chapters = chList;
        _selectedChapterId = chList.isNotEmpty ? chList.first.id : null;
      });
    } catch (_) {}
  }

  Future<void> _onClassChanged(int classId) async {
    if (_selectedSubjectId == null) return;
    setState(() => _selectedClassId = classId);
    try {
      final chList = await _repo.fetchChapters(_selectedSubjectId!, classId: classId);
      if (!mounted) return;
      setState(() {
        _chapters = chList;
        _selectedChapterId = chList.isNotEmpty ? chList.first.id : null;
      });
    } catch (_) {}
  }

  void _startNewChat() {
    _autoStepTimer?.cancel();
    setState(() {
      _activeConvId = null;
      _activeLesson = null;
      _visibleCount = 1;
      _activeBlockIndex = 0;
      _autoPlaying = false;
      _feedbackSent = false;
      _error = null;
    });
  }

  Future<void> _openConversation(int convId) async {
    try {
      final msgs = await _repo.fetchConversationMessages(convId);
      final lastWithLesson = msgs.reversed.cast<NaAiConversationMessage?>().firstWhere(
            (m) => m?.lesson != null,
            orElse: () => null,
          );
      if (!mounted) return;
      setState(() {
        _activeConvId = convId;
        _activeLesson = lastWithLesson?.lesson;
        _visibleCount = _activeLesson?.blocks.length ?? 1;
        _activeBlockIndex = 0;
        _autoPlaying = false;
        _feedbackSent = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open chat: $e')),
        );
      }
    }
  }

  Future<void> _sendQuestion([String? preset]) async {
    final q = (preset ?? _questionCtrl.text).trim();
    if (q.isEmpty || _selectedSubjectId == null || _sending) return;

    _autoStepTimer?.cancel();
    setState(() {
      _sending = true;
      _error = null;
      _autoPlaying = false;
      if (preset == null) _questionCtrl.clear();
    });

    try {
      final res = await _repo.sendChat(
        question: q,
        subjectId: _selectedSubjectId!,
        classId: _selectedClassId,
        chapterId: _selectedChapterId,
        mode: _mode,
        conversationId: _activeConvId,
      );

      final convs = await _repo.fetchConversations();
      if (!mounted) return;
      setState(() {
        _activeConvId = res.conversationId;
        _activeLesson = res.lesson;
        _visibleCount = 1;
        _activeBlockIndex = 0;
        _conversations = convs;
        _sending = false;
        _feedbackSent = false;
      });
      _startAutoStepReveal();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _startAutoStepReveal() {
    _autoStepTimer?.cancel();
    if (_activeLesson == null || _activeLesson!.blocks.length <= 1) return;
    setState(() => _autoPlaying = true);
    _autoStepTimer = Timer.periodic(const Duration(seconds: 3), (t) {
      if (!mounted || _activeLesson == null) {
        t.cancel();
        return;
      }
      if (_visibleCount < _activeLesson!.blocks.length) {
        setState(() {
          _visibleCount++;
          _activeBlockIndex = _visibleCount - 1;
        });
      } else {
        t.cancel();
        setState(() => _autoPlaying = false);
      }
    });
  }

  void _showHistorySheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          builder: (_, sc) => Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'NA AI Chat History',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _startNewChat();
                      },
                      icon: const Icon(Icons.add),
                      label: const Text('New Chat'),
                    ),
                  ],
                ),
                const Divider(),
                Expanded(
                  child: _conversations.isEmpty
                      ? const Center(child: Text('No conversations yet.'))
                      : ListView.builder(
                          controller: sc,
                          itemCount: _conversations.length,
                          itemBuilder: (_, i) {
                            final c = _conversations[i];
                            return ListTile(
                              selected: c.id == _activeConvId,
                              leading: const Icon(Icons.auto_awesome, color: Color(0xFFFF5A00)),
                              title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(c.mode.toUpperCase()),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline, color: Colors.red),
                                onPressed: () async {
                                  await _repo.deleteConversation(c.id);
                                  setState(() {
                                    _conversations.removeWhere((x) => x.id == c.id);
                                    if (_activeConvId == c.id) _startNewChat();
                                  });
                                  if (ctx.mounted) Navigator.pop(ctx);
                                },
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                _openConversation(c.id);
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.psychology_alt_rounded, color: Color(0xFFFF5A00)),
            SizedBox(width: 8),
            Text('NA AI Tutor', style: TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Chat History',
            icon: const Icon(Icons.history_rounded),
            onPressed: _showHistorySheet,
          ),
          IconButton(
            tooltip: 'New Lesson',
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: _startNewChat,
          ),
        ],
      ),
      body: _loadingInit
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Curriculum & Mode Selector Bar
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF171A22) : const Color(0xFFF8FAFC),
                    border: Border(
                      bottom: BorderSide(color: Colors.grey.withValues(alpha: 0.2)),
                    ),
                  ),
                  child: Column(
                    children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            DropdownButton<int>(
                              value: _selectedSubjectId,
                              underline: const SizedBox.shrink(),
                              items: _subjects
                                  .map((s) => DropdownMenuItem(value: s.id, child: Text(s.name)))
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _selectedSubjectId = v);
                                  _loadClassesAndChapters(v);
                                }
                              },
                            ),
                            const SizedBox(width: 8),
                            if (_classes.isNotEmpty)
                              DropdownButton<int>(
                                value: _selectedClassId,
                                underline: const SizedBox.shrink(),
                                items: _classes
                                    .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                                    .toList(),
                                onChanged: (v) {
                                  if (v != null) _onClassChanged(v);
                                },
                              ),
                            const SizedBox(width: 8),
                            if (_chapters.isNotEmpty)
                              DropdownButton<int>(
                                value: _selectedChapterId,
                                underline: const SizedBox.shrink(),
                                items: _chapters
                                    .map((ch) => DropdownMenuItem(
                                          value: ch.id,
                                          child: Text('Ch ${ch.chapterNumber}: ${ch.name}'),
                                        ))
                                    .toList(),
                                onChanged: (v) => setState(() => _selectedChapterId = v),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          for (final m in [('learn', 'Learn'), ('doubt', 'Doubt'), ('revision', 'Revision')])
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(m.$2, style: const TextStyle(fontSize: 12)),
                                selected: _mode == m.$1,
                                selectedColor: const Color(0xFFFF5A00).withValues(alpha: 0.2),
                                onSelected: (_) => setState(() => _mode = m.$1),
                              ),
                            ),
                          const Spacer(),
                          FilterChip(
                            label: const Text('Citations', style: TextStyle(fontSize: 11.5)),
                            selected: _showCitations,
                            onSelected: (v) => setState(() => _showCitations = v),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                if (_error != null)
                  Container(
                    width: double.infinity,
                    color: Colors.red.withValues(alpha: 0.12),
                    padding: const EdgeInsets.all(10),
                    child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12.5)),
                  ),

                // Main Whiteboard Area
                Expanded(
                  child: SingleChildScrollView(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.all(14),
                    child: _activeLesson == null
                        ? _buildWelcomeState()
                        : Column(
                            children: [
                              // Step Controls Bar
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                margin: const EdgeInsets.only(bottom: 10),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFFFF7ED),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: const Color(0xFFFF5A00).withValues(alpha: 0.35)),
                                ),
                                child: Row(
                                  children: [
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: Icon(
                                        _autoPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled,
                                        color: const Color(0xFFFF5A00),
                                      ),
                                      onPressed: () {
                                        if (_autoPlaying) {
                                          _autoStepTimer?.cancel();
                                          setState(() => _autoPlaying = false);
                                        } else {
                                          _startAutoStepReveal();
                                        }
                                      },
                                    ),
                                    Text(
                                      'Step $_visibleCount / ${_activeLesson!.blocks.length}',
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                                    ),
                                    const Spacer(),
                                    if (_visibleCount < _activeLesson!.blocks.length)
                                      TextButton(
                                        onPressed: () => setState(() {
                                          _visibleCount++;
                                          _activeBlockIndex = _visibleCount - 1;
                                        }),
                                        child: const Text('Next Step'),
                                      ),
                                    if (_visibleCount < _activeLesson!.blocks.length)
                                      TextButton(
                                        onPressed: () {
                                          _autoStepTimer?.cancel();
                                          setState(() {
                                            _visibleCount = _activeLesson!.blocks.length;
                                            _autoPlaying = false;
                                          });
                                        },
                                        child: const Text('Show All'),
                                      ),
                                  ],
                                ),
                              ),

                              NaAiWhiteboard(
                                lesson: _activeLesson!,
                                visibleCount: _visibleCount,
                                activeBlockIndex: _activeBlockIndex,
                                showCitations: _showCitations,
                                onSelectBlock: (idx) => setState(() => _activeBlockIndex = idx),
                              ),

                              const SizedBox(height: 12),
                              // Feedback Bar
                              if (!_feedbackSent)
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Text('Rate this lesson: ', style: TextStyle(fontSize: 12.5)),
                                    for (int r = 1; r <= 5; r++)
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(Icons.star_border_rounded, color: Colors.amber, size: 22),
                                        onPressed: () async {
                                          final messenger = ScaffoldMessenger.of(context);
                                          await _repo.submitFeedback(rating: r);
                                          if (!mounted) return;
                                          setState(() => _feedbackSent = true);
                                          messenger.showSnackBar(
                                            const SnackBar(content: Text('Thanks for your feedback!')),
                                          );
                                        },
                                      ),
                                  ],
                                ),
                            ],
                          ),
                  ),
                ),

                // Question Input Bar
                SafeArea(
                  top: false,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF171A22) : Colors.white,
                      border: Border(top: BorderSide(color: Colors.grey.withValues(alpha: 0.2))),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _questionCtrl,
                            minLines: 1,
                            maxLines: 3,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _sendQuestion(),
                            decoration: InputDecoration(
                              hintText: 'Ask NA AI from NCERT & Academy Notes...',
                              filled: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: _sending ? null : () => _sendQuestion(),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFFF5A00),
                            minimumSize: const Size(48, 48),
                            shape: const CircleBorder(),
                            padding: EdgeInsets.zero,
                          ),
                          child: _sending
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.send_rounded, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildWelcomeState() {
    const samples = [
      'Explain Binomial Nomenclature with rules and Mangifera indica example',
      'What is Taxonomic Hierarchy? Show all 7 categories',
      'What are the defining characteristics of living organisms?',
      'Explain Taxonomy vs Systematics',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFFF5A00).withValues(alpha: 0.5)),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome, color: Color(0xFFFF5A00)),
                  SizedBox(width: 8),
                  Text(
                    'NA AI — Grounded NEET Tutor',
                    style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              SizedBox(height: 8),
              Text(
                'Ask any question from your uploaded NCERT & Academy notes. NA AI generates an interactive whiteboard lesson with diagrams, high-yield NEET points, and exact page citations.',
                style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'Try asking:',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        const SizedBox(height: 10),
        ...samples.map(
          (q) => Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: InkWell(
              onTap: () => _sendQuestion(q),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFF5A00).withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.bolt_rounded, color: Color(0xFFFF5A00), size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text(q, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                    const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Colors.grey),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

