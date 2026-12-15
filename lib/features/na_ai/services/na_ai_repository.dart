import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/api_constants.dart';
import '../models/na_ai_models.dart';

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
    final res = await http.get(
      Uri.parse('$baseUrl/na-ai/student/curriculum/subjects'),
      headers: await _headers(),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Failed to load subjects (${res.statusCode})');
    }
    final data = jsonDecode(res.body);
    final list = data['subjects'] as List? ?? [];
    return list
        .whereType<Map>()
        .map((e) => NaAiSubject.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<NaAiClass>> fetchClasses(int subjectId) async {
    final res = await http.get(
      Uri.parse('$baseUrl/na-ai/student/curriculum/classes?subject_id=$subjectId'),
      headers: await _headers(),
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
    final res = await http.get(
      Uri.parse('$baseUrl/na-ai/student/curriculum/chapters?$q'),
      headers: await _headers(),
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
    final res = await http.get(
      Uri.parse('$baseUrl/na-ai/student/conversations'),
      headers: await _headers(),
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
    final res = await http.get(
      Uri.parse('$baseUrl/na-ai/student/conversations/$convId'),
      headers: await _headers(),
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
    final res = await http.delete(
      Uri.parse('$baseUrl/na-ai/student/conversations/$convId'),
      headers: await _headers(),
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
      'subject_id': ?subjectId,
      'class_id': ?classId,
      'chapter_id': ?chapterId,
      'conversation_id': ?conversationId,
      'image_base64': ?imageBase64,
      'image_mime': ?imageMime,
    };
    final res = await http.post(
      Uri.parse('$baseUrl/na-ai/student/chat'),
      headers: await _headers(),
      body: jsonEncode(payload),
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

  Future<void> submitFeedback({required int rating, String comment = ''}) async {
    await http.post(
      Uri.parse('$baseUrl/na-ai/student/feedback'),
      headers: await _headers(),
      body: jsonEncode({'rating': rating, 'comment': comment}),
    );
  }
}

