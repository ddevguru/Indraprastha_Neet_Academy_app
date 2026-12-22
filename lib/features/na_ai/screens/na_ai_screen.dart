import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../models/na_ai_models.dart';
import '../services/na_ai_repository.dart';
import '../widgets/na_ai_whiteboard.dart';
import 'na_ai_course_detail_screen.dart';
import 'na_ai_slide_player_screen.dart';

class NaAiScreen extends StatefulWidget {
  const NaAiScreen({super.key});

  @override
  State<NaAiScreen> createState() => _NaAiScreenState();
}

class _NaAiScreenState extends State<NaAiScreen> {
  final _repo = NaAiRepository();
  final _doubtCtrl = TextEditingController();
  final _sessionSearchCtrl = TextEditingController();
  final _courseSearchCtrl = TextEditingController();
  final _picker = ImagePicker();
  final _recorder = AudioRecorder();

  // 0: AI Doubt, 1: AI Session, 2: AI Course (defaults to AI Session or AI Doubt)
  int _activeTab = 1;
  String _language = 'hinglish'; // hinglish | english

  bool _loadingCatalog = true;
  bool _loadingSearch = false;
  bool _recording = false;
  bool _transcribing = false;
  String? _error;

  File? _selectedImage;
  String? _selectedImageMime;

