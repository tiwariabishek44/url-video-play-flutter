import 'dart:developer' show Timeline;

import 'package:flutter/foundation.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// PerformanceProfiler — Timeline markers for critical path profiling.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Adds Timeline events for Flutter DevTools performance profiling:
/// - Video loading: Measure time from tap to first frame
/// - Feed fetch: Measure API latency and JSON parsing
/// - Pool operations: Measure acquire/release latency
/// - Prefetch: Measure prefetch queue processing time
///
/// Usage:
/// ```dart
/// PerformanceProfiler.startEvent('feed_fetch');
/// final data = await api.fetchFeed();
/// PerformanceProfiler.endEvent('feed_fetch');
/// ```
///
/// View in DevTools → Performance → Timeline
/// ─────────────────────────────────────────────────────────────────────────────
class PerformanceProfiler {
  // Disable profiling in release mode to avoid overhead
  static const bool _enabled = kDebugMode || kProfileMode;

  /// Start a performance event.
  ///
  /// [name] - Unique event name (e.g., 'video_load', 'feed_fetch')
  /// [arguments] - Optional metadata (e.g., {'video_id': '123'})
  static void startEvent(String name, [Map<String, dynamic>? arguments]) {
    if (!_enabled) return;

    Timeline.startSync(name, arguments: arguments);
  }

  /// End a performance event.
  ///
  /// Must be called after corresponding startEvent() call.
  static void endEvent(String name) {
    if (!_enabled) return;

    Timeline.finishSync();
  }

  /// Async event wrapper — automatically times async operation.
  ///
  /// Example:
  /// ```dart
  /// final data = await PerformanceProfiler.timeAsync(
  ///   'api_call',
  ///   () => api.fetchData(),
  ///   arguments: {'endpoint': '/feed'},
  /// );
  /// ```
  static Future<T> timeAsync<T>(
    String name,
    Future<T> Function() operation, {
    Map<String, dynamic>? arguments,
  }) async {
    if (!_enabled) {
      return operation();
    }

    startEvent(name, arguments);
    try {
      final result = await operation();
      return result;
    } finally {
      endEvent(name);
    }
  }

  /// Synchronous event wrapper — automatically times sync operation.
  ///
  /// Example:
  /// ```dart
  /// final result = PerformanceProfiler.timeSync(
  ///   'json_parse',
  ///   () => jsonDecode(data),
  /// );
  /// ```
  static T timeSync<T>(
    String name,
    T Function() operation, {
    Map<String, dynamic>? arguments,
  }) {
    if (!_enabled) {
      return operation();
    }

    startEvent(name, arguments);
    try {
      return operation();
    } finally {
      endEvent(name);
    }
  }

  /// Flow event — track operations across async boundaries.
  ///
  /// Useful for tracking video from tap → load → play → display.
  ///
  /// Example:
  /// ```dart
  /// final flowId = PerformanceProfiler.startFlow('video_pipeline');
  /// await loadVideo();
  /// PerformanceProfiler.stepFlow('video_loaded', flowId);
  /// await playVideo();
  /// PerformanceProfiler.endFlow('video_playing', flowId);
  /// ```
  static int startFlow(String name, [Map<String, dynamic>? arguments]) {
    if (!_enabled) return 0;

    final flowId = DateTime.now().microsecondsSinceEpoch;
    // Use instant event as simplified flow tracking
    instantEvent('${name}_start', {
      ...?arguments,
      'flow_id': flowId,
    });
    return flowId;
  }

  /// Step in flow event — mark intermediate checkpoint.
  static void stepFlow(
    String name,
    int flowId, [
    Map<String, dynamic>? arguments,
  ]) {
    if (!_enabled) return;

    instantEvent('${name}_step', {
      ...?arguments,
      'flow_id': flowId,
    });
  }

  /// End flow event — mark completion.
  static void endFlow(
    String name,
    int flowId, [
    Map<String, dynamic>? arguments,
  ]) {
    if (!_enabled) return;

    instantEvent('${name}_end', {
      ...?arguments,
      'flow_id': flowId,
    });
  }

  /// Instant event — mark a point in time (no duration).
  ///
  /// Useful for logging state changes, thresholds, or triggers.
  static void instantEvent(String name, [Map<String, dynamic>? arguments]) {
    if (!_enabled) return;

    Timeline.instantSync(name, arguments: arguments);
  }
}
