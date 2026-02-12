import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io' show ProcessInfo;

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:video_play_url/core/debug/scroll_performance_tracker.dart';
import 'package:video_play_url/core/platform/gpu_memory_channel.dart';
import 'package:video_play_url/features/video/controllers/video_player_pool.dart';

/// Memory pressure levels — drive pool sizing and prefetch policy.
enum MemoryPressure { nominal, gentle, elevated, critical }

/// ─────────────────────────────────────────────────────────────────────────────
/// MemoryMonitor — reactive memory pressure system.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Polls RSS every [intervalSeconds] and computes a [MemoryPressure] level.
/// Other systems (pool, prefetch) observe [pressure] and self-throttle.
///
/// Thresholds (MB):
///   nominal  → < 150 MB
///   gentle   → 150-180 MB → gradual cleanup (1 controller every 5s)
///   elevated → 180–250 MB → pool shrinks to 3, prefetch reduces
///   critical → > 250 MB   → pool shrinks to 2, prefetch disabled,
///                            evicts non-active players
/// ─────────────────────────────────────────────────────────────────────────────
class MemoryMonitor extends GetxService {
  Timer? _timer;
  Timer? _gentleEvictTimer;
  static const int intervalSeconds = 3;

  /// Reactive pressure level — observe with `Obx` or `.listen()`.
  final Rx<MemoryPressure> pressure = MemoryPressure.nominal.obs;

  /// Current RSS in bytes (for debug display).
  int get currentRssBytes => _lastRss;
  int _lastRss = 0;

  /// Current GPU memory in bytes.
  int get currentGpuBytes => _lastGpu;
  int _lastGpu = 0;

  /// Combined memory (RSS + GPU).
  int get totalMemoryBytes => _lastRss + _lastGpu;

  // ── Thresholds (bytes) ──────────────────────────────────────────────────
  static const int _gentleThreshold = 150 * 1024 * 1024; // 150 MB
  static const int _elevatedThreshold = 180 * 1024 * 1024; // 180 MB
  static const int _criticalThreshold = 250 * 1024 * 1024; // 250 MB

  // GPU memory thresholds
  static const int _gpuGentleThreshold = 100 * 1024 * 1024; // 100 MB
  static const int _gpuElevatedThreshold = 150 * 1024 * 1024; // 150 MB

  // ── Predictive Pressure Detection ───────────────────────────────────────
  static const int _windowSize = 10; // Track last 10 samples
  static const int _growthThresholdBytesPerSec = 5 * 1024 * 1024; // 5 MB/s

  final List<_MemorySample> _memoryWindow = [];
  bool _predictiveEvictionTriggered = false;

  @override
  void onInit() {
    super.onInit();
    _timer = Timer.periodic(
      const Duration(seconds: intervalSeconds),
      (_) => _evaluate(),
    );
  }

  void _evaluate() {
    _lastRss = ProcessInfo.currentRss;

    // Query GPU memory asynchronously (non-blocking)
    _queryGpuMemory();

    final prev = pressure.value;
    final totalMemory = totalMemoryBytes;
    final now = DateTime.now();

    // ── Predictive Pressure Detection ──────────────────────────────────────
    _memoryWindow.add(_MemorySample(totalMemory, now));
    if (_memoryWindow.length > _windowSize) {
      _memoryWindow.removeAt(0);
    }

    // Calculate growth rate if we have enough samples
    if (_memoryWindow.length >= 3) {
      final oldest = _memoryWindow.first;
      final latest = _memoryWindow.last;
      final elapsedSeconds =
          latest.timestamp.difference(oldest.timestamp).inMilliseconds / 1000.0;

      if (elapsedSeconds > 0) {
        final growthRate = (latest.bytes - oldest.bytes) / elapsedSeconds;

        // Trigger preemptive eviction if growing rapidly
        if (growthRate > _growthThresholdBytesPerSec &&
            !_predictiveEvictionTriggered &&
            pressure.value == MemoryPressure.nominal) {
          _predictiveEvictionTriggered = true;
          _predictiveEvict(growthRate);

          if (!kReleaseMode) {
            developer.log(
              '🔮 Predictive eviction: ${_formatMB(growthRate.toInt())}/s growth detected',
              name: 'SYS.MEM.PREDICT',
              time: now,
            );
          }
        } else if (growthRate <= _growthThresholdBytesPerSec) {
          // Reset flag when growth stabilizes
          _predictiveEvictionTriggered = false;
        }
      }
    }

    // Determine pressure level with 3-tier system (RSS + GPU combined)
    // Also check GPU-only thresholds for texture OOM prevention
    if (totalMemory > _criticalThreshold || _lastGpu > _gpuElevatedThreshold) {
      pressure.value = MemoryPressure.critical;
    } else if (totalMemory > _elevatedThreshold ||
        _lastGpu > _gpuGentleThreshold) {
      pressure.value = MemoryPressure.elevated;
    } else if (totalMemory > _gentleThreshold) {
      pressure.value = MemoryPressure.gentle;
    } else {
      pressure.value = MemoryPressure.nominal;
    }

    // ── Proactive cleanup based on pressure ────────────────────────────────

    // Gentle: Start gradual eviction (1 controller every 5s)
    if (pressure.value == MemoryPressure.gentle &&
        prev != MemoryPressure.gentle) {
      _startGentleEviction();
    } else if (pressure.value != MemoryPressure.gentle &&
        _gentleEvictTimer != null) {
      _stopGentleEviction();
    }

    // Elevated: Immediate shrink to 3 controllers
    if (pressure.value == MemoryPressure.elevated &&
        prev != MemoryPressure.elevated) {
      _elevatedEvict();
    }

    // Critical: Emergency shrink to 2 controllers
    if (pressure.value == MemoryPressure.critical &&
        prev != MemoryPressure.critical) {
      _emergencyEvict();
    }

    // Debug logging (skip in release)
    if (!kReleaseMode) {
      _logSnapshot();
    }
  }

