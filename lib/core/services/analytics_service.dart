import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// AnalyticsService — telemetry and event tracking.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Tracks user behavior and app performance metrics:
/// - User events: video_play, feed_scroll, tab_switch
/// - Performance events: memory_pressure_elevated, video_buffer_stall
/// - Error events: video_load_failed, api_error
///
/// Phase 6 Integration TODO:
/// - Replace debug logs with Firebase Analytics
/// - Add Mixpanel/Amplitude for product analytics
/// - Implement proper event schemas
///
/// Usage:
/// ```dart
/// AnalyticsService.to.trackEvent('video_play', {'video_id': '123'});
/// AnalyticsService.to.trackPerformance('feed_load_time', 850);
/// AnalyticsService.to.trackError('api_error', error);
/// ```
/// ─────────────────────────────────────────────────────────────────────────────
class AnalyticsService extends GetxService {
  static AnalyticsService get to => Get.find();

  // Session tracking
  final _sessionStart = DateTime.now();
  int _eventCount = 0;

  /// Track user event (clicks, interactions, navigation).
  void trackEvent(String eventName, [Map<String, dynamic>? parameters]) {
    _eventCount++;

    if (kDebugMode) {
      developer.log(
        '📊 Event: $eventName ${parameters != null ? parameters : ''}',
        name: 'ANALYTICS',
      );
    }

    // TODO Phase 6: Replace with Firebase Analytics
    // FirebaseAnalytics.instance.logEvent(
    //   name: eventName,
    //   parameters: parameters,
    // );
  }

  /// Track performance metric (latency, memory, FPS).
  void trackPerformance(String metricName, num value, [String? unit]) {
    if (kDebugMode) {
      developer.log(
        '⚡ Performance: $metricName = $value${unit ?? ''}',
        name: 'ANALYTICS.PERF',
      );
    }

    // TODO Phase 6: Send to Firebase Performance Monitoring
    // final metric = FirebasePerformance.instance.newCustomTrace(metricName);
    // metric.setMetric(metricName, value.toInt());
  }

  /// Track error/exception (non-fatal).
  void trackError(String errorName, dynamic error, [StackTrace? stackTrace]) {
    if (kDebugMode) {
      developer.log(
        '❌ Error: $errorName - $error',
        name: 'ANALYTICS.ERROR',
        error: error,
        stackTrace: stackTrace,
      );
    }

    // TODO Phase 6: Send to Firebase Crashlytics (non-fatal)
    // FirebaseCrashlytics.instance.recordError(error, stackTrace, fatal: false);
  }

  /// Track screen view (page navigation).
  void trackScreen(String screenName) {
    if (kDebugMode) {
      developer.log('🖥️ Screen: $screenName', name: 'ANALYTICS');
    }

    // TODO Phase 6: Firebase Analytics screen view
    // FirebaseAnalytics.instance.logScreenView(screenName: screenName);
  }

  /// Track video-specific analytics.
  void trackVideoEvent(
    String action,
    String videoId, [
    Map<String, dynamic>? extra,
  ]) {
    final params = {'video_id': videoId, 'action': action, ...?extra};
    trackEvent('video_$action', params);
  }

  /// Track memory pressure events.
  void trackMemoryEvent(String level, int rssBytes, int gpuBytes) {
    trackPerformance('memory_rss', rssBytes, 'B');
    trackPerformance('memory_gpu', gpuBytes, 'B');
    trackEvent('memory_pressure_$level', {
      'rss_mb': (rssBytes / (1024 * 1024)).toStringAsFixed(1),
      'gpu_mb': (gpuBytes / (1024 * 1024)).toStringAsFixed(1),
    });
  }

  /// Get session summary for debugging.
  String get sessionSummary {
    final duration = DateTime.now().difference(_sessionStart);
    return 'Session: ${duration.inMinutes}m ${duration.inSeconds % 60}s | '
        'Events: $_eventCount';
  }
}
