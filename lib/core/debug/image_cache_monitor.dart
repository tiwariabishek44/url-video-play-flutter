import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:get/get.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// ImageCacheMonitor — track ImageCache hit rates and detect potential leaks.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Monitors Flutter's global ImageCache to detect:
/// - Low cache hit rates (<70%) → poor image key management
/// - Growing cache size without eviction → potential memory leaks
/// - Cache thrashing (frequent evictions) → undersized cache
///
/// Usage:
/// ```dart
/// Get.put(ImageCacheMonitor()); // Initialize in main.dart
/// ```
/// ─────────────────────────────────────────────────────────────────────────────
class ImageCacheMonitor extends GetxService {
  Timer? _timer;
  static const int intervalSeconds = 10;

  // ── Cache Stats ─────────────────────────────────────────────────────────────
  int _lastCurrentSize = 0;
  int _lastMaxSize = 0;
  int _lastSizeBytes = 0;
  int _lastMaxSizeBytes = 0;

  // Hit rate tracking
  int _lastLiveImages = 0;
  int _lastEvictions = 0;

  // Computed metrics
  double _hitRate = 0.0;
  double _utilizationPercent = 0.0;

  // Observables for UI
  final Rx<double> hitRate = 0.0.obs;
  final Rx<double> utilization = 0.0.obs;

  @override
  void onInit() {
    super.onInit();
    _timer = Timer.periodic(
      const Duration(seconds: intervalSeconds),
      (_) => _evaluate(),
    );
  }

  void _evaluate() {
    final cache = PaintingBinding.instance.imageCache;

    // Capture current stats
    final currentSize = cache.currentSize;
    final maxSize = cache.maximumSize;
    final sizeBytes = cache.currentSizeBytes;
    final maxSizeBytes = cache.maximumSizeBytes;
    final pendingImages = cache.pendingImageCount;
    final liveImages = cache.liveImageCount;

    // Calculate evictions (when currentSize drops significantly)
    final evictions = _lastCurrentSize > currentSize
        ? (_lastCurrentSize - currentSize)
        : 0;
    _lastEvictions += evictions;

    // Calculate cache hit rate (approximation)
    // High liveImages vs low currentSize indicates good reuse
    final totalRequests = liveImages + pendingImages;
    if (totalRequests > 0) {
      _hitRate = (liveImages / totalRequests) * 100.0;
      hitRate.value = _hitRate;
    }

    // Calculate utilization
    if (maxSizeBytes > 0) {
      _utilizationPercent = (sizeBytes / maxSizeBytes) * 100.0;
      utilization.value = _utilizationPercent;
    }

    // Detect issues
    _detectIssues(cache, evictions);

    // Update tracked values
    _lastCurrentSize = currentSize;
    _lastMaxSize = maxSize;
    _lastSizeBytes = sizeBytes;
    _lastMaxSizeBytes = maxSizeBytes;
    _lastLiveImages = liveImages;

    // Debug logging
    if (!kReleaseMode) {
      _logSnapshot(cache, evictions);
    }
  }

  void _detectIssues(ImageCache cache, int evictions) {
    // Issue 1: Low hit rate (<70%) → poor key management or cache too small
    if (_hitRate < 70.0 && _lastLiveImages > 10) {
      developer.log(
        '⚠️ Low ImageCache hit rate: ${_hitRate.toStringAsFixed(1)}% (<70%)',
        name: 'IMG.CACHE',
      );
    }

    // Issue 2: High utilization (>90%) → cache near capacity
    if (_utilizationPercent > 90.0) {
      developer.log(
        '⚠️ ImageCache nearly full: ${_utilizationPercent.toStringAsFixed(1)}%',
        name: 'IMG.CACHE',
      );
    }

    // Issue 3: Frequent evictions (>5 per interval) → cache thrashing
    if (evictions > 5) {
      developer.log(
        '⚠️ ImageCache thrashing: $evictions evictions in ${intervalSeconds}s',
        name: 'IMG.CACHE',
      );
    }

    // Issue 4: Growing cache without bound (utilization consistently >80%)
    if (_utilizationPercent > 80.0 &&
        _lastSizeBytes > _lastMaxSizeBytes * 0.8) {
      developer.log(
        '🚨 ImageCache growing unbounded: ${_formatBytes(_lastSizeBytes)}/${_formatBytes(_lastMaxSizeBytes)}',
        name: 'IMG.CACHE',
      );
    }
  }

  void _logSnapshot(ImageCache cache, int evictions) {
    final buf = StringBuffer();
    buf.writeln('🖼️ ImageCache:');
    buf.writeln('   Current: ${cache.currentSize}/${cache.maximumSize} images');
    buf.writeln(
      '   Memory: ${_formatBytes(cache.currentSizeBytes)}/${_formatBytes(cache.maximumSizeBytes)}',
    );
    buf.writeln('   Hit rate: ${_hitRate.toStringAsFixed(1)}%');
    buf.writeln('   Utilization: ${_utilizationPercent.toStringAsFixed(1)}%');
    buf.writeln(
      '   Live: ${cache.liveImageCount} | Pending: ${cache.pendingImageCount}',
    );
    buf.writeln('   Evictions: $evictions (total: $_lastEvictions)');
    developer.log(buf.toString(), name: 'IMG.CACHE', time: DateTime.now());
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(1)} MB';
  }

  @override
  void onClose() {
    _timer?.cancel();
    super.onClose();
  }

  /// Get current ImageCache snapshot for debugging.
  String get snapshot {
    return 'ImageCache: ${_lastCurrentSize}/$_lastMaxSize images | '
        '${_formatBytes(_lastSizeBytes)} | '
        'Hit: ${_hitRate.toStringAsFixed(1)}% | '
        'Util: ${_utilizationPercent.toStringAsFixed(1)}%';
  }
}
