import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:get/get.dart';

/// Network quality tiers — drive video quality, prefetch, and image resolution.
enum NetworkQuality { offline, poor, moderate, good, excellent }

/// ─────────────────────────────────────────────────────────────────────────────
/// ConnectivityService — reactive network state for adaptive streaming.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Listens to `connectivity_plus` for connection type changes and provides
/// a [quality] signal that other systems can observe:
///   - PrefetchScheduler: reduce/disable prefetch on mobile
///   - VideoPlayerPool: (future) select HLS variant
///   - Image loading: reduce resolution on slow networks
/// ─────────────────────────────────────────────────────────────────────────────
class ConnectivityService extends GetxService {
  final networkType = 'wifi'.obs; // 'wifi' | 'mobile' | 'none'
  final effectiveBandwidthMbps = 10.0.obs;

  /// Derived quality tier.
  final Rx<NetworkQuality> quality = NetworkQuality.good.obs;

  StreamSubscription<List<ConnectivityResult>>? _subscription;

  @override
  void onInit() {
    super.onInit();
    // Initial check
    Connectivity().checkConnectivity().then(_handleResults);
    // Listen for changes
    _subscription = Connectivity().onConnectivityChanged.listen(_handleResults);
  }

  void _handleResults(List<ConnectivityResult> results) {
    if (results.isEmpty || results.contains(ConnectivityResult.none)) {
      _updateState(type: 'none', bandwidth: 0);
    } else if (results.contains(ConnectivityResult.wifi) ||
        results.contains(ConnectivityResult.ethernet)) {
      _updateState(type: 'wifi', bandwidth: 20.0);
    } else if (results.contains(ConnectivityResult.mobile)) {
      _updateState(type: 'mobile', bandwidth: 3.0);
    } else {
      // VPN, bluetooth, other — assume moderate
      _updateState(type: 'other', bandwidth: 5.0);
    }
  }

  void _updateState({required String type, required double bandwidth}) {
    networkType.value = type;
    effectiveBandwidthMbps.value = bandwidth;
    _computeQuality();
  }

  void _computeQuality() {
    final bw = effectiveBandwidthMbps.value;
    if (networkType.value == 'none' || bw <= 0) {
      quality.value = NetworkQuality.offline;
    } else if (bw < 1.5) {
      quality.value = NetworkQuality.poor;
    } else if (bw < 5.0) {
      quality.value = NetworkQuality.moderate;
    } else if (bw < 15.0) {
      quality.value = NetworkQuality.good;
    } else {
      quality.value = NetworkQuality.excellent;
    }
  }

  /// Manual override — e.g., from a native bandwidth estimator.
  void update({required String type, required double bandwidthMbps}) {
    _updateState(type: type, bandwidth: bandwidthMbps);
  }

  bool get isOnMobileData => networkType.value == 'mobile';
  bool get isOffline => quality.value == NetworkQuality.offline;

  @override
  void onClose() {
    _subscription?.cancel();
    super.onClose();
  }
}
