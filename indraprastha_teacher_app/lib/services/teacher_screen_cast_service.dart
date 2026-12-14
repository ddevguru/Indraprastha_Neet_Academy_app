import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

import 'teacher_api_service.dart';

Uint8List _encodeRgbaToJpegInIsolate(Map<String, dynamic> args) {
  final Uint8List rgba = args['rgba'] as Uint8List;
  final int width = args['width'] as int;
  final int height = args['height'] as int;
  final decoded = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: rgba.buffer,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  return Uint8List.fromList(img.encodeJpg(decoded, quality: 68));
}

/// Continuously captures the Teacher App's root RepaintBoundary and streams
/// crisp JPEG frames + active screen metadata to the Admin Panel in near real-time.
class TeacherScreenCastService {
  static final GlobalKey rootRepaintKey = GlobalKey();

  static Timer? _captureTimer;
  static Timer? _heartbeatTimer;
  static bool _isCapturing = false;
  static DateTime? _captureStartedAt;
  static bool _isResumed = true;
  static int _lastFrameSignature = 0;
  static String _currentScreen = 'Dashboard';
  static String _currentActivity = 'Active in Faculty Portal';

  static void updateScreen(String screen, [String? activity]) {
    _currentScreen = screen;
    if (activity != null && activity.isNotEmpty) {
      _currentActivity = activity;
    } else {
      _currentActivity = 'Viewing $screen';
    }
    Future.delayed(const Duration(milliseconds: 220), _captureAndUpload);
  }

  static void setLifecycleResumed(bool resumed) {
    _isResumed = resumed;
    if (resumed) {
      _lastFrameSignature = 0;
      _sendHeartbeatOnly();
      _captureAndUpload();
    } else {
      _sendOfflinePing('background');
    }
  }

  static void start() {
    if (_captureTimer != null) return;
    _lastFrameSignature = 0;
    _sendHeartbeatOnly();

    _heartbeatTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (_isResumed) _sendHeartbeatOnly();
    });

    // Fast 500ms capture loop (unchanged frames are skipped in <5ms)
    _captureTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      _captureAndUpload();
    });

    Future.delayed(const Duration(milliseconds: 250), _captureAndUpload);
  }

  static void stop() {
    _captureTimer?.cancel();
    _captureTimer = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _isCapturing = false;
    _captureStartedAt = null;
    _lastFrameSignature = 0;
    _sendOfflinePing('offline');
  }

  static int _computeQuickSignature(List<int> bytes) {
    if (bytes.isEmpty) return 0;
    int sig = bytes.length;
    final step = (bytes.length / 48).ceil().clamp(1, bytes.length);
    for (int i = 0; i < bytes.length; i += step) {
      sig = (sig * 31 + bytes[i]) & 0x7fffffff;
    }
    return sig;
  }

  static Future<void> _sendHeartbeatOnly([String? activityOverride]) async {
    final token = TeacherApiService.token;
    if (token == null || token.isEmpty) return;
    try {
      await http
          .post(
            Uri.parse('${TeacherApiService.baseUrl}/teacher/screen-cast'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'currentScreen': _currentScreen,
              'currentActivity': activityOverride ?? _currentActivity,
              'frameBase64': '',
              'appState': 'active',
            }),
          )
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
  }

  static Future<ui.Image?> _captureBoundaryImage(RenderRepaintBoundary boundary) async {
    final completer = Completer<ui.Image?>();
    SchedulerBinding.instance.addPostFrameCallback((_) async {
      try {
        // pixelRatio 1.2 gives crisp, sharp text & diagrams on Admin Panel
        final imgObj = await boundary.toImage(pixelRatio: 1.2).timeout(const Duration(seconds: 3));
        if (!completer.isCompleted) completer.complete(imgObj);
      } catch (e) {
        debugPrint('[SCREEN_CAST_TO_IMAGE_ERR] $e');
        if (!completer.isCompleted) completer.complete(null);
      }
    });
    SchedulerBinding.instance.scheduleFrame();
    return completer.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () => null,
    );
  }

  static Future<void> _captureAndUpload() async {
    if (!_isResumed) return;
    if (_isCapturing &&
        _captureStartedAt != null &&
        DateTime.now().difference(_captureStartedAt!).inSeconds < 10) {
      return;
    }

    final token = TeacherApiService.token;
    if (token == null || token.isEmpty) return;

    final ctx = rootRepaintKey.currentContext;
    if (ctx == null) return;

    final renderObject = ctx.findRenderObject();
    if (renderObject is! RenderRepaintBoundary || !renderObject.hasSize || renderObject.size.isEmpty) {
      return;
    }

    _isCapturing = true;
    _captureStartedAt = DateTime.now();
    try {
      final ui.Image? image = await _captureBoundaryImage(renderObject);
      if (image == null) return;

      final width = image.width;
      final height = image.height;
      final byteData = await image
          .toByteData(format: ui.ImageByteFormat.rawRgba)
          .timeout(const Duration(seconds: 3), onTimeout: () => null);
      image.dispose();

      if (byteData == null) return;

      final rgbaBytes = byteData.buffer.asUint8List();
      final sig = _computeQuickSignature(rgbaBytes);
      if (sig == _lastFrameSignature) {
        return; // Unchanged frame — skip JPEG encode & upload
      }

      final jpgBytes = await Isolate.run(() => _encodeRgbaToJpegInIsolate({
            'rgba': rgbaBytes,
            'width': width,
            'height': height,
          }));

      final frameB64 = base64Encode(jpgBytes);
      final res = await http
          .post(
            Uri.parse('${TeacherApiService.baseUrl}/teacher/screen-cast'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'currentScreen': _currentScreen,
              'currentActivity': _currentActivity,
              'frameBase64': frameB64,
              'frameWidth': width,
              'frameHeight': height,
              'appState': 'active',
            }),
          )
          .timeout(const Duration(seconds: 12));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        _lastFrameSignature = sig;
      } else {
        debugPrint('[SCREEN_CAST_HTTP_ERR] ${res.statusCode}: ${res.body}');
        _lastFrameSignature = 0;
      }
    } catch (e) {
      debugPrint('[SCREEN_CAST_UPLOAD_WARN] $e');
      _lastFrameSignature = 0;
    } finally {
      _isCapturing = false;
      _captureStartedAt = null;
    }
  }

  static Future<void> _sendOfflinePing(String state) async {
    final token = TeacherApiService.token;
    if (token == null || token.isEmpty) return;
    try {
      await http
          .post(
            Uri.parse('${TeacherApiService.baseUrl}/teacher/screen-cast/offline'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'appState': state}),
          )
          .timeout(const Duration(seconds: 4));
    } catch (_) {}
  }
}

class TeacherScreenCastNavigatorObserver extends NavigatorObserver {
  void _notifyRoute(Route<dynamic>? route) {
    if (route == null) return;
    final name = route.settings.name;
    if (name != null && name.isNotEmpty && name != '/') {
      TeacherScreenCastService.updateScreen(name);
    } else if (route is MaterialPageRoute) {
      final routeStr = route.toString();
      if (routeStr.contains('DoubtDetail')) {
        TeacherScreenCastService.updateScreen('Doubt Detail', 'Solving student doubt');
      } else if (routeStr.contains('Whiteboard')) {
        TeacherScreenCastService.updateScreen('Solution Whiteboard', 'Drawing on whiteboard');
      }
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _notifyRoute(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    if (previousRoute?.settings.name == '/') {
      TeacherScreenCastService.updateScreen('Faculty Portal');
    } else {
      _notifyRoute(previousRoute);
    }
  }
}
