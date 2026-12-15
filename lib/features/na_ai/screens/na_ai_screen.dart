import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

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
  final _tts = FlutterTts();
  final _picker = ImagePicker();
  final _recorder = AudioRecorder();

  bool _loadingInit = true;
  bool _sending = false;
  bool _recording = false;
  bool _transcribing = false;
  String? _error;

  File? _selectedImage;
  String? _selectedImageMime;

  List<NaAiConversationSummary> _conversations = [];
  String _mode = 'learn'; // learn | doubt | revision

  int? _activeConvId;
  NaAiStructuredLesson? _activeLesson;
  String? _currentQuestion;
  int _visibleCount = 1;
  int _activeBlockIndex = 0;
  double _speechProgress = -1.0;
  bool _showCitations = true;
  bool _feedbackSent = false;

  Timer? _autoStepTimer;
  bool _autoPlaying = false;
  bool _voiceEnabled = true;

  @override
  void initState() {
    super.initState();
    _initTts();
    _loadInitial();
  }

  Future<void> _initTts() async {
    try {
      await _tts.setLanguage('en-IN');
      await _tts.setSpeechRate(0.50);
      await _tts.setPitch(1.05);
      await _tts.setVolume(1.0);
      final voices = await _tts.getVoices;
      if (voices is List) {
        Map<String, String>? chosen;
        for (final v in voices) {
          if (v is Map) {
            final name = (v['name'] ?? '').toString().toLowerCase();
            final locale = (v['locale'] ?? '').toString().toLowerCase();
            if (locale.contains('en-in') || locale.contains('en_in') || name.contains('india')) {
              final mapVoice = {
                'name': (v['name'] ?? '').toString(),
                'locale': (v['locale'] ?? '').toString(),
              };
              if (name.contains('female') || name.contains('in-x-ene') || name.contains('in-x-end')) {
                chosen = mapVoice;
                break;
              }
              chosen ??= mapVoice;
            }
          }
        }
        if (chosen != null) {
          await _tts.setVoice(chosen);
        }
      }
      _tts.setProgressHandler((String text, int start, int end, String word) {
        if (!mounted || text.isEmpty) return;
        final prog = (start / text.length).clamp(0.0, 1.0);
        setState(() => _speechProgress = prog);
      });
      _tts.setCompletionHandler(() {
        if (!mounted || !_autoPlaying || _activeLesson == null) return;
        if (_activeBlockIndex + 1 < _activeLesson!.blocks.length) {
          final nextIdx = _activeBlockIndex + 1;
          setState(() {
            if (_visibleCount <= nextIdx) _visibleCount = nextIdx + 1;
            _activeBlockIndex = nextIdx;
            _speechProgress = -1.0;
          });
          _speakBlock(nextIdx);
        } else {
          setState(() {
            _autoPlaying = false;
            _speechProgress = -1.0;
          });
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _autoStepTimer?.cancel();
    _tts.stop();
    _recorder.dispose();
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
      final convs = await _repo.fetchConversations();
      if (!mounted) return;
      setState(() {
        _conversations = convs;
        _loadingInit = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingInit = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _startNewChat() {
    _autoStepTimer?.cancel();
    _tts.stop();
    setState(() {
      _activeConvId = null;
      _activeLesson = null;
      _currentQuestion = null;
      _visibleCount = 1;
      _activeBlockIndex = 0;
      _speechProgress = -1.0;
      _autoPlaying = false;
      _feedbackSent = false;
      _error = null;
    });
  }

  Future<void> _openConversation(int convId) async {
    _autoStepTimer?.cancel();
    await _tts.stop();
    try {
      final msgs = await _repo.fetchConversationMessages(convId);
      final lastWithLesson = msgs.reversed.cast<NaAiConversationMessage?>().firstWhere(
            (m) => m?.lesson != null,
            orElse: () => null,
          );
      final lastStudent = msgs.reversed.cast<NaAiConversationMessage?>().firstWhere(
            (m) => m?.role == 'student',
            orElse: () => null,
          );
      if (!mounted) return;
      setState(() {
        _activeConvId = convId;
        _activeLesson = lastWithLesson?.lesson;
        _currentQuestion = lastStudent?.content;
        _visibleCount = _activeLesson?.blocks.length ?? 1;
        _activeBlockIndex = 0;
        _speechProgress = -1.0;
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

  Future<void> _speakBlock(int index) async {
    if (!_voiceEnabled || _activeLesson == null || index < 0 || index >= _activeLesson!.blocks.length) return;
    final blk = _activeLesson!.blocks[index];
    final text = blk.narration.trim().isNotEmpty ? blk.narration.trim() : (blk.content ?? '').trim();
    if (text.isEmpty) {
      if (_autoPlaying && index + 1 < _activeLesson!.blocks.length) {
        final nextIdx = index + 1;
        setState(() {
          if (_visibleCount <= nextIdx) _visibleCount = nextIdx + 1;
          _activeBlockIndex = nextIdx;
        });
        _speakBlock(nextIdx);
      }
      return;
    }
    try {
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {}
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
    if (_sending || _transcribing) return;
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
          _questionCtrl.text = text;
          await _sendQuestion(text);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not hear clearly. Please try again.')),
          );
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

    try {
      final ok = await _recorder.hasPermission();
      if (!ok) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Microphone permission is required for voice questions.')),
          );
        }
        return;
      }
      await _tts.stop();
      final dir = await getTemporaryDirectory();
      final filePath = '${dir.path}/na_ai_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 16000),
        path: filePath,
      );
      if (mounted) {
        setState(() {
          _recording = true;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _recording = false;
          _error = 'Could not start mic: $e';
        });
      }
    }
  }

  Future<void> _sendQuestion([String? preset]) async {
    final q = (preset ?? _questionCtrl.text).trim();
    final imgFile = _selectedImage;
    final imgMime = _selectedImageMime;
    if ((q.isEmpty && imgFile == null) || _sending) return;

    _autoStepTimer?.cancel();
    await _tts.stop();
    setState(() {
      _sending = true;
      _error = null;
      _autoPlaying = false;
      _currentQuestion = q.isNotEmpty ? q : 'Solving uploaded image question...';
      _speechProgress = -1.0;
      if (preset == null) _questionCtrl.clear();
      _selectedImage = null;
      _selectedImageMime = null;
    });

    try {
      String? imgB64;
      if (imgFile != null && await imgFile.exists()) {
        final bytes = await imgFile.readAsBytes();
        imgB64 = base64Encode(bytes);
      }

      final res = await _repo.sendChat(
        question: q,
        mode: _mode,
        conversationId: _activeConvId,
        imageBase64: imgB64,
        imageMime: imgMime,
      );

      final convs = await _repo.fetchConversations();
      if (!mounted) return;
      setState(() {
        _activeConvId = res.conversationId;
        _activeLesson = res.lesson;
        if (res.extractedQuestion != null && res.extractedQuestion!.isNotEmpty) {
          _currentQuestion = q.isNotEmpty
              ? '$q\n\n${res.extractedQuestion}'
              : res.extractedQuestion;
        }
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
    if (_activeLesson == null || _activeLesson!.blocks.isEmpty) return;
    setState(() => _autoPlaying = true);
    if (_voiceEnabled) {
      _speakBlock(_activeBlockIndex);
      return;
    }
    if (_activeLesson!.blocks.length <= 1) {
      setState(() => _autoPlaying = false);
      return;
    }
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
            tooltip: _voiceEnabled ? 'Mute Indian English Voice' : 'Enable Indian English Voice',
            icon: Icon(_voiceEnabled ? Icons.volume_up_rounded : Icons.volume_off_rounded),
            onPressed: () {
              setState(() => _voiceEnabled = !_voiceEnabled);
              if (!_voiceEnabled) {
                _tts.stop();
              } else if (_activeLesson != null) {
                _speakBlock(_activeBlockIndex);
              }
            },
          ),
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
                // Compact Mode Selector Bar (ChatGPT-style direct asking across all subjects)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF171A22) : const Color(0xFFF8FAFC),
                    border: Border(
                      bottom: BorderSide(color: Colors.grey.withValues(alpha: 0.2)),
                    ),
                  ),
                  child: Row(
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
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_currentQuestion != null && _currentQuestion!.isNotEmpty)
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  margin: const EdgeInsets.only(bottom: 10),
                                  decoration: BoxDecoration(
                                    color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.12)
                                          : Colors.black.withValues(alpha: 0.08),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'YOUR QUESTION',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFFFF5A00),
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      SelectableText(
                                        _currentQuestion!,
                                        style: const TextStyle(fontSize: 13.5, height: 1.45),
                                      ),
                                    ],
                                  ),
                                ),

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
                                          _tts.stop();
                                          setState(() => _autoPlaying = false);
                                        } else {
                                          if (_activeBlockIndex >= _activeLesson!.blocks.length - 1) {
                                            setState(() {
                                              _activeBlockIndex = 0;
                                              _visibleCount = 1;
                                            });
                                          }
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
                                speechProgress: _speechProgress,
                                showCitations: _showCitations,
                                onSelectBlock: (idx) {
                                  setState(() {
                                    _activeBlockIndex = idx;
                                    _speechProgress = -1.0;
                                  });
                                  if (_voiceEnabled) _speakBlock(idx);
                                },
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

                // Question Input Bar (Text + Camera/Gallery Image + Voice Mic)
                SafeArea(
                  top: false,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF171A22) : Colors.white,
                      border: Border(top: BorderSide(color: Colors.grey.withValues(alpha: 0.2))),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_recording || _transcribing)
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: (_recording ? Colors.red : const Color(0xFFFF5A00)).withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _recording ? Colors.red : const Color(0xFFFF5A00)),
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
                                        ? 'Listening... Tap Mic again to stop & ask'
                                        : 'Transcribing your voice question...',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: _recording ? Colors.red : const Color(0xFFFF5A00),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (_selectedImage != null)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFFF5A00).withValues(alpha: 0.45)),
                            ),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.file(
                                    _selectedImage!,
                                    width: 48,
                                    height: 48,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                const Expanded(
                                  child: Text(
                                    'Question photo attached — tap Send to solve',
                                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.close_rounded, size: 20),
                                  onPressed: () => setState(() {
                                    _selectedImage = null;
                                    _selectedImageMime = null;
                                  }),
                                ),
                              ],
                            ),
                          ),
                        Row(
                          children: [
                            IconButton(
                              tooltip: 'Upload or Capture Question Image',
                              onPressed: _sending ? null : _showImagePickerSheet,
                              icon: const Icon(Icons.add_photo_alternate_rounded, color: Color(0xFFFF5A00)),
                            ),
                            Expanded(
                              child: TextField(
                                controller: _questionCtrl,
                                minLines: 1,
                                maxLines: 3,
                                textInputAction: TextInputAction.send,
                                onSubmitted: (_) => _sendQuestion(),
                                decoration: InputDecoration(
                                  hintText: 'Ask by text, photo, or mic...',
                                  filled: true,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(24),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              tooltip: _recording ? 'Stop & Send Voice' : 'Ask with Voice',
                              onPressed: (_sending || _transcribing) ? null : _toggleVoiceRecording,
                              icon: Icon(
                                _recording ? Icons.stop_circle_rounded : Icons.mic_rounded,
                                color: _recording ? Colors.red : const Color(0xFFFF5A00),
                                size: 26,
                              ),
                            ),
                            const SizedBox(width: 2),
                            FilledButton(
                              onPressed: _sending ? null : () => _sendQuestion(),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFFF5A00),
                                minimumSize: const Size(46, 46),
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
      'Which of the following organisms do not reproduce? (a) Mules (b) Worker bees (c) Infertile human couples (d) All of these',
      'What is IUPAC nomenclature of organic compounds?',
      'Explain Binomial Nomenclature with rules and Mangifera indica example',
      'What is Taxonomic Hierarchy? Show all 7 categories',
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
                    'NA NEET Tutor',
                    style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              SizedBox(height: 8),
              Text(
                'Ask any Biology, Chemistry, or Physics question directly like ChatGPT. NA AI answers from NCERT & Academy notes with Indian English voice narration and whiteboard citations.',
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

