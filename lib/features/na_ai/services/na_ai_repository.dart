import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/network/resilient_http_client.dart';
import '../models/na_ai_models.dart';

class NaAiImageExtractException implements Exception {
  final String message;
  final bool requiresVision;
  final String rawOcr;

  const NaAiImageExtractException(
    this.message, {
    this.requiresVision = false,
    this.rawOcr = '',
  });

  @override
  String toString() => message;
}

class NaAiRepository {
  Future<Map<String, String>> _headers() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_token') ?? '';
    return {
      'Content-Type': 'application/json',
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Future<List<NaAiSubject>> fetchSubjects() async {
    const cacheKey = 'na_ai_cached_subjects_v1';
    final prefs = await SharedPreferences.getInstance();
    try {
      final res = await ResilientHttpClient.instance.get(
        Uri.parse('$baseUrl/na-ai/student/curriculum/subjects'),
        headers: await _headers(),
        timeout: const Duration(seconds: 16),
        retries: 2,
      );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        unawaited(prefs.setString(cacheKey, res.body));
        final data = jsonDecode(res.body);
        final list = data['subjects'] as List? ?? [];
        return list
            .whereType<Map>()
            .map((e) => NaAiSubject.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      throw Exception('Failed to load subjects (${res.statusCode})');
    } catch (e) {
      final raw = prefs.getString(cacheKey);
      if (raw != null && raw.isNotEmpty) {
        final data = jsonDecode(raw);
        final list = data['subjects'] as List? ?? [];
        return list
            .whereType<Map>()
            .map((e) => NaAiSubject.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      rethrow;
    }
  }

  Future<List<NaAiClass>> fetchClasses(int subjectId) async {
    final res = await ResilientHttpClient.instance.get(
      Uri.parse('$baseUrl/na-ai/student/curriculum/classes?subject_id=$subjectId'),
      headers: await _headers(),
      timeout: const Duration(seconds: 16),
      retries: 2,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Failed to load classes (${res.statusCode})');
    }
    final data = jsonDecode(res.body);
    final list = data['classes'] as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => NaAiClass.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<NaAiChapter>> fetchChapters(int subjectId, {int? classId}) async {
    final q = classId != null
        ? 'subject_id=$subjectId&class_id=$classId'
        : 'subject_id=$subjectId';
    final res = await ResilientHttpClient.instance.get(
      Uri.parse('$baseUrl/na-ai/student/curriculum/chapters?$q'),
      headers: await _headers(),
      timeout: const Duration(seconds: 16),
      retries: 2,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Failed to load chapters (${res.statusCode})');
    }
    final data = jsonDecode(res.body);
    final list = data['chapters'] as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => NaAiChapter.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<NaAiConversationSummary>> fetchConversations() async {
    final res = await ResilientHttpClient.instance.get(
      Uri.parse('$baseUrl/na-ai/student/conversations'),
      headers: await _headers(),
      timeout: const Duration(seconds: 14),
      retries: 1,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Failed to load conversations (${res.statusCode})');
    }
    final data = jsonDecode(res.body);
    final list = data['conversations'] as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => NaAiConversationSummary.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<NaAiConversationMessage>> fetchConversationMessages(int convId) async {
    final res = await ResilientHttpClient.instance.get(
      Uri.parse('$baseUrl/na-ai/student/conversations/$convId'),
      headers: await _headers(),
      timeout: const Duration(seconds: 16),
      retries: 2,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Failed to load conversation (${res.statusCode})');
    }
    final data = jsonDecode(res.body);
    final list = data['messages'] as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => NaAiConversationMessage.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> deleteConversation(int convId) async {
    final res = await ResilientHttpClient.instance.delete(
      Uri.parse('$baseUrl/na-ai/student/conversations/$convId'),
      headers: await _headers(),
      timeout: const Duration(seconds: 14),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Failed to delete conversation');
    }
  }

  Future<({int conversationId, NaAiStructuredLesson lesson, String? extractedQuestion})> sendChat({
    required String question,
    int? subjectId,
    int? classId,
    int? chapterId,
    String mode = 'learn',
    int? conversationId,
    String? imageBase64,
    String? imageMime,
  }) async {
    final payload = <String, dynamic>{
      'question': question,
      'mode': mode,
      if (subjectId != null) 'subject_id': subjectId,
      if (classId != null) 'class_id': classId,
      if (chapterId != null) 'chapter_id': chapterId,
      if (conversationId != null) 'conversation_id': conversationId,
      if (imageBase64 != null) 'image_base64': imageBase64,
      if (imageMime != null) 'image_mime': imageMime,
    };
    final res = await ResilientHttpClient.instance.post(
      Uri.parse('$baseUrl/na-ai/student/chat'),
      headers: await _headers(),
      body: jsonEncode(payload),
      timeout: const Duration(seconds: 30),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      String msg = 'Failed to generate NA AI lesson (${res.statusCode})';
      try {
        final err = jsonDecode(res.body);
        msg = err['error']?.toString() ?? msg;
      } catch (_) {}
      throw Exception(msg);
    }
    final data = jsonDecode(res.body);
    return (
      conversationId: int.tryParse(data['conversation_id']?.toString() ?? '0') ?? 0,
      lesson: NaAiStructuredLesson.fromJson(
        Map<String, dynamic>.from(data['lesson'] as Map),
      ),
      extractedQuestion: data['extracted_question']?.toString(),
    );
  }

  Future<String> transcribeAudio(String filePath) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_token') ?? '';
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/na-ai/student/transcribe'));
    if (token.isNotEmpty) {
      req.headers['Authorization'] = 'Bearer $token';
    }
    req.files.add(await http.MultipartFile.fromPath('audio', filePath));
    final streamed = await req.send();
    final res = await http.Response.fromStream(streamed);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      String msg = 'Voice transcription failed (${res.statusCode})';
      try {
        final err = jsonDecode(res.body);
        msg = err['error']?.toString() ?? msg;
      } catch (_) {}
      throw Exception(msg);
    }
    final data = jsonDecode(res.body);
    return (data['text'] ?? '').toString().trim();
  }

  Future<({String text, String method, String visualSolution})> extractImageQuestion({
    required String imageBase64,
    String imageMime = 'image/jpeg',
    String ocrHint = '',
  }) async {
    final res = await ResilientHttpClient.instance.post(
      Uri.parse('$baseUrl/na-ai/student/extract-image'),
      headers: await _headers(),
      body: jsonEncode({
        'image_base64': imageBase64,
        'image_mime': imageMime,
        'ocr_hint': ocrHint,
      }),
      timeout: const Duration(seconds: 45),
    );

    Map<String, dynamic> data = {};
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map) data = Map<String, dynamic>.from(decoded);
    } catch (_) {}

    if (res.statusCode < 200 || res.statusCode >= 300) {
      final msg = data['error']?.toString() ?? 'Could not extract question from photo (${res.statusCode})';
      throw NaAiImageExtractException(
        msg,
        requiresVision: data['requires_vision'] == true,
        rawOcr: data['raw_ocr']?.toString() ?? '',
      );
    }

    final text = (data['text'] ?? '').toString().trim();
    if (text.isEmpty) {
      throw const NaAiImageExtractException('Extracted question text is empty.');
    }
    return (
      text: text,
      method: (data['method'] ?? 'vision').toString(),
      visualSolution: (data['visual_solution'] ?? '').toString().trim(),
    );
  }

  Future<void> submitFeedback({required int rating, String comment = ''}) async {
    await ResilientHttpClient.instance.post(
      Uri.parse('$baseUrl/na-ai/student/feedback'),
      headers: await _headers(),
      body: jsonEncode({'rating': rating, 'comment': comment}),
      timeout: const Duration(seconds: 12),
    );
  }

  // ==================== JEET AI INTERACTIVE SESSION APIs ====================

  Future<List<NaAiCourse>> fetchCourseCatalog() async {
    const cacheKey = 'na_ai_cached_catalog_v1';
    final prefs = await SharedPreferences.getInstance();
    try {
      final res = await ResilientHttpClient.instance.get(
        Uri.parse('$baseUrl/na-ai/student/catalog'),
        headers: await _headers(),
        timeout: const Duration(seconds: 16),
        retries: 2,
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('Failed to load AI courses (${res.statusCode})');
      }
      unawaited(prefs.setString(cacheKey, res.body));
      final data = jsonDecode(res.body);
      final list = data['courses'] as List? ?? [];
      return list
          .whereType<Map>()
          .map((e) => NaAiCourse.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      final raw = prefs.getString(cacheKey);
      if (raw != null && raw.isNotEmpty) {
        final data = jsonDecode(raw);
        final list = data['courses'] as List? ?? [];
        return list
            .whereType<Map>()
            .map((e) => NaAiCourse.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      rethrow;
    }
  }

  Future<List<NaAiSessionItem>> searchSessions(String query) async {
    final res = await ResilientHttpClient.instance.get(
      Uri.parse('$baseUrl/na-ai/student/sessions/search?q=${Uri.encodeQueryComponent(query)}'),
      headers: await _headers(),
      timeout: const Duration(seconds: 14),
      retries: 1,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Failed to search AI sessions (${res.statusCode})');
    }
    final data = jsonDecode(res.body);
    final list = data['sessions'] as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => NaAiSessionItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<({int conversationId, NaAiSlideDeck deck, String? extractedQuestion})> createInteractiveSession({
    String topic = '',
    String question = '',
    String subject = '',
    String chapter = '',
    String mode = 'session',
    String language = 'english',
    String? studentName,
    int? localHour,
    int? conversationId,
    String? imageBase64,
    String? imageMime,
    String? visionHint,
  }) async {
    final payload = <String, dynamic>{
      'topic': topic,
      'question': question,
      'subject': subject,
      'chapter': chapter,
      'mode': mode,
      'language': language,
      'local_hour': localHour ?? DateTime.now().hour,
      if (studentName != null && studentName.trim().isNotEmpty) 'student_name': studentName.trim(),
      if (conversationId != null) 'conversation_id': conversationId,
      if (imageBase64 != null) 'image_base64': imageBase64,
      if (imageMime != null) 'image_mime': imageMime,
      if (visionHint != null && visionHint.trim().isNotEmpty) 'vision_hint': visionHint.trim(),
    };
    final res = await ResilientHttpClient.instance.post(
      Uri.parse('$baseUrl/na-ai/student/session'),
      headers: await _headers(),
      body: jsonEncode(payload),
      timeout: const Duration(seconds: 38),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      String msg = 'Failed to prepare lesson (${res.statusCode})';
      try {
        final err = jsonDecode(res.body);
        msg = err['error']?.toString() ?? msg;
      } catch (_) {}
      throw Exception(msg);
    }
    final data = jsonDecode(res.body);
    return (
      conversationId: int.tryParse(data['conversation_id']?.toString() ?? '0') ?? 0,
      deck: NaAiSlideDeck.fromJson(Map<String, dynamic>.from(data['deck'] as Map)),
      extractedQuestion: data['extracted_question']?.toString(),
    );
  }

  Future<void> updateSessionProgress({
    required String sessionId,
    String courseId = '',
    String subjectSlug = '',
    String chapterName = '',
    String topicTitle = '',
    required int lastSlide,
    required int totalSlides,
    bool completed = false,
  }) async {
    try {
      await http.post(
        Uri.parse('$baseUrl/na-ai/student/session/progress'),
        headers: await _headers(),
        body: jsonEncode({
          'session_id': sessionId,
          'course_id': courseId,
          'subject_slug': subjectSlug,
          'chapter_name': chapterName,
          'topic_title': topicTitle,
          'last_slide': lastSlide,
          'total_slides': totalSlides,
          'completed': completed,
        }),
      );
    } catch (_) {}
  }

  Future<NaAiSlide> clarifySlide({
    required String slideTitle,
    required List<String> slidePoints,
    String userDoubt = '',
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/na-ai/student/slide-clarify'),
      headers: await _headers(),
      body: jsonEncode({
        'slide_title': slideTitle,
        'slide_points': slidePoints,
        'user_doubt': userDoubt,
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Failed to clarify slide');
    }
    final data = jsonDecode(res.body);
    final clar = Map<String, dynamic>.from(data['clarification'] as Map);
    return NaAiSlide.fromJson({
      'slide_number': 1,
      'total_slides': 1,
      'layout': 'concept_diagram',
      'breadcrumb': 'QUICK CLARIFICATION',
      ...clar,
      'check_in': {'enabled': true, 'prompt': 'Is it clear now?'},
    });
  }

  Future<Uint8List?> fetchTtsAudioBytes(String text, {String voice = 'coral'}) async {
    try {
      final res = await ResilientHttpClient.instance.post(
        Uri.parse('$baseUrl/na-ai/student/tts'),
        headers: await _headers(),
        body: jsonEncode({'text': text, 'voice': voice}),
        timeout: const Duration(seconds: 24),
      );
      if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
        return res.bodyBytes;
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}

