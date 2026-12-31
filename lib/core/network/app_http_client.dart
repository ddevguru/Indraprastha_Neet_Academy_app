import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Shared keep-alive HTTP client with resilient timeouts and transient-error retries
/// tailored for slow / mobile-hotspot networks and low-end Android devices.
class AppHttpClient {
  AppHttpClient._();

  static final http.Client client = http.Client();

  static Future<http.Response> get(
    Uri url, {
    Map<String, String>? headers,
    Duration timeout = const Duration(seconds: 18),
    int retries = 1,
  }) async {
    Object? lastError;
    for (int attempt = 0; attempt <= retries; attempt++) {
      try {
        final mergedHeaders = <String, String>{
          'Accept-Encoding': 'gzip',
          if (headers != null) ...headers,
        };
        final res = await client.get(url, headers: mergedHeaders).timeout(timeout);
        if (attempt < retries && (res.statusCode == 502 || res.statusCode == 503 || res.statusCode == 504)) {
          await Future.delayed(Duration(milliseconds: 450 * (attempt + 1)));
          continue;
        }
        return res;
      } on TimeoutException catch (e) {
        lastError = e;
      } on SocketException catch (e) {
        lastError = e;
      } on http.ClientException catch (e) {
        lastError = e;
      }
      if (attempt < retries) {
        await Future.delayed(Duration(milliseconds: 450 * (attempt + 1)));
      }
    }
    if (lastError != null) throw lastError;
    throw TimeoutException('Request timed out');
  }

  static Future<http.Response> post(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Duration timeout = const Duration(seconds: 22),
    int retries = 0,
  }) async {
    Object? lastError;
    for (int attempt = 0; attempt <= retries; attempt++) {
      try {
        final mergedHeaders = <String, String>{
          'Accept-Encoding': 'gzip',
          if (headers != null) ...headers,
        };
        final res = await client
            .post(url, headers: mergedHeaders, body: body)
            .timeout(timeout);
        if (attempt < retries && (res.statusCode == 502 || res.statusCode == 503 || res.statusCode == 504)) {
          await Future.delayed(Duration(milliseconds: 500 * (attempt + 1)));
          continue;
        }
        return res;
      } on TimeoutException catch (e) {
        lastError = e;
      } on SocketException catch (e) {
        lastError = e;
      } on http.ClientException catch (e) {
        lastError = e;
      }
      if (attempt < retries) {
        await Future.delayed(Duration(milliseconds: 500 * (attempt + 1)));
      }
    }
    if (lastError != null) throw lastError;
    throw TimeoutException('Request timed out');
  }

  static Future<http.Response> patch(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Duration timeout = const Duration(seconds: 20),
  }) {
    return client
        .patch(
          url,
          headers: {'Accept-Encoding': 'gzip', if (headers != null) ...headers},
          body: body,
        )
        .timeout(timeout);
  }

  static Future<http.Response> delete(
    Uri url, {
    Map<String, String>? headers,
    Duration timeout = const Duration(seconds: 18),
  }) {
    return client
        .delete(
          url,
          headers: {'Accept-Encoding': 'gzip', if (headers != null) ...headers},
        )
        .timeout(timeout);
  }
}

