import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// Shared, low-network-resilient HTTP client with keep-alive pooling,
/// explicit TCP/TLS connectionTimeout, and automatic backoff retries for
/// idempotent GET/HEAD requests on flaky hotspots or 2G/3G networks.
class ResilientHttpClient {
  ResilientHttpClient._() {
    final ioHttp = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12)
      ..idleTimeout = const Duration(seconds: 25)
      ..maxConnectionsPerHost = 6
      ..autoUncompress = true;
    _client = IOClient(ioHttp);
  }

  static final ResilientHttpClient instance = ResilientHttpClient._();

  late final http.Client _client;

  /// Exposed for repositories accepting an `http.Client`.
  http.Client get client => _client;

  static bool _isTransientStatus(int code) =>
      code == 408 || code == 429 || code == 502 || code == 503 || code == 504;

  static bool _isRetryableError(Object err) =>
      err is TimeoutException ||
      err is SocketException ||
      err is HttpException ||
      err is http.ClientException ||
      err is HandshakeException;

  Future<http.Response> get(
    Uri url, {
    Map<String, String>? headers,
    Duration timeout = const Duration(seconds: 16),
    int retries = 2,
  }) async {
    final mergedHeaders = <String, String>{
      'Accept-Encoding': 'gzip',
      if (headers != null) ...headers,
    };

    Object? lastErr;
    http.Response? lastResp;
    for (int attempt = 0; attempt <= retries; attempt++) {
      try {
        final resp = await _client.get(url, headers: mergedHeaders).timeout(timeout);
        if (!_isTransientStatus(resp.statusCode) || attempt == retries) {
          return resp;
        }
        lastResp = resp;
      } catch (e) {
        if (!_isRetryableError(e) || attempt == retries) rethrow;
        lastErr = e;
      }
      final delayMs = 450 * (1 << attempt);
      await Future.delayed(Duration(milliseconds: delayMs));
    }

    if (lastResp != null) return lastResp;
    throw lastErr ?? TimeoutException('Network request failed for $url');
  }

  Future<http.Response> post(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Duration timeout = const Duration(seconds: 20),
  }) {
    final mergedHeaders = <String, String>{
      'Accept-Encoding': 'gzip',
      if (headers != null) ...headers,
    };
    return _client.post(url, headers: mergedHeaders, body: body).timeout(timeout);
  }

  Future<http.Response> put(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Duration timeout = const Duration(seconds: 20),
  }) {
    final mergedHeaders = <String, String>{
      'Accept-Encoding': 'gzip',
      if (headers != null) ...headers,
    };
    return _client.put(url, headers: mergedHeaders, body: body).timeout(timeout);
  }

  Future<http.Response> delete(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Duration timeout = const Duration(seconds: 18),
  }) {
    final mergedHeaders = <String, String>{
      'Accept-Encoding': 'gzip',
      if (headers != null) ...headers,
    };
    return _client.delete(url, headers: mergedHeaders, body: body).timeout(timeout);
  }
}
