import 'dart:io';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:video_play_url/core/debug/performance_profiler.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// VideoCacheService — Manages local video files for instant playback.
/// ─────────────────────────────────────────────────────────────────────────────
class VideoCacheService {
  static final VideoCacheService _instance = VideoCacheService._internal();

  factory VideoCacheService() {
    return _instance;
  }

  VideoCacheService._internal();

  final BaseCacheManager _cacheManager = DefaultCacheManager();

  /// Retrieves a file from the cache if it exists, otherwise returns null.
  /// Does NOT trigger a download (blocking main thread is bad).
  Future<File?> getFileFromCache(String url) async {
    final fileInfo = await _cacheManager.getFileFromCache(url);
    return fileInfo?.file;
  }

  /// Background job: Downloads the video to the cache.
  /// For HLS (.m3u8), this is less effective without a proxy,
  /// but keeps the manifest hot.
  Future<void> preCache(String url) async {
    await PerformanceProfiler.timeAsync('video_precache', () async {
      try {
        await _cacheManager.downloadFile(url);
      } catch (e) {
        // Silent fail on pre-fetch errors
      }
    });
  }

  /// Checks if a URL is fully cached.
  Future<bool> isCached(String url) async {
    final info = await _cacheManager.getFileFromCache(url);
    return info != null;
  }
}
