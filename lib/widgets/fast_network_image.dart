import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/network/resilient_http_client.dart';
import '../core/utils/drive_image_url.dart';
import '../theme/app_tokens.dart';
import 'zoomable_image_viewer.dart';

export 'zoomable_image_viewer.dart' show showZoomableImagePopup, ZoomableImageViewerDialog;

/// Loads images via authenticated API proxy (preferred) with Drive fallbacks.
/// Features built-in tap-to-zoom popup viewer with pinch-to-zoom, pan, and on-screen controls.
class FastNetworkImage extends StatefulWidget {
  const FastNetworkImage({
    super.key,
    required this.url,
    this.height,
    this.width,
    this.fit = BoxFit.contain,
    this.borderRadius,
    this.thumbWidth = 900,
    this.enableZoom = true,
    this.showZoomBadge = true,
    this.zoomTitle,
    this.zoomOnBadgeOnly = false,
    this.onTap,
    this.onSelectOption,
    this.optionLabel,
    this.isOptionSelected = false,
  });

  final String url;
  final double? height;
  final double? width;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final int thumbWidth;
  final bool enableZoom;
  final bool showZoomBadge;
  final String? zoomTitle;
  final bool zoomOnBadgeOnly;
  final VoidCallback? onTap;
  final VoidCallback? onSelectOption;
  final String? optionLabel;
  final bool isOptionSelected;

  @override
  State<FastNetworkImage> createState() => _FastNetworkImageState();
}

class _FastNetworkImageState extends State<FastNetworkImage> {
  // Bounded LRU RAM cache (<= 30 images / <= 10 MB) to prevent OOM on 2-3 GB budget phones.
  static final LinkedHashMap<String, Uint8List> _memoryCache = LinkedHashMap();
  static int _memoryCacheBytes = 0;
  static const int _maxCacheEntries = 30;
  static const int _maxCacheBytes = 10 * 1024 * 1024;
  static final BaseCacheManager _diskCache = DefaultCacheManager();

  static void _putMemoryCache(String key, Uint8List bytes) {
    if (bytes.length > 2 * 1024 * 1024) return; // Don't pin huge single bitmaps in RAM cache
    final existing = _memoryCache.remove(key);
    if (existing != null) _memoryCacheBytes -= existing.length;
    _memoryCache[key] = bytes;
    _memoryCacheBytes += bytes.length;
    while (_memoryCache.length > _maxCacheEntries || _memoryCacheBytes > _maxCacheBytes) {
      final oldestKey = _memoryCache.keys.first;
      final removed = _memoryCache.remove(oldestKey);
      if (removed != null) _memoryCacheBytes -= removed.length;
    }
  }

