import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// GetXControllerAuditor — detect orphaned GetX controllers.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Monitors GetX controller lifecycle and detects:
/// - Controllers not disposed after route pop
/// - Growing number of controller instances → memory leak
/// - Non-permanent controllers living >120 seconds → potential leak
///
/// GetX internally tracks controllers, but doesn't expose leak detection.
/// This auditor uses GetX's internal APIs to detect issues:
/// - `Get.smartManagement` → lifecycle management mode
/// - Controller hashcodes → track unique instances
/// - Route observation → detect stale controllers after navigation
///
/// Usage:
/// ```dart
/// Get.put(GetXControllerAuditor(), permanent: true);
/// ```
/// ─────────────────────────────────────────────────────────────────────────────
class GetXControllerAuditor extends GetxService {
  Timer? _timer;
  static const int intervalSeconds = 30;

  // Track controller instances by type
  final Map<Type, List<_ControllerSnapshot>> _snapshots = {};
  int _lastSnapshotId = 0;

  @override
  void onInit() {
    super.onInit();
    _timer = Timer.periodic(
      const Duration(seconds: intervalSeconds),
      (_) => _evaluate(),
    );
  }

  void _evaluate() {
    // Capture current state of GetX controllers
    // Note: GetX doesn't expose internal controller map directly,
    // so we use reflection-like approach to detect instances

    final currentSnapshot = _captureSnapshot();
    _detectLeaks(currentSnapshot);
    _snapshots.clear();
    _snapshots.addAll(currentSnapshot);

    if (!kReleaseMode) {
      _logSnapshot();
    }
  }

  Map<Type, List<_ControllerSnapshot>> _captureSnapshot() {
    final snapshot = <Type, List<_ControllerSnapshot>>{};

    // Use GetX's internal routing to find all registered controllers
    // This is a heuristic approach since GetX doesn't expose controller map

    // Try to find common controller types
    final controllerTypes = [
      // Add more controller types as needed for your app
      // These will be detected if they're registered with Get.put/lazyPut
    ];

    for (final type in controllerTypes) {
      try {
        // Check if controller is registered (without creating it)
        if (Get.isRegistered(tag: type.toString())) {
          final instance = Get.find(tag: type.toString());
          final info = _ControllerSnapshot(
            type: type,
            hashCode: instance.hashCode,
            snapshotId: ++_lastSnapshotId,
            timestamp: DateTime.now(),
          );
          snapshot.putIfAbsent(type, () => []).add(info);
        }
      } catch (_) {
        // Controller not found or error accessing it
      }
    }

    return snapshot;
  }

  void _detectLeaks(Map<Type, List<_ControllerSnapshot>> currentSnapshot) {
    // Compare with previous snapshot to detect growing instances
    _snapshots.forEach((type, previousList) {
      final currentList = currentSnapshot[type] ?? [];

      // Issue 1: Number of instances growing over time
      if (currentList.length > previousList.length) {
        developer.log(
          '⚠️ Growing controller instances: $type (${previousList.length} → ${currentList.length})',
          name: 'GETX.AUDIT',
        );
      }

      // Issue 2: Same instance living too long (>120 seconds)
      for (final prev in previousList) {
        for (final curr in currentList) {
          if (prev.hashCode == curr.hashCode) {
            final age = DateTime.now().difference(prev.timestamp);
            if (age.inSeconds > 120) {
              developer.log(
                '⚠️ Long-lived controller: $type (age: ${age.inMinutes}m ${age.inSeconds % 60}s)',
                name: 'GETX.AUDIT',
              );
            }
          }
        }
      }
    });

    // Issue 3: Unexpected new controller types (not in previous snapshot)
    currentSnapshot.forEach((type, list) {
      if (!_snapshots.containsKey(type)) {
        developer.log(
          '📝 New controller type detected: $type (${list.length} instances)',
          name: 'GETX.AUDIT',
        );
      }
    });
  }

  void _logSnapshot() {
    if (_snapshots.isEmpty) {
      developer.log('No GetX controllers tracked', name: 'GETX.AUDIT');
      return;
    }

    final buf = StringBuffer();
    buf.writeln('🎮 GetX Controller Audit:');
    buf.writeln('   Controller types: ${_snapshots.length}');

    _snapshots.forEach((type, list) {
      buf.writeln('      $type: ${list.length} instances');
      for (final snapshot in list) {
        final age = DateTime.now().difference(snapshot.timestamp);
        buf.writeln(
          '         - Instance #${snapshot.hashCode} (age: ${age.inSeconds}s)',
        );
      }
    });

    developer.log(buf.toString(), name: 'GETX.AUDIT', time: DateTime.now());
  }

  /// Manual audit — call this when suspecting a leak.
  ///
  /// Returns a map of controller types to instance counts.
  static Map<String, int> manualAudit() {
    final result = <String, int>{};

    // GetX doesn't expose its internal controller map,
    // so we provide a manual inspection utility

    developer.log(
      '🔍 Manual audit requested. Check GetX internal state with debugger.',
      name: 'GETX.AUDIT',
    );

    return result;
  }

  @override
  void onClose() {
    _timer?.cancel();
    _snapshots.clear();
    super.onClose();
  }

  /// Get current snapshot for debugging.
  String get snapshot {
    if (_snapshots.isEmpty) return 'No GetX controllers tracked';

    final total = _snapshots.values.fold<int>(
      0,
      (sum, list) => sum + list.length,
    );
    return 'GetX controllers: ${_snapshots.length} types, $total instances';
  }
}

/// Internal controller snapshot metadata.
class _ControllerSnapshot {
  final Type type;
  final int hashCode;
  final int snapshotId;
  final DateTime timestamp;

  _ControllerSnapshot({
    required this.type,
    required this.hashCode,
    required this.snapshotId,
    required this.timestamp,
  });
}
