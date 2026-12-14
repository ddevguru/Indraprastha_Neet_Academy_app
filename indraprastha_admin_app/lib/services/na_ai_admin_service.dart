import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class NaAiAdminService {
  static const String baseUrl = 'https://api.indraprasthaneetacademy.com/api';
  static const String _tokenKey = 'admin_auth_token';

  static Future<String?> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_tokenKey);
  }

  static Future<Map<String, String>> _headers({bool isJson = true}) async {
    final token = await _getToken();
    return {
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      if (isJson) 'Content-Type': 'application/json',
    };
  }

  static Future<Map<String, dynamic>> getOverview() async {
    final res = await http.get(
      Uri.parse('$baseUrl/na-ai/admin/overview'),
      headers: await _headers(),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Overview error: ${res.body}');
    }
    return Map<String, dynamic>.from(jsonDecode(res.body) as Map);
  }

  static Future<List<Map<String, dynamic>>> getSubjects() async {
    final res = await http.get(
      Uri.parse('$baseUrl/na-ai/admin/subjects'),
      headers: await _headers(),
    );
    final data = jsonDecode(res.body);
    final list = data['subjects'] as List? ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static Future<void> toggleSubject(int id, bool isEnabled) async {
    await http.put(
      Uri.parse('$baseUrl/na-ai/admin/subjects/$id'),
      headers: await _headers(),
      body: jsonEncode({'is_enabled': isEnabled}),
    );
  }

  static Future<List<Map<String, dynamic>>> getClasses({int? subjectId}) async {
    final q = subjectId != null ? '?subject_id=$subjectId' : '';
    final res = await http.get(
      Uri.parse('$baseUrl/na-ai/admin/classes$q'),
      headers: await _headers(),
    );
    final data = jsonDecode(res.body);
    final list = data['classes'] as List? ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static Future<void> createClass(int subjectId, String name) async {
    final res = await http.post(
      Uri.parse('$baseUrl/na-ai/admin/classes'),
      headers: await _headers(),
      body: jsonEncode({'subject_id': subjectId, 'name': name}),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Failed to create class: ${res.body}');
    }
  }

  static Future<List<Map<String, dynamic>>> getChapters({int? subjectId, int? classId}) async {
    final params = <String>[];
    if (subjectId != null) params.add('subject_id=$subjectId');
    if (classId != null) params.add('class_id=$classId');
    final q = params.isNotEmpty ? '?${params.join('&')}' : '';
    final res = await http.get(
      Uri.parse('$baseUrl/na-ai/admin/chapters$q'),
      headers: await _headers(),
    );
    final data = jsonDecode(res.body);
    final list = data['chapters'] as List? ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static Future<void> createChapter({
    required int subjectId,
    required int classId,
    required int chapterNumber,
    required String name,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/na-ai/admin/chapters'),
      headers: await _headers(),
      body: jsonEncode({
        'subject_id': subjectId,
        'class_id': classId,
        'chapter_number': chapterNumber,
        'name': name,
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Failed to create chapter: ${res.body}');
    }
  }

  static Future<List<Map<String, dynamic>>> getSources() async {
    final res = await http.get(
      Uri.parse('$baseUrl/na-ai/admin/sources'),
      headers: await _headers(),
    );
    final data = jsonDecode(res.body);
    final list = data['sources'] as List? ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static Future<void> uploadPdfSource({
    required File file,
    required int subjectId,
    required int classId,
    required int chapterId,
    required String title,
    String description = '',
    String pageRange = '',
    String tags = '',
  }) async {
    final token = await _getToken();
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/na-ai/admin/sources/pdf'));
    if (token != null && token.isNotEmpty) {
      req.headers['Authorization'] = 'Bearer $token';
    }
    req.fields['subject_id'] = '$subjectId';
    req.fields['class_id'] = '$classId';
    req.fields['chapter_id'] = '$chapterId';
    req.fields['title'] = title;
    req.fields['description'] = description;
    req.fields['page_range'] = pageRange;
    req.fields['tags'] = tags;
    req.files.add(await http.MultipartFile.fromPath('file', file.path));

    final streamed = await req.send();
    final res = await http.Response.fromStream(streamed);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('PDF upload failed: ${res.body}');
    }
  }

  static Future<void> uploadYoutubeSource({
    required int subjectId,
    required int classId,
    required int chapterId,
    required String youtubeUrl,
    required String title,
    String description = '',
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/na-ai/admin/sources/youtube'),
      headers: await _headers(),
      body: jsonEncode({
        'subject_id': subjectId,
        'class_id': classId,
        'chapter_id': chapterId,
        'youtube_url': youtubeUrl,
        'title': title,
        'description': description,
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('YouTube upload failed: ${res.body}');
    }
  }

  static Future<void> setSourcePublished(int id, bool publish) async {
    final action = publish ? 'publish' : 'unpublish';
    await http.post(
      Uri.parse('$baseUrl/na-ai/admin/sources/$id/$action'),
      headers: await _headers(),
    );
  }

  static Future<void> deleteSource(int id) async {
    await http.delete(
      Uri.parse('$baseUrl/na-ai/admin/sources/$id'),
      headers: await _headers(),
    );
  }

  static Future<List<Map<String, dynamic>>> getJobs() async {
    final res = await http.get(
      Uri.parse('$baseUrl/na-ai/admin/jobs'),
      headers: await _headers(),
    );
    final data = jsonDecode(res.body);
    final list = data['jobs'] as List? ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static Future<List<Map<String, dynamic>>> getTrainingLogs() async {
    final res = await http.get(
      Uri.parse('$baseUrl/na-ai/admin/training-logs'),
      headers: await _headers(),
    );
    final data = jsonDecode(res.body);
    final list = data['logs'] as List? ?? [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  static Future<Map<String, dynamic>> testAi({
    required String question,
    required int subjectId,
    int? classId,
    int? chapterId,
    String mode = 'doubt',
    bool includeUnpublished = true,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/na-ai/admin/test-ai'),
      headers: await _headers(),
      body: jsonEncode({
        'question': question,
        'subject_id': subjectId,
        'class_id': classId,
        'chapter_id': chapterId,
        'mode': mode,
        'include_unpublished': includeUnpublished,
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('AI Test failed: ${res.body}');
    }
    return Map<String, dynamic>.from(jsonDecode(res.body) as Map);
  }
}

