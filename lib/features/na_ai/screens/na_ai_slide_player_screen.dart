import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:video_player/video_player.dart';

import '../models/na_ai_models.dart';
import '../services/na_ai_repository.dart';
import '../services/scientific_speech_normalizer.dart';
import '../widgets/na_ai_pen_overlay.dart';
import '../widgets/na_ai_slide_diagram.dart';

class NaAiSlidePlayerScreen extends StatefulWidget {
  const NaAiSlidePlayerScreen({
    super.key,
    this.initialDeck,
    this.conversationId,
    this.sessionId,
    this.courseId = '',
    this.subjectSlug = '',
    this.topic = '',
    this.question = '',
    this.subject = '',
    this.chapter = '',
    this.mode = 'session',
    this.language = 'hinglish',
    this.studentName = '',
    this.imageBase64,
    this.imageMime,
    this.visionHint,
  });

  final NaAiSlideDeck? initialDeck;
  final int? conversationId;
  final String? sessionId;
  final String courseId;
  final String subjectSlug;
  final String topic;
  final String question;
  final String subject;
  final String chapter;
  final String mode;
  final String language;
  final String studentName;
  final String? imageBase64;
  final String? imageMime;
  final String? visionHint;

  @override
  State<NaAiSlidePlayerScreen> createState() => _NaAiSlidePlayerScreenState();
}

class _NaAiSlidePlayerScreenState extends State<NaAiSlidePlayerScreen> {
  final _repo = NaAiRepository();
  final _ttsFallback = FlutterTts();
  final _recorder = AudioRecorder();
  final _doubtCtrl = TextEditingController();

  NaAiSlideDeck? _deck;
  NaAiSlide? _clarificationSlide;
  int _slideIndex = 0;
  bool _loading = true;
  bool _clarifying = false;
  String? _error;

  bool _isPlaying = false;
  bool _voiceMuted = false;
  double _audioProgress = 0.0;
  double _ttsProgressTarget = 0.0;
  double _playbackSpeed = 1.0;
  bool _backendTtsDisabled = false;
  int _backendTtsMisses = 0;
  int _activeSpokenLen = 1;
  bool _ttsSpeaking = false;
  late final Future<void> _ttsInitFuture;
  String _selectedTtsLocale = 'en-IN';
  Map<String, String>? _selectedTtsVoice;
  bool _showCheckIn = false;
  bool _showDoubtBox = false;
  bool _recordingDoubt = false;
  bool _showControls = false;

  VideoPlayerController? _audioCtrl;
  Timer? _progressTimer;
  Timer? _fallbackTimer;
  int _playGen = 0;

  final Map<String, File> _audioFileCache = {};
  final Map<String, Future<File?>> _audioPrefetchFutures = {};

  final GlobalKey _canvasKey = GlobalKey();
  final Map<String, GlobalKey> _targetKeys = {
    'title': GlobalKey(),
    'hook': GlobalKey(),
    'diagram': GlobalKey(),
    'diagram_center': GlobalKey(),
    'equation': GlobalKey(),
    'point_0': GlobalKey(),
    'point_1': GlobalKey(),
    'point_2': GlobalKey(),
    'point_3': GlobalKey(),
  };
  Map<String, Rect> _targetRects = {};

