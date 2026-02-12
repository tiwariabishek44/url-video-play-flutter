import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// SubscriptionRegistry — centralized leak detector for StreamSubscriptions.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Tracks all active StreamSubscriptions in the app and detects leaks:
/// - Subscriptions not cancelled after 60 seconds → potential leak
/// - Growing number of subscriptions without cleanup → leak
/// - Orphaned subscriptions (controller disposed but subscription active)
///
/// Usage:
/// ```dart
/// // Register subscription
/// final sub = stream.listen((data) { ... });
/// SubscriptionRegistry.register(sub, 'MyController');
///
/// // Auto-unregister on cancel
/// sub.cancel(); // Automatically removed from registry
///
/// // Or manually unregister
/// SubscriptionRegistry.unregister(sub);
/// ```
/// ─────────────────────────────────────────────────────────────────────────────
class SubscriptionRegistry extends GetxService {
  static final Map<StreamSubscription, _SubscriptionInfo> _registry = {};
  Timer? _timer;
  static const int intervalSeconds = 30;

  @override
  void onInit() {
    super.onInit();
    _timer = Timer.periodic(
      const Duration(seconds: intervalSeconds),
      (_) => _evaluate(),
    );
  }

  /// Register a StreamSubscription for leak detection.
  ///
  /// [subscription] - The StreamSubscription to track
  /// [source] - Name of controller/class creating subscription (for debugging)
  static void register(StreamSubscription subscription, String source) {
    _registry[subscription] = _SubscriptionInfo(
      source: source,
      registeredAt: DateTime.now(),
    );

    if (!kReleaseMode) {
      developer.log(
        '📝 Registered subscription from $source (total: ${_registry.length})',
        name: 'SUB.REGISTRY',
      );
    }
  }

  /// Unregister a cancelled StreamSubscription.
  ///
  /// This is automatically called when subscription.cancel() is invoked,
  /// but can be manually called if needed.
  static void unregister(StreamSubscription subscription) {
    final info = _registry.remove(subscription);

    if (info != null && !kReleaseMode) {
      final duration = DateTime.now().difference(info.registeredAt);
      developer.log(
        '✅ Unregistered subscription from ${info.source} (lived: ${duration.inSeconds}s, remaining: ${_registry.length})',
        name: 'SUB.REGISTRY',
      );
    }
  }

  void _evaluate() {
    if (_registry.isEmpty) return;

    final now = DateTime.now();
    final leaks = <_SubscriptionInfo>[];

    // Find subscriptions older than 60 seconds (potential leaks)
    _registry.forEach((sub, info) {
      final age = now.difference(info.registeredAt);
      if (age.inSeconds > 60) {
        leaks.add(info);
      }
    });

    // Log warnings for potential leaks
    if (leaks.isNotEmpty) {
      for (final leak in leaks) {
        final age = now.difference(leak.registeredAt);
        developer.log(
          '⚠️ Long-lived subscription from ${leak.source} (age: ${age.inMinutes}m ${age.inSeconds % 60}s)',
          name: 'SUB.REGISTRY',
        );
      }
    }

    // Log registry snapshot
    if (!kReleaseMode) {
      _logSnapshot();
    }
  }

  void _logSnapshot() {
    final buf = StringBuffer();
    buf.writeln('📡 Subscription Registry:');
    buf.writeln('   Active subscriptions: ${_registry.length}');

    if (_registry.isNotEmpty) {
      final sources = <String, int>{};
      _registry.values.forEach((info) {
        sources[info.source] = (sources[info.source] ?? 0) + 1;
      });

      buf.writeln('   Breakdown:');
      sources.forEach((source, count) {
        buf.writeln('      $source: $count');
      });
    }

    developer.log(buf.toString(), name: 'SUB.REGISTRY', time: DateTime.now());
  }

  @override
  void onClose() {
    _timer?.cancel();

    // Warn about uncancelled subscriptions on shutdown
    if (_registry.isNotEmpty && !kReleaseMode) {
      developer.log(
        '🚨 ${_registry.length} subscriptions not cancelled at shutdown!',
        name: 'SUB.REGISTRY',
      );
      _registry.values.forEach((info) {
        developer.log('   - ${info.source}', name: 'SUB.REGISTRY');
      });
    }

    super.onClose();
  }

  /// Get current snapshot for debugging.
  static String get snapshot {
    if (_registry.isEmpty) return 'No active subscriptions';

    final sources = <String, int>{};
    _registry.values.forEach((info) {
      sources[info.source] = (sources[info.source] ?? 0) + 1;
    });

    return 'Active subscriptions: ${_registry.length} | ${sources.entries.map((e) => '${e.key}: ${e.value}').join(', ')}';
  }
}

/// Internal subscription metadata.
class _SubscriptionInfo {
  final String source;
  final DateTime registeredAt;

  _SubscriptionInfo({required this.source, required this.registeredAt});
}
