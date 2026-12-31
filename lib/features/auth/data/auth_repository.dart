import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/network/resilient_http_client.dart';
import '../../../core/services/notification_service.dart';
import '../../../models/app_models.dart';

class AuthRepository {
  AuthRepository({
    required SharedPreferences prefs,
    http.Client? client,
  })  : _prefs = prefs,
        _client = client ?? ResilientHttpClient.instance.client;

  static const _tokenKey = 'auth_token';
  static const _userKey = 'auth_user';
  static const _onboardingSeenKey = 'onboarding_seen';

  final SharedPreferences _prefs;
  final http.Client _client;

  bool get onboardingSeen => _prefs.getBool(_onboardingSeenKey) ?? false;

  Future<void> setOnboardingSeen() async {
    await _prefs.setBool(_onboardingSeenKey, true);
  }

  String? get token => _prefs.getString(_tokenKey);

  AppUser? get cachedUser {
    final raw = _prefs.getString(_userKey);
    if (raw == null) return null;
    try {
      return AppUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSession({
    required String token,
    required AppUser user,
  }) async {
    await _prefs.setString(_tokenKey, token);
    await _prefs.setString(_userKey, jsonEncode(user.toJson()));

    // Upload FCM push token immediately after saving user session
    try {
      NotificationService.instance.uploadToken();
    } catch (_) {}
  }

  Future<void> clearSession() async {
    await _prefs.remove(_tokenKey);
    await _prefs.remove(_userKey);
  }

  /// Verifies Firebase ID token on backend — returns whether user is new.
  Future<Map<String, dynamic>> verifyFirebaseToken(String idToken) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/auth/verify-firebase-token'),
          headers: {'Content-Type': 'application/json', 'Accept-Encoding': 'gzip'},
          body: jsonEncode({'idToken': idToken}),
        )
        .timeout(const Duration(seconds: 15));
    return _decodeResponse(response);
  }

  /// Login with phone + password (no OTP required).
  Future<Map<String, dynamic>> login({
    required String phone,
    required String password,
  }) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/auth/login'),
          headers: {'Content-Type': 'application/json', 'Accept-Encoding': 'gzip'},
          body: jsonEncode({'phone': phone, 'password': password}),
        )
        .timeout(const Duration(seconds: 15));
    return _decodeResponse(response);
  }

  /// Reset password after Firebase OTP verification.
  Future<Map<String, dynamic>> resetPassword({
    required String idToken,
    required String newPassword,
  }) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/auth/reset-password'),
          headers: {'Content-Type': 'application/json', 'Accept-Encoding': 'gzip'},
          body: jsonEncode({
            'idToken': idToken,
            'newPassword': newPassword,
          }),
        )
        .timeout(const Duration(seconds: 15));
    return _decodeResponse(response);
  }

  /// Complete signup — sends Firebase ID token + password + details.
  Future<Map<String, dynamic>> completeSignup({
    required String idToken,
    required String fullName,
    required String password,
    required int batchId,
    required String courseCategory,
    String preferredLanguage = 'English',
  }) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/auth/complete-signup'),
          headers: {'Content-Type': 'application/json', 'Accept-Encoding': 'gzip'},
          body: jsonEncode({
            'idToken': idToken,
            'fullName': fullName,
            'password': password,
            'batchId': batchId,
            'courseCategory': courseCategory,
            'preferredLanguage': preferredLanguage,
          }),
        )
        .timeout(const Duration(seconds: 18));
    return _decodeResponse(response);
  }

  Future<List<BatchOption>> fetchBatches() async {
    final response = await ResilientHttpClient.instance.get(
      Uri.parse('$baseUrl/auth/batches'),
      timeout: const Duration(seconds: 14),
      retries: 2,
    );
    final data = _decodeResponse(response);
    final batches = List<Map<String, dynamic>>.from(
      data['batches'] as List<dynamic>,
    );
    return batches.map(BatchOption.fromJson).toList();
  }

  Future<Map<String, dynamic>> appleSignIn(String idToken) async {
    final response = await _client.post(
      Uri.parse('$baseUrl/auth/apple-signin'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'idToken': idToken}),
    );
    return _decodeResponse(response);
  }

  Future<Map<String, dynamic>> appleCompleteSignup({
    required String idToken,
    required String fullName,
    required int batchId,
    required String courseCategory,
    String preferredLanguage = 'English',
  }) async {
    final response = await _client.post(
      Uri.parse('$baseUrl/auth/apple-complete-signup'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'idToken': idToken,
        'fullName': fullName,
        'batchId': batchId,
        'courseCategory': courseCategory,
        'preferredLanguage': preferredLanguage,
      }),
    );
    return _decodeResponse(response);
  }

  Future<void> deleteAccount(String token) async {
    final response = await _client.delete(
      Uri.parse('$baseUrl/auth/delete-account'),
      headers: {'Authorization': 'Bearer $token'},
    );
    _decodeResponse(response);
    await clearSession();
  }

  Future<String?> readSecureToken() async => _prefs.getString(_tokenKey);

  Future<AppUser?> readSecureUser() async {
    final raw = _prefs.getString(_userKey);
    if (raw == null) return null;
    try {
      return AppUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<AppUser> fetchMe(String token) async {
    final response = await ResilientHttpClient.instance.get(
      Uri.parse('$baseUrl/auth/me'),
      headers: {'Authorization': 'Bearer $token'},
      timeout: const Duration(seconds: 12),
      retries: 1,
    );
    final data = _decodeResponse(response);
    return AppUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  Map<String, dynamic> _decodeResponse(http.Response response) {
    final unauth = response.statusCode == 401 || response.statusCode == 403;
    if (response.body.isEmpty) {
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return <String, dynamic>{};
      }
      throw AuthException('Server error (${response.statusCode})', isUnauthorized: unauth);
    }

    // If response is HTML (nginx error page), give a clear message
    final body = response.body.trim();
    if (body.startsWith('<')) {
      throw AuthException(
        'Server unavailable (${response.statusCode}). Please try again.',
        isUnauthorized: unauth,
      );
    }

    late final Map<String, dynamic> jsonBody;
    try {
      jsonBody = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      throw AuthException('Unexpected server response. Please try again.', isUnauthorized: unauth);
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return jsonBody;
    }
    throw AuthException(
      jsonBody['error']?.toString() ?? 'Something went wrong',
      isUnauthorized: unauth,
    );
  }
}

class AuthException implements Exception {
  AuthException(this.message, {this.isUnauthorized = false});
  final String message;
  final bool isUnauthorized;
  @override
  String toString() => message;
}