  /// Query GPU memory asynchronously (non-blocking).
  Future<void> _queryGpuMemory() async {
    try {
      _lastGpu = await GpuMemoryChannel.getGpuMemoryBytes();
    } catch (e) {
      // Platform doesn't support GPU memory tracking
      _lastGpu = 0;
    }
  }

  /// Predictive eviction — preemptively shrink pool when rapid growth detected.
  void _predictiveEvict(double growthRate) {
    try {
      final pool = Get.find<VideoPlayerPool>();

      // Shrink to 4 controllers preemptively (before hitting gentle threshold)
      if (pool.poolSize > 4) {
        pool.shrinkTo(4);
        if (!kReleaseMode) {
          developer.log(
            '⚠️ Predictive pool shrink: ${pool.poolSize} → 4 (growth: ${_formatMB(growthRate.toInt())}/s)',
            name: 'SYS.MEM.PREDICT',
          );
        }
      }
    } catch (_) {}
  }

  /// Start gentle eviction: release 1 non-active controller every 5s.
  void _startGentleEviction() {
    _stopGentleEviction(); // Clear any existing timer
    _gentleEvictTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _gentleEvict(),
    );
    developer.log('💨 GENTLE mode — gradual cleanup started', name: 'SYS.MEM');
  }

  /// Stop gentle eviction timer.
  void _stopGentleEviction() {
    _gentleEvictTimer?.cancel();
    _gentleEvictTimer = null;
  }

  /// Release 1 non-active controller.
  void _gentleEvict() {
    try {
      final pool = Get.find<VideoPlayerPool>();
      if (pool.poolSize > 1) {
        pool.shrinkTo(pool.poolSize - 1);
        developer.log(
          '💨 Gentle evict: ${pool.poolSize} controllers',
          name: 'SYS.MEM',
        );
      }
    } catch (_) {}
  }

  /// Shrink pool to 3 on elevated pressure.
  void _elevatedEvict() {
    try {
      final pool = Get.find<VideoPlayerPool>();
      pool.shrinkTo(3);
      developer.log('⚠️ ELEVATED — pool shrunk to 3', name: 'SYS.MEM');
    } catch (_) {}
  }

  /// Force-evict all non-active players when entering critical.
  void _emergencyEvict() {
    try {
      final pool = Get.find<VideoPlayerPool>();
      pool.shrinkTo(2); // keep only 2 (active + 1 buffer)
      developer.log('🚨 CRITICAL MEMORY — pool shrunk to 2', name: 'SYS.MEM');
    } catch (_) {}
  }

  void _logSnapshot() {
    final buf = StringBuffer();
    buf.writeln(
      '📊 [RAM] ${_formatMB(_lastRss)} | GPU: ${_formatMB(_lastGpu)} | Total: ${_formatMB(totalMemoryBytes)} | ${pressure.value.name}',
    );
    _printPoolStats(buf);
    _printPerfStats(buf);
    developer.log(buf.toString(), name: 'SYS.MEM', time: DateTime.now());
  }

  void _printPoolStats(StringBuffer buf) {
    try {
      final pool = Get.find<VideoPlayerPool>();
      buf.writeln('🎬 POOL: ${pool.poolSize}/${pool.maxSize} players active');
    } catch (_) {
      buf.writeln('🎬 POOL: Not Initialized');
    }
  }

  void _printPerfStats(StringBuffer buf) {
    try {
      final perf = Get.find<ScrollPerformanceTracker>();
      buf.write(perf.snapshot);
    } catch (_) {
      // Tracker not initialized yet
    }
  }

  String _formatMB(int bytes) {
    if (bytes <= 0) return '0 MB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  void onClose() {
    _timer?.cancel();
    _gentleEvictTimer?.cancel();
    _memoryWindow.clear();
    super.onClose();
  }
}

/// Memory sample for predictive pressure detection.
class _MemorySample {
  final int bytes;
  final DateTime timestamp;

  _MemorySample(this.bytes, this.timestamp);
}