  List<NaAiCourse> _courses = [];
  List<NaAiSessionItem> _sessionResults = [];
  List<NaAiConversationSummary> _conversations = [];
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _recorder.dispose();
    _doubtCtrl.dispose();
    _sessionSearchCtrl.dispose();
    _courseSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loadingCatalog = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _repo.fetchCourseCatalog(),
        _repo.searchSessions(''),
        _repo.fetchConversations(),
      ]);
      if (!mounted) return;
      setState(() {
        _courses = results[0] as List<NaAiCourse>;
        _sessionResults = results[1] as List<NaAiSessionItem>;
        _conversations = results[2] as List<NaAiConversationSummary>;
        _loadingCatalog = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingCatalog = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _onSearchSessionsChanged(String query) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 220), () async {
      setState(() => _loadingSearch = true);
      try {
        final list = await _repo.searchSessions(query);
        if (!mounted) return;
        setState(() {
          _sessionResults = list;
          _loadingSearch = false;
        });
      } catch (_) {
        if (mounted) setState(() => _loadingSearch = false);
      }
    });
  }

  Future<void> _launchSessionPlayer({
    String? sessionId,
    String courseId = '',
    String subjectSlug = '',
    required String topic,
    String question = '',
    String subject = '',
    String chapter = '',
    String mode = 'session',
    String? imageBase64,
    String? imageMime,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => NaAiSlidePlayerScreen(
          sessionId: sessionId,
          courseId: courseId,
          subjectSlug: subjectSlug,
          topic: topic,
          question: question,
          subject: subject,
          chapter: chapter,
          mode: mode,
          language: _language,
          imageBase64: imageBase64,
          imageMime: imageMime,
        ),
      ),
    );
    _refreshHistoryAndCatalog();
  }

  Future<void> _refreshHistoryAndCatalog() async {
    try {
      final convs = await _repo.fetchConversations();
      final courses = await _repo.fetchCourseCatalog();
      if (!mounted) return;
      setState(() {
        _conversations = convs;
        _courses = courses;
      });
    } catch (_) {}
  }

  Future<void> _submitDoubt([String? preset]) async {
    final q = (preset ?? _doubtCtrl.text).trim();
    final imgFile = _selectedImage;
    final imgMime = _selectedImageMime;
    if (q.isEmpty && imgFile == null) return;

    String? imgB64;
    if (imgFile != null && await imgFile.exists()) {
      final bytes = await imgFile.readAsBytes();
      imgB64 = base64Encode(bytes);
    }

    if (preset == null) _doubtCtrl.clear();
    setState(() {
      _selectedImage = null;
      _selectedImageMime = null;
    });

    await _launchSessionPlayer(
      topic: q.isNotEmpty ? q : 'Photo Doubt Solution',
      question: q,
      mode: 'doubt',
      imageBase64: imgB64,
      imageMime: imgMime,
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 82,
        maxWidth: 1400,
      );
      if (picked == null) return;
      final lower = picked.path.toLowerCase();
      final mime = lower.endsWith('.png')
          ? 'image/png'
          : lower.endsWith('.webp')
              ? 'image/webp'
              : 'image/jpeg';
      if (!mounted) return;
      setState(() {
        _selectedImage = File(picked.path);
        _selectedImageMime = mime;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not pick image: $e')),
        );
      }
    }
  }

  void _showImagePickerSheet() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded, color: Color(0xFFFF5A00)),
              title: const Text('Capture Question Photo (Camera)'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded, color: Color(0xFFFF5A00)),
              title: const Text('Upload Question Image (Gallery)'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleVoiceRecording() async {
    if (_transcribing) return;
    if (_recording) {
      try {
        final path = await _recorder.stop();
        if (!mounted) return;
        setState(() => _recording = false);
        if (path == null || path.isEmpty) return;

        setState(() => _transcribing = true);
        final text = await _repo.transcribeAudio(path);
        if (!mounted) return;
        setState(() => _transcribing = false);
        if (text.isNotEmpty) {
          if (_activeTab == 0) {
            _doubtCtrl.text = text;
            await _submitDoubt(text);
          } else {
            _sessionSearchCtrl.text = text;
            _onSearchSessionsChanged(text);
          }
        }
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _recording = false;
          _transcribing = false;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
      return;
    }

    final ok = await _recorder.hasPermission();
    if (!ok) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Microphone permission is required for voice questions.')),
        );
      }
      return;
    }
    final dir = await getTemporaryDirectory();
    final filePath = '${dir.path}/na_ai_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 16000),
      path: filePath,
    );
    if (mounted) setState(() => _recording = true);
  }

  Future<void> _openHistoryItem(NaAiConversationSummary summary) async {
    try {
      final msgs = await _repo.fetchConversationMessages(summary.id);
      if (!mounted) return;
      final lastWithDeck = msgs.reversed.cast<NaAiConversationMessage?>().firstWhere(
            (m) => m?.slideDeck != null && m!.slideDeck!.slides.isNotEmpty,
            orElse: () => null,
          );
      if (lastWithDeck != null) {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => NaAiSlidePlayerScreen(
              initialDeck: lastWithDeck.slideDeck,
              conversationId: summary.id,
              language: _language,
            ),
          ),
        );
        return;
      }

      // Legacy whiteboard lesson fallback
      final lastWithLesson = msgs.reversed.cast<NaAiConversationMessage?>().firstWhere(
            (m) => m?.lesson != null,
            orElse: () => null,
          );
      if (lastWithLesson?.lesson != null) {
        showDialog(
          context: context,
          builder: (ctx) => Dialog.fullscreen(
            child: Scaffold(
              appBar: AppBar(title: Text(summary.title)),
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: NaAiWhiteboard(
                  lesson: lastWithLesson!.lesson!,
                  visibleCount: lastWithLesson.lesson!.blocks.length,
                  activeBlockIndex: 0,
                  onSelectBlock: (_) {},
                ),
              ),
            ),
          ),
        );
      } else {
        await _launchSessionPlayer(topic: summary.title, mode: summary.mode);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open session: $e')),
        );
      }
    }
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
                const Text(
                  'Recent AI Sessions & Doubts',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const Divider(),
                Expanded(
                  child: _conversations.isEmpty
                      ? const Center(child: Text('No saved AI sessions yet.'))
                      : ListView.builder(
                          controller: sc,
                          itemCount: _conversations.length,
                          itemBuilder: (_, i) {
                            final c = _conversations[i];
                            return ListTile(
                              leading: const Icon(Icons.auto_awesome, color: Color(0xFFFF5A00)),
                              title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(c.mode.toUpperCase()),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline, color: Colors.red),
                                onPressed: () async {
                                  await _repo.deleteConversation(c.id);
                                  setState(() => _conversations.removeWhere((x) => x.id == c.id));
                                  if (ctx.mounted) Navigator.pop(ctx);
                                },
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                _openHistoryItem(c);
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
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFFFEFE2),
              Color(0xFFFFFBF8),
              Color(0xFFFDF8FF),
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Top Action Bar (History Menu + Back + Language Toggle)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'History',
                      icon: const Icon(Icons.menu_rounded, color: Color(0xFF1F2937)),
                      onPressed: _showHistorySheet,
                    ),
                    if (Navigator.of(context).canPop())
                      IconButton(
                        tooltip: 'Back to App',
                        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: Color(0xFF1F2937)),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    const Spacer(),
                    // Hinglish / English Voice Toggle Pill
                    InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () {
                        setState(() {
                          _language = _language == 'hinglish' ? 'english' : 'hinglish';
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: const Color(0xFFFDBA74)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.record_voice_over_rounded, size: 15, color: Color(0xFFFF5A00)),
                            const SizedBox(width: 6),
                            Text(
                              _language == 'hinglish' ? 'Hinglish Voice' : 'English Voice',
                              style: const TextStyle(
                                color: Color(0xFFD97706),
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Jeet-AI Style Brand Logo + Prompt Heading
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 16),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ShaderMask(
                          shaderCallback: (bounds) => const LinearGradient(
                            colors: [Color(0xFFFF8A00), Color(0xFFFF5A00)],
                          ).createShader(bounds),
                          child: const Text(
                            'NA',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 34,
                              fontWeight: FontWeight.w900,
                              fontStyle: FontStyle.italic,
                              letterSpacing: -1,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF9333EA), Color(0xFFEC4899)],
                            ),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'AI',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'What do you want to learn today?',
                      style: TextStyle(
                        color: Color(0xFF1F2937),
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),

              // 3 Segment Tabs: AI Doubt | AI Session | AI Course
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFF3E8DF)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      _buildTab(0, 'AI Doubt'),
                      _buildTab(1, 'AI Session'),
                      _buildTab(2, 'AI Course'),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 14),

              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                  ),
                ),

              // Active Tab Content
              Expanded(
                child: _loadingCatalog
                    ? const Center(child: CircularProgressIndicator(color: Color(0xFFFF5A00)))
                    : IndexedStack(
                        index: _activeTab,
                        children: [
                          _buildAiDoubtTab(),
                          _buildAiSessionTab(),
                          _buildAiCourseTab(),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTab(int index, String label) {
    final selected = _activeTab == index;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _activeTab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFFFF1E6) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: selected ? const Color(0xFFFF5A00) : const Color(0xFF6B7280),
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  // ==================== TAB 1: AI DOUBT ====================
  Widget _buildAiDoubtTab() {
    const quickDoubts = [
      'Two trains moving in opposite directions at 54 km/h and 36 km/h cross each other. Find relative speed.',
      'Why does C4 pathway prevent photorespiration in tropical plants?',
      'Which of the following organisms do not reproduce? (a) Mules (b) Worker bees (c) Infertile human couples (d) All of these',
      'Explain SN1 vs SN2 reaction mechanism with stereochemistry.',
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFF3E8DF)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                if (_recording || _transcribing)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: (_recording ? Colors.red : const Color(0xFFFF5A00)).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _recording ? Icons.graphic_eq_rounded : Icons.hourglass_top_rounded,
                          color: _recording ? Colors.red : const Color(0xFFFF5A00),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _recording
                                ? 'Listening... Tap Mic again to ask'
                                : 'Transcribing your voice...',
                            style: TextStyle(
                              color: _recording ? Colors.red : const Color(0xFFFF5A00),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_selectedImage != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF7ED),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFDBA74)),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.file(_selectedImage!, width: 48, height: 48, fit: BoxFit.cover),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Question photo attached',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF9A3412)),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => setState(() {
                            _selectedImage = null;
                            _selectedImageMime = null;
                          }),
                        ),
                      ],
                    ),
                  ),
                TextField(
                  controller: _doubtCtrl,
                  minLines: 2,
                  maxLines: 4,
                  style: const TextStyle(color: Color(0xFF111827), fontSize: 14),
                  decoration: const InputDecoration(
                    hintText: 'Ask any Physics, Chemistry or Biology doubt...\n(Type, upload question photo, or speak)',
                    hintStyle: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13.5),
                    border: InputBorder.none,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: _showImagePickerSheet,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFFF5A00),
                        side: const BorderSide(color: Color(0xFFFDBA74)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: const Icon(Icons.camera_alt_outlined, size: 18),
                      label: const Text('Photo', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: _toggleVoiceRecording,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _recording ? Colors.red : const Color(0xFFFF5A00),
                        side: BorderSide(color: _recording ? Colors.red : const Color(0xFFFDBA74)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: Icon(_recording ? Icons.stop_rounded : Icons.mic_none_rounded, size: 18),
                      label: Text(_recording ? 'Stop' : 'Speak', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    ),
                    const Spacer(),
                    FilledButton.icon(
                      onPressed: () => _submitDoubt(),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFFF5A00),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 20),
                      label: const Text('Solve Live', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Try asking a live doubt:',
            style: TextStyle(color: Color(0xFF374151), fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          for (final q in quickDoubts)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _submitDoubt(q),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFF3E8DF)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.bolt_rounded, color: Color(0xFFFF5A00), size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          q,
                          style: const TextStyle(color: Color(0xFF1F2937), fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                      const Icon(Icons.arrow_forward_ios_rounded, size: 13, color: Color(0xFF9CA3AF)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ==================== TAB 2: AI SESSION (Matches Jeet AI Video!) ====================
  Widget _buildAiSessionTab() {
    final query = _sessionSearchCtrl.text.trim();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFF3E8DF)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _sessionSearchCtrl,
                    onChanged: _onSearchSessionsChanged,
                    onSubmitted: (val) {
                      if (val.trim().isNotEmpty) {
                        _launchSessionPlayer(topic: val.trim(), mode: 'session');
                      }
                    },
                    style: const TextStyle(color: Color(0xFF111827), fontSize: 14),
                    decoration: const InputDecoration(
                      hintText: 'Search topic (e.g. Relative motion)',
                      hintStyle: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13.5),
                      border: InputBorder.none,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(
                    _recording ? Icons.stop_circle_rounded : Icons.mic_none_rounded,
                    color: _recording ? Colors.red : const Color(0xFF6B7280),
                    size: 20,
                  ),
                  onPressed: _toggleVoiceRecording,
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () {
                    if (query.isNotEmpty) {
                      _launchSessionPlayer(topic: query, mode: 'session');
                    }
                  },
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: query.isNotEmpty ? const Color(0xFFFF5A00) : const Color(0xFFE5E7EB),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 17),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: Container(
            margin: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFF3E8DF)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: _loadingSearch
                ? const Center(child: CircularProgressIndicator(color: Color(0xFFFF5A00)))
                : ListView(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    children: [
                      if (query.isNotEmpty)
                        ListTile(
                          leading: const CircleAvatar(
                            radius: 16,
                            backgroundColor: Color(0xFFFFF1E6),
                            child: Icon(Icons.auto_awesome, size: 16, color: Color(0xFFFF5A00)),
                          ),
                          title: Text(
                            'Teach "$query" as AI Session',
                            style: const TextStyle(
                              color: Color(0xFFFF5A00),
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: const Text('Custom interactive whiteboard lesson', style: TextStyle(fontSize: 11.5)),
                          trailing: const Icon(Icons.play_arrow_rounded, color: Color(0xFFFF5A00)),
                          onTap: () => _launchSessionPlayer(topic: query, mode: 'session'),
                        ),
                      for (final s in _sessionResults)
                        InkWell(
                          onTap: () => _launchSessionPlayer(
                            sessionId: s.id,
                            courseId: s.courseId,
                            subjectSlug: s.subjectSlug,
                            topic: s.title,
                            subject: s.subject,
                            chapter: s.chapter,
                            mode: 'session',
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                            child: Row(
                              children: [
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
                                      Text(
                                        s.subject,
                                        style: const TextStyle(
                                          color: Color(0xFF6B7280),
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFF1E6),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: const Color(0xFFFED7AA)),
                                  ),
                                  child: Text(
                                    s.tag,
                                    style: const TextStyle(
                                      color: Color(0xFF9A3412),
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  // ==================== TAB 3: AI COURSE (Matches Jeet AI Video!) ====================
  Widget _buildAiCourseTab() {
    final q = _courseSearchCtrl.text.trim().toLowerCase();
    final filtered = _courses.where((c) {
      if (q.isEmpty) return true;
      return c.title.toLowerCase().contains(q) || c.subtitle.toLowerCase().contains(q);
    }).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFF3E8DF)),
          ),
          child: TextField(
            controller: _courseSearchCtrl,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(color: Color(0xFF111827), fontSize: 14),
            decoration: const InputDecoration(
              hintText: 'Search NEET XI, NEET XII, Crash Course...',
              hintStyle: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13.5),
              border: InputBorder.none,
            ),
          ),
        ),
        for (final course in filtered)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFFFFFFF), Color(0xFFF5F8FF), Color(0xFFFFF5EE)],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE5E7EB)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            course.title,
                            style: const TextStyle(
                              color: Color(0xFF111827),
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${course.totalSessions} AI Sessions • ${course.practicePapers} Practice Papers • ${course.testsCount} Tests',
                            style: const TextStyle(color: Color(0xFF4B5563), fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          course.durationLabel,
                          style: const TextStyle(
                            color: Color(0xFF2563EB),
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Text(
                          'Course Duration',
                          style: TextStyle(color: Color(0xFF6B7280), fontSize: 10.5),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                for (final subj in course.subjects)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          subj.name,
                          style: const TextStyle(
                            color: Color(0xFF111827),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${subj.totalSessions} AI Sessions • ${subj.practicePapers} Practice Papers • ${subj.testsCount} Tests',
                          style: const TextStyle(color: Color(0xFF6B7280), fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => NaAiCourseDetailScreen(
                            course: course,
                            language: _language,
                            onRefreshCatalog: _refreshHistoryAndCatalog,
                          ),
                        ),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFFD97706),
                      side: const BorderSide(color: Color(0xFFFED7AA)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(
                      course.completedSessions > 0 ? 'Continue Learning' : 'Start Learning Free',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
