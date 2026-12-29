import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../auth/bloc/auth_bloc.dart';
import '../models/na_ai_models.dart';
import '../services/na_ai_repository.dart';
import '../widgets/na_ai_whiteboard.dart';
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
  final _picker = ImagePicker();
  final _recorder = AudioRecorder();
  final _speech = SpeechToText();

  // 0: Doubt, 1: Session (Course tab removed per user request)
  int _activeTab = 1;

  bool _loadingInit = true;
  bool _loadingSearch = false;
  bool _recording = false;
  bool _listeningNativeSpeech = false;
  bool _transcribing = false;
  bool _extractingPhotoText = false;
  String? _statusHint;
  String? _error;

  File? _selectedImage;
  String? _selectedImageMime;
  String? _lastVisionText;
  String? _lastVisionHint;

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
    _speech.stop();
    _recorder.dispose();
    _doubtCtrl.dispose();
    _sessionSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loadingInit = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _repo.searchSessions(''),
        _repo.fetchConversations(),
      ]);
      if (!mounted) return;
      setState(() {
        _sessionResults = results[0] as List<NaAiSessionItem>;
        _conversations = results[1] as List<NaAiConversationSummary>;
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

  String _loggedInName() {
    final full = (context.read<AuthBloc>().state.user?.fullName ?? '').trim();
    if (full.isEmpty) return '';
    return full;
  }

  ({String greeting, String wish}) _timeGreetingAndWish(String fullName) {
    final first = fullName.trim().isEmpty
        ? 'Student'
        : fullName.trim().split(RegExp(r'\s+')).first;
    final h = DateTime.now().hour;
    if (h >= 5 && h < 12) {
      return (
        greeting: 'Good morning, $first!',
        wish: 'Wishing you a bright & focused morning. What do you want to learn today?',
      );
    }
    if (h >= 12 && h < 17) {
      return (
        greeting: 'Good afternoon, $first!',
        wish: 'Wishing you a productive afternoon. What do you want to learn today?',
      );
    }
    if (h >= 17 && h < 21) {
      return (
        greeting: 'Good evening, $first!',
        wish: 'Wishing you a great evening session. What do you want to learn today?',
      );
    }
    return (
      greeting: 'Good evening, $first!',
      wish: 'Wishing you a sharp late-night study session. What do you want to learn today?',
    );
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
    String? visionHint,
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
          language: 'hinglish',
          studentName: _loggedInName(),
          imageBase64: imageBase64,
          imageMime: imageMime,
          visionHint: visionHint,
        ),
      ),
    );
    _refreshHistory();
  }

  Future<void> _refreshHistory() async {
    try {
      final convs = await _repo.fetchConversations();
      if (!mounted) return;
      setState(() => _conversations = convs);
    } catch (_) {}
  }

  Future<void> _submitDoubt([String? preset]) async {
    final q = (preset ?? _doubtCtrl.text).trim();
    final imgFile = _selectedImage;
    final imgMime = _selectedImageMime;
    if (q.isEmpty && imgFile == null) return;

    final matchedVisionHint =
        (preset == null && _lastVisionText != null && q == _lastVisionText && (_lastVisionHint ?? '').isNotEmpty)
            ? _lastVisionHint
            : null;

    String? imgB64;
    if (imgFile != null && await imgFile.exists()) {
      final bytes = await imgFile.readAsBytes();
      imgB64 = base64Encode(bytes);
    }

    if (preset == null) _doubtCtrl.clear();
    setState(() {
      _selectedImage = null;
      _selectedImageMime = null;
      _lastVisionText = null;
      _lastVisionHint = null;
      _statusHint = null;
    });

    await _launchSessionPlayer(
      topic: q.isNotEmpty ? q : 'Photo Doubt Solution',
      question: q,
      mode: 'doubt',
      imageBase64: imgB64,
      imageMime: imgMime,
      visionHint: matchedVisionHint,
    );
  }

  String _formatExtractedOcrText(RecognizedText recognized) {
    final lines = <TextLine>[];
    for (final block in recognized.blocks) {
      for (final line in block.lines) {
        final txt = line.text.trim();
        if (txt.isEmpty) continue;
        // Skip common app header/watermark artifacts like PW badge
        if (RegExp(r'^(?:PW|P\s*W|Question\s*\d*)$', caseSensitive: false).hasMatch(txt)) {
          continue;
        }
        lines.add(line);
      }
    }

    if (lines.isEmpty) {
      return recognized.text
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .join('\n')
          .trim();
    }

    // Compute dynamic row merge tolerance from median text height
    final heights = lines.map((l) => l.boundingBox.height.abs()).where((h) => h > 0).toList()..sort();
    final medianH = heights.isEmpty ? 28.0 : heights[heights.length ~/ 2];
    final rowTolerance = (medianH * 0.48).clamp(10.0, 28.0);

    // Sort top-to-bottom, grouping horizontal same-row lines left-to-right
    lines.sort((a, b) {
      final dy = (a.boundingBox.top - b.boundingBox.top).abs();
      if (dy <= rowTolerance) {
        return a.boundingBox.left.compareTo(b.boundingBox.left);
      }
      return a.boundingBox.top.compareTo(b.boundingBox.top);
    });

    final rows = <List<TextLine>>[];
    for (final line in lines) {
      if (rows.isEmpty) {
        rows.add([line]);
      } else {
        final prevTop = rows.last.first.boundingBox.top;
        if ((line.boundingBox.top - prevTop).abs() <= rowTolerance) {
          rows.last.add(line);
        } else {
          rows.add([line]);
        }
      }
    }

    final formattedRows = <String>[];
    for (final row in rows) {
      row.sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));
      // Separate clearly separated horizontal columns (e.g. 2-column MCQ options)
      final rowParts = <String>[];
      for (var i = 0; i < row.length; i++) {
        final t = row[i].text.trim();
        if (t.isEmpty) continue;
        if (i > 0) {
          final gap = row[i].boundingBox.left - row[i - 1].boundingBox.right;
          if (gap > medianH * 3.5 && RegExp(r'^(\(?[A-Da-d1-4]\)|[A-Da-d]\b|[I]{1,3}\b)').hasMatch(t)) {
            rowParts.add('\n$t');
            continue;
          }
        }
        rowParts.add(t);
      }
      final joined = rowParts.join(' ').replaceAll(' \n', '\n').trim();
      if (joined.isNotEmpty) formattedRows.add(joined);
    }

    var out = formattedRows.join('\n');
    // Put inline MCQ options onto clean lines when merged
    out = out.replaceAllMapped(
      RegExp(r'\s+(?=(\([A-Da-d1-4]\)|[A-Da-d]\))\s+)'),
      (_) => '\n',
    );
    return out.trim();
  }

  String _mimeFromPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 90,
        maxWidth: 1600,
      );
      if (picked == null || !mounted) return;

      setState(() {
        _extractingPhotoText = true;
        _selectedImage = null;
        _selectedImageMime = null;
        _error = null;
        _statusHint = 'Photo se question extract ho raha hai...';
      });

      final bytes = await picked.readAsBytes();
      final imgB64 = base64Encode(bytes);
      final imgMime = _mimeFromPath(picked.path);

      String ocrText = '';
      final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
      try {
        final recognized = await recognizer.processImage(InputImage.fromFilePath(picked.path));
        ocrText = _formatExtractedOcrText(recognized);
      } catch (_) {
      } finally {
        await recognizer.close();
      }

      String finalExtracted = '';
      String extractMethod = 'ocr';
      String visionHint = '';
      try {
        final res = await _repo.extractImageQuestion(
          imageBase64: imgB64,
          imageMime: imgMime,
          ocrHint: ocrText,
        );
        finalExtracted = res.text;
        extractMethod = res.method;
        visionHint = res.visualSolution;
      } on NaAiImageExtractException catch (e) {
        if (!mounted) return;
        setState(() {
          _extractingPhotoText = false;
          _selectedImage = null;
          _selectedImageMime = null;
          _lastVisionText = null;
          _lastVisionHint = null;
          _statusHint = null;
          _error = e.message;
        });
        return;
      } on TimeoutException {
        if (!mounted) return;
        setState(() {
          _extractingPhotoText = false;
          _selectedImage = null;
          _selectedImageMime = null;
          _lastVisionText = null;
          _lastVisionHint = null;
          _statusHint = null;
          _error = 'Server timeout ho gaya photo extract karte samay. Network check karke dubara upload karein.';
        });
        return;
      } catch (e) {
        // Offline / socket fallback ONLY for clean non-diagram prose OCR
        final hasStructureCue = RegExp(
          r'\b(COOH|NO2|O2N|isomer|acidic strength|contributing structure|following compound|III|II)\b',
          caseSensitive: false,
        ).hasMatch(ocrText);
        final wordCount = RegExp(r'[a-zA-Z]{3,}').allMatches(ocrText).length;
        if (!hasStructureCue && ocrText.length >= 16 && wordCount >= 5) {
          finalExtracted = ocrText;
          extractMethod = 'ocr_offline';
        } else {
          if (!mounted) return;
          setState(() {
            _extractingPhotoText = false;
            _selectedImage = null;
            _selectedImageMime = null;
            _lastVisionText = null;
            _lastVisionHint = null;
            _statusHint = null;
            _error = 'Photo extract fail hua: ${e.toString().replaceFirst('Exception: ', '')}';
          });
          return;
        }
      }

      if (!mounted) return;
      if (finalExtracted.length >= 6) {
        final existing = _doubtCtrl.text.trim();
        final nextText = existing.isEmpty ? finalExtracted : '$existing\n$finalExtracted';
        _doubtCtrl.text = nextText;
        _doubtCtrl.selection = TextSelection.fromPosition(TextPosition(offset: _doubtCtrl.text.length));
        setState(() {
          _extractingPhotoText = false;
          _selectedImage = null;
          _selectedImageMime = null;
          _lastVisionText = nextText.trim();
          _lastVisionHint = visionHint;
          _error = null;
          _statusHint = extractMethod == 'vision'
              ? 'Vision AI se question & structure extract ho gaya! Review karke Send karein.'
              : 'Photo ka question text format ho gaya! Ek baar check karke Send karein.';
        });
      } else {
        setState(() {
          _extractingPhotoText = false;
          _selectedImage = null;
          _selectedImageMime = null;
          _lastVisionText = null;
          _lastVisionHint = null;
          _statusHint = null;
          _error = 'Photo mein readable text nahi mila ya structure Vision AI ke bina read nahi ho sakta.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _extractingPhotoText = false;
          _statusHint = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not pick image: $e')),
        );
      }
    }
  }

  Future<void> _pickAudioFile() async {
    if (_transcribing) return;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['mp3', 'm4a', 'wav', 'ogg', 'aac', 'webm'],
      );
      final path = result?.files.single.path;
      if (path == null || path.isEmpty || !mounted) return;
      setState(() {
        _transcribing = true;
        _error = null;
        _statusHint = 'Converting audio to question text...';
      });
      final text = await _repo.transcribeAudio(path);
      if (!mounted) return;
      if (text.isNotEmpty) {
        final existing = _doubtCtrl.text.trim();
        _doubtCtrl.text = existing.isEmpty ? text : '$existing $text';
        _doubtCtrl.selection = TextSelection.fromPosition(TextPosition(offset: _doubtCtrl.text.length));
        setState(() {
          _transcribing = false;
          _statusHint = 'Audio converted to text. Review & tap Send!';
        });
      } else {
        setState(() {
          _transcribing = false;
          _statusHint = null;
          _error = 'Could not detect speech in audio file.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _transcribing = false;
        _statusHint = null;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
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

    if (_recording && _listeningNativeSpeech) {
      await _speech.stop();
      if (!mounted) return;
      setState(() {
        _recording = false;
        _listeningNativeSpeech = false;
        _statusHint = _doubtCtrl.text.trim().isNotEmpty ? 'Voice converted to text. Tap Send!' : null;
      });
      if (_activeTab == 1 && _sessionSearchCtrl.text.trim().isNotEmpty) {
        _onSearchSessionsChanged(_sessionSearchCtrl.text.trim());
      }
      return;
    }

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
            final existing = _doubtCtrl.text.trim();
            _doubtCtrl.text = existing.isEmpty ? text : '$existing $text';
            _doubtCtrl.selection = TextSelection.fromPosition(TextPosition(offset: _doubtCtrl.text.length));
            setState(() => _statusHint = 'Voice converted to text. Review & tap Send!');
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

    // Try fast on-device SpeechToText first (no server/Groq dependency)
    try {
      final avail = await _speech.initialize(
        onStatus: (status) {
          if ((status == 'done' || status == 'notListening') && mounted && _listeningNativeSpeech) {
            setState(() {
              _recording = false;
              _listeningNativeSpeech = false;
            });
          }
        },
        onError: (_) {
          if (mounted && _listeningNativeSpeech) {
            setState(() {
              _recording = false;
              _listeningNativeSpeech = false;
            });
          }
        },
      );
      if (avail) {
        if (!mounted) return;
        setState(() {
          _recording = true;
          _listeningNativeSpeech = true;
          _error = null;
          _statusHint = 'Listening... Speak your question clearly';
        });
        await _speech.listen(
          localeId: 'en_IN',
          listenFor: const Duration(seconds: 45),
          pauseFor: const Duration(seconds: 4),
          onResult: (res) {
            if (!mounted) return;
            final words = res.recognizedWords.trim();
            if (words.isEmpty) return;
            if (_activeTab == 0) {
              _doubtCtrl.text = words;
              _doubtCtrl.selection = TextSelection.fromPosition(TextPosition(offset: words.length));
              setState(() {});
            } else {
              _sessionSearchCtrl.text = words;
              _onSearchSessionsChanged(words);
            }
          },
        );
        return;
      }
    } catch (_) {}

    // Fallback to mic recording + backend Whisper transcription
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
    final filePath = '${dir.path}/na_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 16000),
      path: filePath,
    );
    if (mounted) {
      setState(() {
        _recording = true;
        _listeningNativeSpeech = false;
        _error = null;
      });
    }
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
              language: 'hinglish',
            ),
          ),
        );
        return;
      }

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
                  'Recent NA Sessions & Doubts',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const Divider(),
                Expanded(
                  child: _conversations.isEmpty
                      ? const Center(child: Text('No saved sessions yet.'))
                      : ListView.builder(
                          controller: sc,
                          itemCount: _conversations.length,
                          itemBuilder: (_, i) {
                            final c = _conversations[i];
                            return ListTile(
                              leading: ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: Image.asset('assets/logo_app.jpeg', width: 26, height: 26, fit: BoxFit.cover),
                              ),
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
    final user = context.watch<AuthBloc>().state.user;
    final greet = _timeGreetingAndWish(user?.fullName ?? '');
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bgColors = isDark
        ? const [Color(0xFF0F1117), Color(0xFF151922), Color(0xFF1B1715)]
        : const [Color(0xFFFFEFE2), Color(0xFFFFFBF8), Color(0xFFFDF8FF)];
    final cardBg = isDark ? const Color(0xFF171A22) : Colors.white;
    final cardBorder = isDark ? const Color(0xFF2F3544) : const Color(0xFFF3E8DF);
    final titleCol = isDark ? Colors.white : const Color(0xFF111827);
    final mutedCol = isDark ? const Color(0xFFB2BAC7) : const Color(0xFF4B5563);

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: bgColors,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Top Action Bar
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'History',
                      icon: Icon(Icons.menu_rounded, color: titleCol),
                      onPressed: _showHistorySheet,
                    ),
                    if (Navigator.of(context).canPop())
                      IconButton(
                        tooltip: 'Back to App',
                        icon: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: titleCol),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1F2430) : Colors.white.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: isDark ? const Color(0x88FF5A00) : const Color(0xFFFDBA74),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.record_voice_over_rounded, size: 15, color: Color(0xFFFF5A00)),
                          const SizedBox(width: 6),
                          Text(
                            'Hinglish',
                            style: TextStyle(
                              color: isDark ? const Color(0xFFFFA66B) : const Color(0xFFD97706),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Official NA Logo + NA Title ONLY (no "NA AI")
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 16),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFFF5A00).withValues(alpha: 0.25),
                                blurRadius: 14,
                                offset: const Offset(0, 5),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.asset(
                              'assets/logo_app.jpeg',
                              width: 48,
                              height: 48,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        ShaderMask(
                          shaderCallback: (bounds) => const LinearGradient(
                            colors: [Color(0xFFFF7A00), Color(0xFFE04800)],
                          ).createShader(bounds),
                          child: const Text(
                            'NA',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 34,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        children: [
                          Text(
                            greet.greeting,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: titleCol,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            greet.wish,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: mutedCol,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // 2 Tabs ONLY: Doubt | Session
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: cardBorder),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      _buildTab(0, 'Doubt', isDark),
                      _buildTab(1, 'Session', isDark),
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
                      color: Colors.red.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                  ),
                ),

              // Active Tab Content
              Expanded(
                child: _loadingInit
                    ? const Center(child: CircularProgressIndicator(color: Color(0xFFFF5A00)))
                    : IndexedStack(
                        index: _activeTab,
                        children: [
                          _buildDoubtTab(isDark),
                          _buildSessionTab(isDark),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTab(int index, String label, bool isDark) {
    final selected = _activeTab == index;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _activeTab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: selected
                ? (isDark ? const Color(0x33FF5A00) : const Color(0xFFFFF1E6))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: selected
                  ? (isDark ? const Color(0xFFFF8A3D) : const Color(0xFFFF5A00))
                  : (isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280)),
              fontSize: 14,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  // ==================== TAB 1: DOUBT ====================
  Widget _buildDoubtTab(bool isDark) {
    const quickDoubts = [
      'Two trains moving in opposite directions at 54 km/h and 36 km/h cross each other. Find relative speed.',
      'Why does C4 pathway prevent photorespiration in tropical plants?',
      'Which of the following organisms do not reproduce? (a) Mules (b) Worker bees (c) Infertile human couples (d) All of these',
      'Explain SN1 vs SN2 reaction mechanism with stereochemistry.',
    ];

    final cardBg = isDark ? const Color(0xFF171A22) : Colors.white;
    final cardBorder = isDark ? const Color(0xFF2F3544) : const Color(0xFFF3E8DF);
    final textCol = isDark ? Colors.white : const Color(0xFF111827);
    final hintCol = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF9CA3AF);
    final canSubmitDoubt = _doubtCtrl.text.trim().isNotEmpty || _selectedImage != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: cardBorder),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                if (_recording || _transcribing || _extractingPhotoText || _statusHint != null)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: (_recording ? Colors.red : const Color(0xFFFF5A00)).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _recording ? Icons.graphic_eq_rounded : Icons.text_snippet_outlined,
                          color: _recording ? Colors.redAccent : const Color(0xFFFF7A2F),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _recording
                                ? 'Listening... Tap Stop when done'
                                : _extractingPhotoText
                                    ? 'Converting photo to question text...'
                                    : _transcribing
                                        ? 'Converting audio to question text...'
                                        : (_statusHint ?? ''),
                            style: TextStyle(
                              color: _recording ? Colors.redAccent : const Color(0xFFFF7A2F),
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
                      color: isDark ? const Color(0xFF232836) : const Color(0xFFFFF7ED),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: isDark ? const Color(0x88FF5A00) : const Color(0xFFFDBA74)),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.file(_selectedImage!, width: 48, height: 48, fit: BoxFit.cover),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Question photo attached',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: isDark ? const Color(0xFFFFA66B) : const Color(0xFF9A3412),
                            ),
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.close_rounded, size: 18, color: textCol),
                          onPressed: () => setState(() {
                            _selectedImage = null;
                            _selectedImageMime = null;
                          }),
                        ),
                      ],
                    ),
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _doubtCtrl,
                        minLines: 2,
                        maxLines: 7,
                        textInputAction: TextInputAction.newline,
                        onChanged: (_) => setState(() {}),
                        style: TextStyle(color: textCol, fontSize: 14),
                        decoration: InputDecoration(
                          filled: false,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                          hintText: 'Ask any Physics, Chemistry or Biology doubt...\n(Type, upload question photo, or speak)',
                          hintStyle: TextStyle(color: hintCol, fontSize: 13.5),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: canSubmitDoubt ? () => _submitDoubt() : null,
                      child: Container(
                        width: 38,
                        height: 38,
                        margin: const EdgeInsets.only(bottom: 4),
                        decoration: BoxDecoration(
                          color: canSubmitDoubt
                              ? const Color(0xFFFF5A00)
                              : (isDark ? const Color(0xFF2B3140) : const Color(0xFFE5E7EB)),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          color: canSubmitDoubt
                              ? Colors.white
                              : (isDark ? const Color(0xFF6B7280) : Colors.white),
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _showImagePickerSheet,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: isDark ? const Color(0xFFFF8A3D) : const Color(0xFFFF5A00),
                        side: BorderSide(color: isDark ? const Color(0x88FF5A00) : const Color(0xFFFDBA74)),
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: const Icon(Icons.camera_alt_outlined, size: 17),
                      label: const Text('Photo', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                    OutlinedButton.icon(
                      onPressed: _pickAudioFile,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: isDark ? const Color(0xFFFF8A3D) : const Color(0xFFFF5A00),
                        side: BorderSide(color: isDark ? const Color(0x88FF5A00) : const Color(0xFFFDBA74)),
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: const Icon(Icons.audio_file_outlined, size: 17),
                      label: const Text('Audio', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                    OutlinedButton.icon(
                      onPressed: _toggleVoiceRecording,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _recording
                            ? Colors.redAccent
                            : (isDark ? const Color(0xFFFF8A3D) : const Color(0xFFFF5A00)),
                        side: BorderSide(
                          color: _recording
                              ? Colors.redAccent
                              : (isDark ? const Color(0x88FF5A00) : const Color(0xFFFDBA74)),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: Icon(_recording ? Icons.stop_rounded : Icons.mic_none_rounded, size: 17),
                      label: Text(_recording ? 'Stop' : 'Speak', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                    FilledButton.icon(
                      onPressed: canSubmitDoubt ? () => _submitDoubt() : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFFF5A00),
                        disabledBackgroundColor: isDark ? const Color(0xFF2B3140) : const Color(0xFFE5E7EB),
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
          Text(
            'Try asking a live doubt:',
            style: TextStyle(
              color: isDark ? const Color(0xFFE5E7EB) : const Color(0xFF374151),
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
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
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: cardBorder),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.bolt_rounded, color: Color(0xFFFF5A00), size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          q,
                          style: TextStyle(
                            color: isDark ? const Color(0xFFF3F4F6) : const Color(0xFF1F2937),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(Icons.arrow_forward_ios_rounded, size: 13, color: isDark ? const Color(0xFF6B7280) : const Color(0xFF9CA3AF)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ==================== TAB 2: SESSION ====================
  Widget _buildSessionTab(bool isDark) {
    final query = _sessionSearchCtrl.text.trim();
    final cardBg = isDark ? const Color(0xFF171A22) : Colors.white;
    final cardBorder = isDark ? const Color(0xFF2F3544) : const Color(0xFFF3E8DF);
    final textCol = isDark ? Colors.white : const Color(0xFF111827);
    final subCol = isDark ? const Color(0xFFB2BAC7) : const Color(0xFF6B7280);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: cardBorder),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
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
                    onChanged: (val) {
                      setState(() {});
                      _onSearchSessionsChanged(val);
                    },
                    onSubmitted: (val) {
                      if (val.trim().isNotEmpty) {
                        _launchSessionPlayer(topic: val.trim(), mode: 'session');
                      }
                    },
                    style: TextStyle(color: textCol, fontSize: 14),
                    decoration: const InputDecoration(
                      filled: false,
                      contentPadding: EdgeInsets.symmetric(vertical: 10),
                      hintText: 'Search topic (e.g. Relative motion)',
                      hintStyle: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13.5),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(
                    _recording ? Icons.stop_circle_rounded : Icons.mic_none_rounded,
                    color: _recording ? Colors.redAccent : subCol,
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
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: query.isNotEmpty
                          ? const Color(0xFFFF5A00)
                          : (isDark ? const Color(0xFF2B3140) : const Color(0xFFE5E7EB)),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      color: query.isNotEmpty
                          ? Colors.white
                          : (isDark ? const Color(0xFF6B7280) : Colors.white),
                      size: 18,
                    ),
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
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cardBorder),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.03),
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
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.asset('assets/logo_app.jpeg', width: 32, height: 32, fit: BoxFit.cover),
                          ),
                          title: Text(
                            'Teach "$query"',
                            style: TextStyle(
                              color: isDark ? const Color(0xFFFF8A3D) : const Color(0xFFFF5A00),
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(
                            'Start interactive blackboard lesson',
                            style: TextStyle(fontSize: 11.5, color: subCol),
                          ),
                          trailing: Icon(
                            Icons.play_arrow_rounded,
                            color: isDark ? const Color(0xFFFF8A3D) : const Color(0xFFFF5A00),
                          ),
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
                                        style: TextStyle(
                                          color: textCol,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        s.subject,
                                        style: TextStyle(
                                          color: subCol,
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
                                    color: isDark ? const Color(0x28FF5A00) : const Color(0xFFFFF1E6),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: isDark ? const Color(0x66FF5A00) : const Color(0xFFFED7AA),
                                    ),
                                  ),
                                  child: Text(
                                    s.tag,
                                    style: TextStyle(
                                      color: isDark ? const Color(0xFFFFA66B) : const Color(0xFF9A3412),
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
}