  SharedPreferences? _prefs;
  int _fallbackStep = 0;
  Uint8List? _bytes;
  bool _loading = true;
  bool _failed = false;
  DateTime? _loadStartTime;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant FastNetworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url || oldWidget.thumbWidth != widget.thumbWidth) {
      _fallbackStep = 0;
      _bytes = null;
      _loading = true;
      _failed = false;
      _load();
    }
  }

  Future<void> _load() async {
    final resolved = _resolvedUrl();
    if (resolved.isEmpty) {
      if (mounted) setState(() { _loading = false; _failed = true; });
      return;
    }

    final cached = _memoryCache[resolved];
    if (cached != null) {
      if (mounted) setState(() { _bytes = cached; _loading = false; _failed = false; });
      return;
    }

    // Check persistent disk cache first so images still open on slow/offline hotspot
    try {
      final fileInfo = await _diskCache.getFileFromCache(resolved);
      if (fileInfo != null && await fileInfo.file.exists()) {
        final diskBytes = await fileInfo.file.readAsBytes();
        if (diskBytes.isNotEmpty) {
          _putMemoryCache(resolved, diskBytes);
          if (mounted) {
            setState(() {
              _bytes = diskBytes;
              _loading = false;
              _failed = false;
            });
          }
          return;
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _loading = true;
        _failed = false;
        _loadStartTime = DateTime.now();
      });
    }

    try {
      final headers = <String, String>{};
      if (!isChapterImageUrl(resolved)) {
        try {
          final prefs = _prefs ?? await SharedPreferences.getInstance();
          _prefs = prefs;
          final token = prefs.getString('auth_token');
          if (token != null && token.isNotEmpty) {
            headers['Authorization'] = 'Bearer $token';
          }
        } catch (_) {}
      }

      final response = await ResilientHttpClient.instance.get(
        Uri.parse(resolved),
        headers: headers.isEmpty ? null : headers,
        timeout: const Duration(seconds: 20),
        retries: 1,
      );

      final contentType = response.headers['content-type'] ?? '';
      if (response.statusCode == 200 &&
          response.bodyBytes.isNotEmpty &&
          (contentType.contains('image') || !contentType.contains('json'))) {
        _putMemoryCache(resolved, response.bodyBytes);
        unawaited(() async {
          try {
            await _diskCache.putFile(resolved, response.bodyBytes);
          } catch (_) {}
        }());
        if (mounted) {
          setState(() {
            _bytes = response.bodyBytes;
            _loading = false;
            _failed = false;
          });
        }
        return;
      }
    } catch (_) {}

    if (_fallbackStep < 2 && mounted) {
      setState(() {
        _fallbackStep += 1;
        _loading = true;
      });
      await _load();
      return;
    }

    if (mounted) setState(() { _loading = false; _failed = true; });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return _loadingBox();
    if (_failed || _bytes == null) return _errorBox();

    Widget image = Image.memory(
      _bytes!,
      height: widget.height,
      width: widget.width,
      fit: widget.fit,
      cacheWidth: widget.thumbWidth.clamp(320, 900),
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) => _errorBox(),
    );

    if (widget.borderRadius != null) {
      image = ClipRRect(borderRadius: widget.borderRadius!, child: image);
    }

    if (!widget.enableZoom) {
      if (widget.onTap != null) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: image,
        );
      }
      return image;
    }

    final isCompact = widget.height != null && widget.height! < 80;

    void openZoom() {
      showZoomableImagePopup(
        context,
        imageBytes: _bytes,
        imageUrl: _resolvedUrl(),
        title: widget.zoomTitle ??
            (widget.optionLabel != null
                ? '${widget.optionLabel} Diagram'
                : 'Question Image'),
        onSelectOption: widget.onSelectOption,
        optionLabel: widget.optionLabel,
        isOptionSelected: widget.isOptionSelected,
      );
    }

    Widget mainImage;
    if (widget.zoomOnBadgeOnly) {
      if (widget.onTap != null) {
        mainImage = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onDoubleTap: openZoom,
          child: image,
        );
      } else {
        mainImage = GestureDetector(
          behavior: HitTestBehavior.translucent,
          onDoubleTap: openZoom,
          child: image,
        );
      }
    } else {
      mainImage = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: openZoom,
        onDoubleTap: openZoom,
        child: image,
      );
    }

    return Stack(
      children: [
        mainImage,
        if (widget.showZoomBadge)
          Positioned(
            right: 8,
            bottom: 8,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: openZoom,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 6 : 9,
                  vertical: isCompact ? 3 : 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.78),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.4),
                    width: 0.9,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.4),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.zoom_in_rounded,
                      size: isCompact ? 13 : 16,
                      color: Colors.white,
                    ),
                    if (!isCompact) ...[
                      const SizedBox(width: 4),
                      const Text(
                        'Zoom',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _resolvedUrl() {
    final raw = widget.url.trim();
    if (raw.isEmpty) return raw;
    if (isChapterImageUrl(raw)) {
      return raw.startsWith('/') ? '$baseUrl$raw' : raw;
    }
    final id = extractDriveFileId(raw);
    if (id == null || id.isEmpty) {
      if (raw.startsWith('/')) return '$baseUrl$raw';
      return isApiImageUrl(raw) ? raw : resolveDriveImageUrl(raw, thumbWidth: widget.thumbWidth);
    }
    return switch (_fallbackStep) {
      0 => buildApiImageUrl(id, thumbWidth: widget.thumbWidth),
      1 => buildDriveThumbnailUrl(id, thumbWidth: widget.thumbWidth),
      _ => buildDriveViewUrl(id),
    };
  }

  Widget _loadingBox() {
    final elapsed = _loadStartTime != null
        ? DateTime.now().difference(_loadStartTime!).inSeconds
        : 0;
    final isStuck = elapsed > 5;

    return Container(
      height: widget.height ?? 120,
      width: widget.width,
      alignment: Alignment.center,
      color: AppColors.surfaceMuted,
      child: isStuck
          ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(height: 8),
                Text(
                  'Loading image... (${elapsed}s)',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            )
          : const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
    );
  }

  Widget _errorBox() {
    return Container(
      height: widget.height ?? 120,
      width: widget.width,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        border: Border.all(
          color: Colors.grey.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.image_not_supported_outlined, size: 28, color: Colors.grey),
          SizedBox(height: 6),
          Text('Image unavailable', style: TextStyle(fontSize: 12, color: Colors.grey)),
        ],
      ),
    );
  }
}

Widget buildFastReviewImage(String rawUrl, {String? zoomTitle}) {
  return FastNetworkImage(
    url: rawUrl,
    width: double.infinity,
    fit: BoxFit.contain,
    thumbWidth: 1200,
    borderRadius: BorderRadius.circular(AppRadii.md),
    enableZoom: true,
    showZoomBadge: true,
    zoomTitle: zoomTitle ?? 'Review Diagram',
  );
}

Future<void> warmImageCacheUrls(
  Iterable<String> rawUrls, {
  int thumbWidth = 900,
  int maxItems = 8,
}) async {
  final headers = <String, String>{};

  final seen = <String>{};
  for (final raw in rawUrls) {
    final resolved = resolveDriveImageUrl(raw, thumbWidth: thumbWidth);
    if (resolved.isEmpty || !seen.add(resolved)) continue;
    try {
      if (isApiImageUrl(resolved)) {
        final res = await ResilientHttpClient.instance.get(
          Uri.parse(resolved),
          headers: headers.isEmpty ? null : headers,
          timeout: const Duration(seconds: 12),
          retries: 1,
        );
        if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
          _FastNetworkImageState._putMemoryCache(resolved, res.bodyBytes);
          try {
            await _FastNetworkImageState._diskCache.putFile(resolved, res.bodyBytes);
          } catch (_) {}
        }
      } else {
        await DefaultCacheManager().getSingleFile(resolved);
      }
    } catch (_) {}
    if (seen.length >= maxItems) break;
  }
}
