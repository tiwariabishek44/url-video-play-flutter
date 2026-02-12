import 'dart:collection';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// ScrollPerformanceTracker — frame-timing + video-bind metrics.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Facebook-style performance instrumentation that captures:
///   1. Frame build duration → detects janky frames (>16ms)
///   2. Video bind time → time from pool.getOrCreate() to first frame rendered
///   3. Smoothness score → % of frames under 16ms budget
///
/// Debug-only: All tracking is disabled in release builds.
/// ─────────────────────────────────────────────────────────────────────────────
class ScrollPerformanceTracker extends GetxService {
  // ── Frame timing ──────────────────────────────────────────────────────
  /// Rolling window of frame durations (ms).
  final Queue<double> _frameDurations = Queue();
  static const int _windowSize = 120; // ~2 seconds at 60fps
  int _jankFrameCount = 0;
  int _totalFrameCount = 0;

  // ── Video bind timing ─────────────────────────────────────────────────
  /// postId → timestamp when getOrCreate() was called.
  final Map<String, int> _bindStartTimes = {};

  /// Recent bind durations (ms) for averaging.
  final Queue<int> _bindDurations = Queue();
  static const int _bindWindowSize = 20;

  @override
  void onInit() {
    super.onInit();
    if (kReleaseMode) return;

    SchedulerBinding.instance.addTimingsCallback(_onFrameTimings);
  }

  // ── Frame tracking ────────────────────────────────────────────────────

  void _onFrameTimings(List<FrameTiming> timings) {
    for (final timing in timings) {
      final buildMs = timing.buildDuration.inMicroseconds / 1000.0;
      final rasterMs = timing.rasterDuration.inMicroseconds / 1000.0;
      final totalMs = buildMs + rasterMs;

      _frameDurations.addLast(totalMs);
      if (_frameDurations.length > _windowSize) {
        _frameDurations.removeFirst();
      }

      _totalFrameCount++;
      if (totalMs > 16.67) {
        _jankFrameCount++;
      }
    }
  }

  /// Smoothness: fraction of frames under 16.67ms budget (0.0 → 1.0).
  double get smoothnessScore {
    if (_totalFrameCount == 0) return 1.0;
    return 1.0 - (_jankFrameCount / _totalFrameCount);
  }

  /// Average frame time in ms over the rolling window.
  double get avgFrameTimeMs {
    if (_frameDurations.isEmpty) return 0;
    return _frameDurations.reduce((a, b) => a + b) / _frameDurations.length;
  }

  /// P95 frame time in ms.
  double get p95FrameTimeMs {
    if (_frameDurations.isEmpty) return 0;
    final sorted = _frameDurations.toList()..sort();
    final idx = (sorted.length * 0.95).floor().clamp(0, sorted.length - 1);
    return sorted[idx];
  }

  // ── Video bind tracking ───────────────────────────────────────────────

  /// Call when a video controller creation starts.
  void onBindStart(String postId) {
    if (kReleaseMode) return;
    _bindStartTimes[postId] = DateTime.now().millisecondsSinceEpoch;
  }

  /// Call when a video controller is ready (initialized + first frame).
  void onBindComplete(String postId) {
    if (kReleaseMode) return;
    final startTime = _bindStartTimes.remove(postId);
    if (startTime == null) return;

    final duration = DateTime.now().millisecondsSinceEpoch - startTime;
    _bindDurations.addLast(duration);
    if (_bindDurations.length > _bindWindowSize) {
      _bindDurations.removeFirst();
    }
  }

  /// Average video bind time in ms.
  int get avgBindTimeMs {
    if (_bindDurations.isEmpty) return 0;
    return _bindDurations.reduce((a, b) => a + b) ~/ _bindDurations.length;
  }

  // ── Debug dump ────────────────────────────────────────────────────────

  /// Called by MemoryMonitor or debug overlay to get a formatted snapshot.
  String get snapshot {
    final buf = StringBuffer();
    buf.writeln('⏱️ SCROLL PERF:');
    buf.writeln(
      '   Smoothness: ${(smoothnessScore * 100).toStringAsFixed(1)}%',
    );
    buf.writeln('   Avg frame:  ${avgFrameTimeMs.toStringAsFixed(1)}ms');
    buf.writeln('   P95 frame:  ${p95FrameTimeMs.toStringAsFixed(1)}ms');
    buf.writeln('   Jank:       $_jankFrameCount / $_totalFrameCount frames');
    buf.writeln('   Bind avg:   ${avgBindTimeMs}ms');
    return buf.toString();
  }

  void logSnapshot() {
    if (kReleaseMode) return;
    developer.log(snapshot, name: 'PERF', time: DateTime.now());
  }

  @override
  void onClose() {
    SchedulerBinding.instance.removeTimingsCallback(_onFrameTimings);
    super.onClose();
  }
}