  @override
  void initState() {
    super.initState();
    _enterLandscape();
    _ttsInitFuture = _initFallbackTts();
    if (widget.initialDeck != null && widget.initialDeck!.slides.isNotEmpty) {
      _deck = widget.initialDeck;
      _loading = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _measureTargets();
        _playSlide(0);
      });
    } else {
      _loadDeck();
    }
  }

  Future<void> _enterLandscape() async {
    try {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } catch (_) {}
  }

  Future<void> _restorePortrait() async {
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    } catch (_) {}
  }

  double _ttsRateForSpeed(double speed) {
    if (speed >= 1.25) return 0.62;
    if (speed >= 1.10) return 0.56;
    return 0.50;
  }

  Future<void> _initFallbackTts() async {
    try {
      await _ttsFallback.setLanguage('en-IN');
      await _ttsFallback.setSpeechRate(_ttsRateForSpeed(_playbackSpeed));
      await _ttsFallback.setPitch(1.0);
      await _ttsFallback.setVolume(1.0);

      final voices = await _ttsFallback.getVoices;
      if (voices is List) {
        Map<String, String>? bestVoice;
        int bestScore = -1;
        for (final v in voices) {
          if (v is Map) {
            final name = (v['name'] ?? '').toString().toLowerCase();
            final locale = (v['locale'] ?? '').toString().toLowerCase();
            final isEnIn = locale == 'en-in' || locale == 'en_in';
            final isHiIn = locale == 'hi-in' || locale == 'hi_in';
            if (!isEnIn && !isHiIn && !name.contains('india')) {
              continue;
            }
            int sc = 1;
            // For Hinglish script, hi-IN reads Hindi words naturally while keeping Indian English accent on science terms
            if (isHiIn) sc += 12;
            if (isEnIn) sc += 7;
            // Prefer reliable on-device local Indian voice over flaky network voice that drops back to en-US
            if (!name.contains('network')) {
              sc += 6;
            } else {
              sc += 2;
            }
            if (name.contains('hia') || name.contains('hid') || name.contains('ene') || name.contains('end') || name.contains('female')) {
              sc += 3;
            }
            if (sc > bestScore) {
              bestScore = sc;
              bestVoice = {
                'name': (v['name'] ?? '').toString(),
                'locale': (v['locale'] ?? '').toString(),
              };
            }
          }
        }
        if (bestVoice != null) {
          _selectedTtsVoice = bestVoice;
          if ((bestVoice['locale'] ?? '').isNotEmpty) {
            _selectedTtsLocale = bestVoice['locale']!;
          }
          await _ttsFallback.setLanguage(_selectedTtsLocale);
          await _ttsFallback.setVoice(bestVoice);
        }
      }

      _ttsFallback.setStartHandler(() {
        if (!mounted) return;
        setState(() {
          _ttsSpeaking = true;
        });
      });

      _ttsFallback.setProgressHandler((String text, int start, int end, String word) {
        if (!mounted || !_ttsSpeaking) return;
        final len = text.isNotEmpty ? text.length : _activeSpokenLen;
        if (len <= 0) return;
        final frac = (end / len).clamp(0.0, 0.99);
        if (frac > _ttsProgressTarget) {
          _ttsProgressTarget = frac;
        }
      });

      _ttsFallback.setCompletionHandler(() {
        final gen = _playGen;
        final slide = _currentSlide;
        if (!mounted || !_ttsSpeaking || slide == null) return;
        _ttsSpeaking = false;
        _fallbackTimer?.cancel();
        _onSlideNarrationComplete(gen, slide);
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _playGen++;
    _progressTimer?.cancel();
    _fallbackTimer?.cancel();
    _audioCtrl?.dispose();
    _ttsFallback.stop();
    _recorder.dispose();
    _doubtCtrl.dispose();
    _restorePortrait();
    super.dispose();
  }

  Future<void> _loadDeck() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _repo.createInteractiveSession(
        topic: widget.topic,
        question: widget.question,
        subject: widget.subject,
        chapter: widget.chapter,
        mode: widget.mode,
        language: 'hinglish',
        studentName: widget.studentName,
        localHour: DateTime.now().hour,
        conversationId: widget.conversationId,
        imageBase64: widget.imageBase64,
        imageMime: widget.imageMime,
        visionHint: widget.visionHint,
      );
      if (!mounted) return;
      setState(() {
        _deck = res.deck;
        _loading = false;
        _slideIndex = 0;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _measureTargets();
        _playSlide(0);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  NaAiSlide? get _currentSlide {
    if (_clarificationSlide != null) return _clarificationSlide;
    if (_deck == null || _deck!.slides.isEmpty) return null;
    return _deck!.slides[_slideIndex.clamp(0, _deck!.slides.length - 1)];
  }

  void _measureTargets() {
    final canvasBox = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (canvasBox == null || !canvasBox.hasSize) return;
    final rects = <String, Rect>{};
    for (final entry in _targetKeys.entries) {
      final box = entry.value.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) {
        final topLeft = box.localToGlobal(Offset.zero, ancestor: canvasBox);
        rects[entry.key] = topLeft & box.size;
      }
    }
    if (mounted) {
      setState(() => _targetRects = rects);
    }
  }

  Future<File?> _getOrFetchAudioFile(String cacheKey, String text) {
    if (_backendTtsDisabled) return Future.value(null);
    if (_audioFileCache.containsKey(cacheKey)) {
      return Future.value(_audioFileCache[cacheKey]);
    }
    if (_audioPrefetchFutures.containsKey(cacheKey)) {
      return _audioPrefetchFutures[cacheKey]!;
    }
    final fut = () async {
      try {
        final spoken = ScientificSpeechNormalizer.normalize(text);
        final bytes = await _repo.fetchTtsAudioBytes(spoken, voice: 'coral');
        if (bytes == null || bytes.isEmpty) {
          _backendTtsMisses++;
          if (_backendTtsMisses >= 3) {
            _backendTtsDisabled = true;
          }
          _audioPrefetchFutures.remove(cacheKey);
          return null;
        }
        _backendTtsMisses = 0;
        final isWav = bytes.length >= 4 &&
            bytes[0] == 0x52 &&
            bytes[1] == 0x49 &&
            bytes[2] == 0x46 &&
            bytes[3] == 0x46;
        final ext = isWav ? 'wav' : 'mp3';
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/na_slide_${cacheKey.hashCode}.$ext');
        await file.writeAsBytes(bytes, flush: true);
        _audioFileCache[cacheKey] = file;
        return file;
      } catch (_) {
        _audioPrefetchFutures.remove(cacheKey);
        return null;
      }
    }();
    _audioPrefetchFutures[cacheKey] = fut;
    return fut;
  }

  void _prefetchNextSlide(int nextIdx) {
    if (_backendTtsDisabled) return;
    if (_deck == null || nextIdx < 0 || nextIdx >= _deck!.slides.length) return;
    final nextSlide = _deck!.slides[nextIdx];
    if (nextSlide.narration.trim().isEmpty) return;
    _getOrFetchAudioFile('slide_$nextIdx', nextSlide.narration);
  }

  Future<void> _stopAudio() async {
    _ttsSpeaking = false;
    _progressTimer?.cancel();
    _fallbackTimer?.cancel();
    try {
      await _ttsFallback.stop();
    } catch (_) {}
    final oldCtrl = _audioCtrl;
    _audioCtrl = null;
    if (oldCtrl != null) {
      try {
        await oldCtrl.pause();
        await oldCtrl.dispose();
      } catch (_) {}
    }
  }

  Future<void> _playSlide(int index, {NaAiSlide? overrideSlide}) async {
    final gen = ++_playGen;
    await _stopAudio();
    if (!mounted || gen != _playGen) return;

    _targetRects = {};
    setState(() {
      if (overrideSlide == null) {
        _clarificationSlide = null;
        _slideIndex = index;
      } else {
        _clarificationSlide = overrideSlide;
      }
      _audioProgress = 0.0;
      _ttsProgressTarget = 0.0;
      _showCheckIn = false;
      _showDoubtBox = false;
      _isPlaying = true;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) => _measureTargets());
    await Future.delayed(const Duration(milliseconds: 60));
    if (!mounted || gen != _playGen) return;

    if (overrideSlide == null && widget.sessionId != null && _deck != null) {
      _repo.updateSessionProgress(
        sessionId: widget.sessionId!,
        courseId: widget.courseId,
        subjectSlug: widget.subjectSlug,
        chapterName: widget.chapter,
        topicTitle: _deck!.sessionTitle,
        lastSlide: index + 1,
        totalSlides: _deck!.slides.length,
        completed: index + 1 >= _deck!.slides.length,
      );
    }

    if (overrideSlide == null) {
      _prefetchNextSlide(index + 1);
    }

    final slide = _currentSlide;
    if (slide == null) return;

    final spokenText = ScientificSpeechNormalizer.normalize(slide.narration);
    if (_voiceMuted || spokenText.isEmpty) {
      _runSilentProgressTimer(gen, durationSeconds: 7, slide: slide);
      return;
    }

    if (!_backendTtsDisabled) {
      final cacheKey = overrideSlide != null ? 'clar_${DateTime.now().millisecondsSinceEpoch}' : 'slide_$index';
      final file = await _getOrFetchAudioFile(cacheKey, spokenText);
      if (!mounted || gen != _playGen) return;

      if (file != null && await file.exists()) {
        try {
          final ctrl = VideoPlayerController.file(file);
          await ctrl.initialize();
          if (!mounted || gen != _playGen) {
            await ctrl.dispose();
            return;
          }
          _audioCtrl = ctrl;
          await ctrl.setVolume(1.0);
          await ctrl.setPlaybackSpeed(_playbackSpeed);
          await ctrl.play();

          _progressTimer = Timer.periodic(const Duration(milliseconds: 30), (t) {
            if (!mounted || gen != _playGen || _audioCtrl == null) {
              t.cancel();
              return;
            }
            final val = _audioCtrl!.value;
            final totalMs = val.duration.inMilliseconds;
            final posMs = val.position.inMilliseconds;
            if (totalMs > 0) {
              final p = (posMs / totalMs).clamp(0.0, 1.0);
              setState(() => _audioProgress = p);
              if (!val.isPlaying && posMs >= totalMs - 60) {
                t.cancel();
                _onSlideNarrationComplete(gen, slide);
              }
            }
          });
          return;
        } catch (_) {}
      }
    }

    _runNativeTts(gen, slide, spokenText);
  }

  Future<void> _runNativeTts(int gen, NaAiSlide slide, String spokenText) async {
    _activeSpokenLen = spokenText.length.clamp(1, 100000);
    _ttsProgressTarget = 0.0;
    _ttsSpeaking = true;

    try {
      await _ttsInitFuture;
      await _ttsFallback.setLanguage(_selectedTtsLocale);
      if (_selectedTtsVoice != null) {
        await _ttsFallback.setVoice(_selectedTtsVoice!);
      }
      await _ttsFallback.setSpeechRate(_ttsRateForSpeed(_playbackSpeed));
      // Small settle delay after stop() so Android TTS never drops the opening words
      await Future.delayed(const Duration(milliseconds: 90));
      if (!mounted || gen != _playGen) return;
      await _ttsFallback.speak(spokenText);
    } catch (_) {
      _runSilentProgressTimer(gen, durationSeconds: 8, slide: slide);
      return;
    }

    // Smooth 30fps follower locked to real TTS word-progress callbacks (never races ahead of audio)
    final words = spokenText.split(RegExp(r'\s+')).length;
    final maxFailSafeMs = ((words / 1.4) * 1000).clamp(9000, 55000).round();
    final startedAt = DateTime.now();

    _fallbackTimer = Timer.periodic(const Duration(milliseconds: 35), (t) {
      if (!mounted || gen != _playGen) {
        t.cancel();
        return;
      }
      if (!_isPlaying) return;
      final elapsedMs = DateTime.now().difference(startedAt).inMilliseconds;
      if (elapsedMs > maxFailSafeMs) {
        t.cancel();
        _ttsSpeaking = false;
        _onSlideNarrationComplete(gen, slide);
        return;
      }
      // Glide smoothly up to the latest real TTS word boundary target (+ slight gentle motion between words)
      final nextVal = (_audioProgress + 0.025).clamp(0.0, (_ttsProgressTarget + 0.03).clamp(0.0, 0.98));
      if (nextVal > _audioProgress) {
        setState(() => _audioProgress = nextVal);
      }
    });
  }

  void _runSilentProgressTimer(int gen, {required double durationSeconds, required NaAiSlide slide}) {
    final start = DateTime.now();
    final totalMs = (durationSeconds * 1000).round();
    _fallbackTimer = Timer.periodic(const Duration(milliseconds: 40), (t) {
      if (!mounted || gen != _playGen) {
        t.cancel();
        return;
      }
      if (!_isPlaying) return;
      final elapsed = DateTime.now().difference(start).inMilliseconds;
      final p = (elapsed / totalMs).clamp(0.0, 1.0);
      setState(() => _audioProgress = p);
      if (p >= 1.0) {
        t.cancel();
        _onSlideNarrationComplete(gen, slide);
      }
    });
  }

  void _onSlideNarrationComplete(int gen, NaAiSlide slide) {
    if (!mounted || gen != _playGen) return;
    final isLastSlide =
        _clarificationSlide != null || _deck == null || _slideIndex >= _deck!.slides.length - 1;

    setState(() {
      _audioProgress = 1.0;
      _isPlaying = false;
      _showCheckIn = isLastSlide;
    });

    if (!isLastSlide && _deck != null && _slideIndex + 1 < _deck!.slides.length) {
      Future.delayed(const Duration(milliseconds: 700), () {
        if (mounted && gen == _playGen && !_showDoubtBox) {
          _playSlide(_slideIndex + 1);
        }
      });
    }
  }

  Future<void> _cycleSpeed() async {
    final next = _playbackSpeed < 1.1
        ? 1.15
        : _playbackSpeed < 1.25
            ? 1.30
            : 1.0;
    setState(() => _playbackSpeed = next);
    try {
      await _audioCtrl?.setPlaybackSpeed(next);
      await _ttsFallback.setSpeechRate(_ttsRateForSpeed(next));
    } catch (_) {}
  }

  Future<void> _togglePlayPause() async {
    if (_isPlaying) {
      _fallbackTimer?.cancel();
      _progressTimer?.cancel();
      setState(() => _isPlaying = false);
      try {
        await _audioCtrl?.pause();
        await _ttsFallback.stop();
        _ttsSpeaking = false;
      } catch (_) {}
    } else {
      if (_audioCtrl != null && _audioProgress < 0.98) {
        setState(() => _isPlaying = true);
        try {
          await _audioCtrl?.play();
          return;
        } catch (_) {}
      }
      _playSlide(_slideIndex, overrideSlide: _clarificationSlide);
    }
  }

  void _goNextSlide() {
    if (_clarificationSlide != null) {
      if (_deck != null && _slideIndex + 1 < _deck!.slides.length) {
        _playSlide(_slideIndex + 1);
      } else {
        setState(() => _clarificationSlide = null);
      }
      return;
    }
    if (_deck != null && _slideIndex + 1 < _deck!.slides.length) {
      _playSlide(_slideIndex + 1);
    } else {
      Navigator.of(context).pop();
    }
  }

  void _goPrevSlide() {
    if (_clarificationSlide != null) {
      _playSlide(_slideIndex);
      return;
    }
    if (_slideIndex > 0) {
      _playSlide(_slideIndex - 1);
    }
  }

  Future<void> _handleClarify({String doubt = ''}) async {
    final slide = _currentSlide;
    if (slide == null || _clarifying) return;
    await _stopAudio();
    setState(() {
      _clarifying = true;
      _showCheckIn = false;
      _showDoubtBox = false;
    });
    try {
      final clar = await _repo.clarifySlide(
        slideTitle: slide.title,
        slidePoints: slide.points.map((p) => p.text).toList(),
        userDoubt: doubt,
      );
      if (!mounted) return;
      setState(() => _clarifying = false);
      _playSlide(_slideIndex, overrideSlide: clar);
    } catch (e) {
      if (!mounted) return;
      setState(() => _clarifying = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not clarify: $e')),
      );
    }
  }

  Future<void> _toggleMicDoubt() async {
    if (_recordingDoubt) {
      final path = await _recorder.stop();
      setState(() => _recordingDoubt = false);
      if (path != null && path.isNotEmpty) {
        setState(() => _clarifying = true);
        try {
          final txt = await _repo.transcribeAudio(path);
          if (!mounted) return;
          setState(() => _clarifying = false);
          if (txt.isNotEmpty) {
            await _handleClarify(doubt: txt);
          }
        } catch (e) {
          if (mounted) setState(() => _clarifying = false);
        }
      }
      return;
    }
    final ok = await _recorder.hasPermission();
    if (!ok) return;
    await _stopAudio();
    final dir = await getTemporaryDirectory();
    final filePath = '${dir.path}/na_doubt_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 16000),
      path: filePath,
    );
    if (mounted) setState(() => _recordingDoubt = true);
  }

  @override
  Widget build(BuildContext context) {
    final slide = _currentSlide;
    final total = _deck?.slides.length ?? 1;
    final progressFrac = ((_slideIndex + 1) / total).clamp(0.05, 1.0);

    return Scaffold(
      backgroundColor: const Color(0xFF0E1014),
      body: SafeArea(
        // Wood-framed dark blackboard matching original NA blackboard aesthetic
        child: Container(
          width: double.infinity,
          height: double.infinity,
          padding: const EdgeInsets.all(7),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFD99B52),
                Color(0xFFB87333),
                Color(0xFFE6B373),
              ],
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              color: const Color(0xFF16191E),
              child: Stack(
                children: [
                  // Centered subtle NA logo watermark on the blackboard
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Center(
                        child: Opacity(
                          opacity: 0.06,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(28),
                                child: Image.asset(
                                  'assets/logo_icon.jpeg',
                                  width: 150,
                                  height: 150,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'NA',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 44,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 8,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Main Slide Content
                  if (!_loading && _error == null && slide != null)
                    GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () => setState(() => _showControls = !_showControls),
                      child: Column(
                        children: [
                          _buildTopHeader(slide, total, progressFrac),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(32, 6, 32, 16),
                              child: Stack(
                                key: _canvasKey,
                                clipBehavior: Clip.none,
                                children: [
                                  _buildSlideBody(slide),
                                  NaAiPenOverlay(
                                    annotations: slide.annotations,
                                    progress: _audioProgress,
                                    targetRects: _targetRects,
                                    darkBoard: true,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // Loading Overlay
                  if (_loading || _clarifying)
                    Container(
                      color: Colors.black.withValues(alpha: 0.58),
                      alignment: Alignment.center,
                      child: Container(
                        width: 310,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1F242D),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0x66FF5A00)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.4),
                              blurRadius: 24,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _clarifying ? 'Simplifying concept' : 'Loading lesson',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _clarifying
                                  ? 'Preparing a clearer Hinglish explanation...'
                                  : 'Getting your blackboard lesson ready...',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                            ),
                            const SizedBox(height: 16),
                            const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Color(0xFFFF5A00),
                                  ),
                                ),
                                SizedBox(width: 10),
                                Text(
                                  'Working on it',
                                  style: TextStyle(
                                    color: Color(0xFFFF7A2F),
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Error State
                  if (_error != null)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.error_outline_rounded, color: Color(0xFFFF5E5E), size: 42),
                            const SizedBox(height: 10),
                            Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white, fontSize: 14),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
                                  onPressed: () => Navigator.of(context).pop(),
                                  child: const Text('Back'),
                                ),
                                const SizedBox(width: 12),
                                FilledButton(
                                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFF5A00)),
                                  onPressed: _loadDeck,
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Interactive Thumbs Up / Thumbs Down Check-in Card (Indian English)
                  if (_showCheckIn && !_loading && !_clarifying)
                    Positioned(
                      bottom: 18,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                              margin: const EdgeInsets.only(bottom: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1F242D),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: const Color(0x88FF5A00)),
                              ),
                              child: Text(
                                slide?.checkIn.prompt ?? 'Did you understand this clearly?',
                                style: const TextStyle(
                                  color: Color(0xFFFFA66B),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1F242D),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: const Color(0xFFFF7A2F).withValues(alpha: 0.7), width: 1.4),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.4),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: _goNextSlide,
                                    child: const Padding(
                                      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                      child: Icon(Icons.thumb_up_alt_outlined, color: Color(0xFF34D399), size: 24),
                                    ),
                                  ),
                                  Container(width: 1, height: 22, color: Colors.white24),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () => setState(() {
                                      _showCheckIn = false;
                                      _showDoubtBox = true;
                                    }),
                                    child: const Padding(
                                      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                      child: Icon(Icons.thumb_down_alt_outlined, color: Color(0xFFFF5E5E), size: 24),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Quick Follow-up Doubt Bar
                  if (_showDoubtBox && !_loading && !_clarifying)
                    Positioned(
                      bottom: 14,
                      left: 60,
                      right: 60,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1F242D),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFFF5A00), width: 1.4),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.45),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            FilledButton.tonal(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0x33FF5A00),
                                foregroundColor: const Color(0xFFFFA66B),
                              ),
                              onPressed: () => _handleClarify(doubt: ''),
                              child: const Text('Explain Simpler', style: TextStyle(fontWeight: FontWeight.w700)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _doubtCtrl,
                                style: const TextStyle(color: Colors.white, fontSize: 13),
                                decoration: const InputDecoration(
                                  filled: false,
                                  hintText: 'Type or speak what confused you...',
                                  hintStyle: TextStyle(color: Colors.white54),
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  isDense: true,
                                ),
                                onSubmitted: (val) {
                                  final d = val.trim();
                                  _doubtCtrl.clear();
                                  if (d.isNotEmpty) _handleClarify(doubt: d);
                                },
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                _recordingDoubt ? Icons.stop_circle_rounded : Icons.mic_rounded,
                                color: _recordingDoubt ? Colors.red : const Color(0xFFFF7A2F),
                              ),
                              onPressed: _toggleMicDoubt,
                            ),
                            IconButton(
                              icon: const Icon(Icons.send_rounded, color: Color(0xFFFF7A2F)),
                              onPressed: () {
                                final d = _doubtCtrl.text.trim();
                                _doubtCtrl.clear();
                                _handleClarify(doubt: d);
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.close_rounded, color: Colors.white60),
                              onPressed: () {
                                setState(() => _showDoubtBox = false);
                                if (!_isPlaying && !_showCheckIn) {
                                  _playSlide(_slideIndex, overrideSlide: _clarificationSlide);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Tap-to-reveal Bottom Navigation Bar
                  if (_showControls && !_showCheckIn && !_showDoubtBox && !_loading)
                    Positioned(
                      bottom: 12,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.skip_previous_rounded, color: Colors.white),
                                onPressed: _slideIndex > 0 ? _goPrevSlide : null,
                              ),
                              IconButton(
                                icon: Icon(
                                  _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                  color: const Color(0xFFFF7A2F),
                                  size: 28,
                                ),
                                onPressed: _togglePlayPause,
                              ),
                              IconButton(
                                icon: const Icon(Icons.skip_next_rounded, color: Colors.white),
                                onPressed: _goNextSlide,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopHeader(NaAiSlide slide, int total, double progressFrac) {
    final subjectUpper = (_deck?.subject ?? 'NEET').toUpperCase().split('').join(' ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 14, 4),
      child: Column(
        children: [
          Row(
            children: [
              // Actual NA Logo + NA Label
              ClipRRect(
                borderRadius: BorderRadius.circular(7),
                child: Image.asset(
                  'assets/logo_app.jpeg',
                  width: 28,
                  height: 28,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'NA',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'N E E T  •  $subjectUpper',
                style: const TextStyle(
                  color: Color(0xFFFFA66B),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
              const Spacer(),
              Text(
                _clarificationSlide != null
                    ? 'Quick Clarification'
                    : 'Slide ${_slideIndex + 1} of $total',
                style: const TextStyle(
                  color: Color(0xFFFFA66B),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      margin: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _isPlaying ? const Color(0xFFEF4444) : Colors.white38,
                      ),
                    ),
                    InkWell(
                      onTap: _cycleSpeed,
                      borderRadius: BorderRadius.circular(999),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        child: Text(
                          '${_playbackSpeed.toStringAsFixed(_playbackSpeed == 1.0 ? 1 : 2)}x',
                          style: const TextStyle(
                            color: Color(0xFFFFA66B),
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () {
                        setState(() => _voiceMuted = !_voiceMuted);
                        if (_voiceMuted) _stopAudio();
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          _voiceMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: _togglePlayPause,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                          size: 17,
                          color: const Color(0xFFFF7A2F),
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => Navigator.of(context).pop(),
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(Icons.close_rounded, size: 17, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 38),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final fillW = constraints.maxWidth * progressFrac;
                return SizedBox(
                  height: 10,
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      Container(
                        height: 2,
                        width: constraints.maxWidth,
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 350),
                        height: 2.2,
                        width: fillW,
                        color: const Color(0xFFFF7A2F),
                      ),
                      AnimatedPositioned(
                        duration: const Duration(milliseconds: 350),
                        left: (fillW - 4).clamp(0.0, constraints.maxWidth - 8),
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFFFFA66B),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotebookSolvingView(List<NaAiSlidePoint> steps) {
    final total = steps.length.clamp(1, 20);
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF101520),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x55FF7A2F), width: 1.2),
      ),
      child: Stack(
        children: [
          // Notebook vertical red margin line
          Positioned(
            left: 34,
            top: 0,
            bottom: 0,
            child: Container(width: 1.2, color: const Color(0x55FF5E5E)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int i = 0; i < steps.length; i++) ...[
                  Builder(
                    builder: (context) {
                      final stepStart = (0.04 + (i * 0.72 / total)).clamp(0.0, 0.80);
                      final reveal = _audioProgress >= 0.90
                          ? 1.0
                          : ((_audioProgress - stepStart) / 0.14).clamp(0.0, 1.0);
                      final isWriting = reveal > 0.02 && reveal < 0.98 && _isPlaying;
                      final txt = steps[i].text;
                      final isAnswer = RegExp(
                        r'^(final\s*answer|answer|conclusion|therefore|option\s*\(?[a-d]\)?)',
                        caseSensitive: false,
                      ).hasMatch(txt.trim());

                      return AnimatedOpacity(
                        duration: const Duration(milliseconds: 160),
                        opacity: reveal <= 0.01 ? 0.10 : (0.35 + 0.65 * reveal).clamp(0.0, 1.0),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 7),
                          padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
                          decoration: BoxDecoration(
                            color: isAnswer && reveal > 0.6
                                ? const Color(0x1E10B981)
                                : isWriting
                                    ? const Color(0x1CFF7A2F)
                                    : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                            border: Border(
                              bottom: BorderSide(
                                color: Colors.white.withValues(alpha: 0.08),
                                width: 0.8,
                              ),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 22,
                                child: Text(
                                  '${i + 1}.',
                                  style: TextStyle(
                                    color: isAnswer ? const Color(0xFF34D399) : const Color(0xFFFFA66B),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: ClipRect(
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    widthFactor: reveal.clamp(0.02, 1.0),
                                    child: Text(
                                      txt,
                                      key: i < 4 ? _targetKeys['point_$i'] : null,
                                      style: TextStyle(
                                        color: isAnswer ? const Color(0xFF6EE7B7) : Colors.white,
                                        fontSize: steps.length >= 4 ? 13.5 : 14.5,
                                        fontWeight: isAnswer ? FontWeight.w800 : FontWeight.w500,
                                        height: 1.38,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              if (isWriting)
                                Container(
                                  width: 7,
                                  height: 7,
                                  margin: const EdgeInsets.only(top: 6, left: 6),
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Color(0xFFFFA66B),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSlideBody(NaAiSlide slide) {
    final hasDiagram = slide.diagram != null;
    final displayPoints = (slide.points.isEmpty &&
            slide.layout != 'hero_hook' &&
            slide.equation.isEmpty &&
            slide.diagram == null &&
            slide.narration.trim().isNotEmpty)
        ? slide.narration
            .split(RegExp(r'(?<=[.!?])\s+'))
            .map((e) => e.trim())
            .where((e) => e.length >= 10)
            .take(4)
            .map((e) => NaAiSlidePoint(text: e))
            .toList()
        : slide.points;

    if (slide.layout == 'hero_hook') {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsets.only(right: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (slide.breadcrumb.isNotEmpty)
                    Text(
                      slide.breadcrumb,
                      style: const TextStyle(
                        color: Color(0xFFFFA66B),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  const SizedBox(height: 10),
                  Text(
                    slide.title,
                    key: _targetKeys['title'],
                    style: const TextStyle(
                      color: Color(0xFFFF7A2F),
                      fontSize: 30,
                      fontWeight: FontWeight.w600,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (slide.hookQuestion.isNotEmpty)
                    Text(
                      slide.hookQuestion,
                      key: _targetKeys['hook'],
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        fontStyle: FontStyle.italic,
                        height: 1.45,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (hasDiagram)
            Expanded(
              flex: 5,
              child: LayoutBuilder(
                builder: (context, constraints) => Align(
                  alignment: Alignment.center,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: constraints.maxWidth,
                      child: Container(
                        key: _targetKeys['diagram'],
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            NaAiSlideDiagram(diagram: slide.diagram!, darkBoard: true),
                            SizedBox(key: _targetKeys['diagram_center'], width: 32, height: 32),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: hasDiagram ? 6 : 10,
          child: SingleChildScrollView(
            padding: EdgeInsets.only(right: hasDiagram ? 20 : 140, bottom: 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  slide.title,
                  key: _targetKeys['title'],
                  style: const TextStyle(
                    color: Color(0xFFFF7A2F),
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                if (slide.hookQuestion.isNotEmpty) ...[
                  Text(
                    slide.hookQuestion,
                    key: _targetKeys['hook'],
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                if ((slide.layout == 'mcq_solve' ||
                        slide.layout == 'worked_example' ||
                        slide.layout == 'formula_derivation') &&
                    displayPoints.isNotEmpty)
                  _buildNotebookSolvingView(displayPoints)
                else
                  for (int i = 0; i < displayPoints.length; i++)
                    Padding(
                      padding: EdgeInsets.only(bottom: displayPoints.length >= 4 ? 10 : 16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 13,
                            height: 13,
                            margin: const EdgeInsets.only(top: 4, right: 14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFF5A00),
                              borderRadius: BorderRadius.circular(3.5),
                            ),
                          ),
                          Flexible(
                            child: Text(
                              displayPoints[i].text,
                              key: i < 4 ? _targetKeys['point_$i'] : null,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: displayPoints.length >= 4 ? 13.5 : 14.5,
                                fontWeight: FontWeight.w500,
                                height: displayPoints.length >= 4 ? 1.35 : 1.45,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                if (slide.equation.isNotEmpty)
                  Container(
                    key: _targetKeys['equation'],
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0x29FF5A00),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFF5A00), width: 1.4),
                    ),
                    child: Text(
                      slide.equation,
                      style: const TextStyle(
                        color: Color(0xFFFFD2B8),
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (hasDiagram)
          Expanded(
            flex: 4,
            child: LayoutBuilder(
              builder: (context, constraints) => Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topCenter,
                    child: SizedBox(
                      width: constraints.maxWidth,
                      child: Container(
                        key: _targetKeys['diagram'],
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            NaAiSlideDiagram(diagram: slide.diagram!, darkBoard: true),
                            SizedBox(key: _targetKeys['diagram_center'], width: 32, height: 32),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
