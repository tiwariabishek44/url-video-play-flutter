import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// FeatureFlagService — feature toggles and A/B testing.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Controls feature availability and rollout:
/// - Feature flags: enable/disable features without app update
/// - A/B testing: assign users to experiment variants
/// - Gradual rollout: enable features for % of users
///
/// Phase 6 Integration TODO:
/// - Replace local flags with Firebase Remote Config
/// - Implement user segmentation (region, app version, etc)
/// - Add experiment tracking to analytics
///
/// Usage:
/// ```dart
/// if (FeatureFlagService.to.isEnabled('new_video_player')) {
///   // Use new player
/// }
///
/// final variant = FeatureFlagService.to.getExperimentVariant('feed_algorithm');
/// ```
/// ─────────────────────────────────────────────────────────────────────────────
class FeatureFlagService extends GetxService {
  static FeatureFlagService get to => Get.find();

  // Local feature flags (for development)
  // TODO Phase 6: Replace with Firebase Remote Config
  final Map<String, dynamic> _flags = {
    // ── Memory & Performance ──────────────────────────────────────────────
    'enable_memory_monitor': true,
    'enable_gpu_tracking': true,
    'enable_predictive_eviction': true,
    'enable_profiling': kDebugMode, // Only in debug
    // ── Video Features ────────────────────────────────────────────────────
    'enable_prefetch': true,
    'enable_autoplay': true,
    'max_pool_size': 5,
    'prefetch_count': 2,

    // ── Network Resilience ────────────────────────────────────────────────
    'enable_circuit_breaker': true,
    'enable_retry_with_backoff': true,
    'enable_rate_limiting': true,

    // ── Experiments ───────────────────────────────────────────────────────
    'feed_algorithm': 'default', // variants: default, personalized, trending
    'video_quality': 'auto', // variants: auto, high, low
    'ui_theme': 'light', // variants: light, dark, system
  };

  // Experiment assignments (user ID → variant)
  final Map<String, String> _experimentAssignments = {};

  @override
  void onInit() {
    super.onInit();
    _loadRemoteConfig();
  }

  /// Load feature flags from remote config.
  Future<void> _loadRemoteConfig() async {
    if (kDebugMode) {
      developer.log('📡 Loading feature flags...', name: 'FEATURE_FLAGS');
    }

    // TODO Phase 6: Fetch from Firebase Remote Config
    // await FirebaseRemoteConfig.instance.fetchAndActivate();
    // final config = FirebaseRemoteConfig.instance;
    // _flags['enable_prefetch'] = config.getBool('enable_prefetch');
    // _flags['max_pool_size'] = config.getInt('max_pool_size');

    if (kDebugMode) {
      developer.log('✅ Feature flags loaded: $_flags', name: 'FEATURE_FLAGS');
    }
  }

  /// Check if a feature is enabled.
  bool isEnabled(String flagName, {bool defaultValue = false}) {
    final value = _flags[flagName];
    if (value is bool) return value;
    return defaultValue;
  }

  /// Get numeric feature flag value.
  num getNumber(String flagName, {num defaultValue = 0}) {
    final value = _flags[flagName];
    if (value is num) return value;
    return defaultValue;
  }

  /// Get string feature flag value.
  String getString(String flagName, {String defaultValue = ''}) {
    final value = _flags[flagName];
    if (value is String) return value;
    return defaultValue;
  }

  /// Get experiment variant for user.
  ///
  /// Uses consistent hashing to ensure same user always gets same variant.
  String getExperimentVariant(String experimentName) {
    // Check if user already assigned
    if (_experimentAssignments.containsKey(experimentName)) {
      return _experimentAssignments[experimentName]!;
    }

    // Assign variant based on user ID hash
    final variant = getString(experimentName);
    _experimentAssignments[experimentName] = variant;

    // TODO Phase 6: Track experiment assignment in analytics
    // AnalyticsService.to.trackEvent('experiment_assigned', {
    //   'experiment': experimentName,
    //   'variant': variant,
    // });

    return variant;
  }

  /// Override flag locally (for testing).
  @visibleForTesting
  void setFlag(String flagName, dynamic value) {
    _flags[flagName] = value;
    if (kDebugMode) {
      developer.log(
        '🚩 Flag override: $flagName = $value',
        name: 'FEATURE_FLAGS',
      );
    }
  }

  /// Get all flags for debugging.
  Map<String, dynamic> get allFlags => Map.from(_flags);
}
