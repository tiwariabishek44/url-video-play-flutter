import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:get/get.dart';
import 'package:video_play_url/core/debug/getx_controller_auditor.dart';
import 'package:video_play_url/core/debug/image_cache_monitor.dart';
import 'package:video_play_url/core/debug/memory_monitor.dart';
import 'package:video_play_url/core/debug/scroll_performance_tracker.dart';
import 'package:video_play_url/core/debug/subscription_registry.dart';
import 'package:video_play_url/core/network/connectivity_service.dart';
import 'package:video_play_url/core/services/analytics_service.dart';
import 'package:video_play_url/core/services/feature_flag_service.dart';
import 'package:video_play_url/core/state/optimistic_action_manager.dart';
import 'package:video_play_url/features/feed/controllers/prefetch_scheduler.dart';
import 'package:video_play_url/features/feed/controllers/scroll_state_manager.dart';
import 'package:video_play_url/features/feed/data/repositories/feed_repository_impl.dart';
import 'package:video_play_url/features/feed/domain/repositories/feed_repository.dart';
import 'package:video_play_url/features/splash/splash_controller.dart';
import 'package:video_play_url/features/video/controllers/playback_manager.dart';
import 'package:video_play_url/features/video/controllers/video_player_pool.dart';

/// Root-level bindings — lives for the entire app session.
///
/// Performance Optimization (Phase 5.1):
/// - Critical services: Eager initialization (Get.put)
/// - Non-critical services: Lazy initialization (Get.lazyPut)
/// - fenix: true → Auto-recreate if disposed
class InitialBindings extends Bindings {
  @override
  void dependencies() {
    // ── Phase 6: Analytics & Feature Flags (Eager) ───────────────────────
    Get.put(AnalyticsService(), permanent: true);
    Get.put(FeatureFlagService(), permanent: true);

    // ── Critical Services (Eager Initialization) ─────────────────────────
    // These services are needed immediately on app startup
    Get.put(ConnectivityService(), permanent: true);
    Get.put(VideoPlayerPool(), permanent: true);
    Get.put(PlaybackManager(), permanent: true);
    Get.put(MemoryMonitor(), permanent: true);
    Get.put(OptimisticActionManager(), permanent: true);

    // ── Non-Critical Services (Lazy Initialization) ──────────────────────
    // These services are created only when first accessed
    Get.lazyPut(() => ScrollStateManager(), fenix: true);
    Get.lazyPut(() => PrefetchScheduler(), fenix: true);

    // ── Debug / Monitoring (Lazy in Release, Eager in Debug) ─────────────
    if (kDebugMode) {
      // Eager initialization in debug mode for early issue detection
      Get.put(ScrollPerformanceTracker(), permanent: true);
      Get.put(ImageCacheMonitor(), permanent: true);
      Get.put(SubscriptionRegistry(), permanent: true);
      Get.put(GetXControllerAuditor(), permanent: true);
    } else {
      // Lazy initialization in release mode to reduce startup time
      Get.lazyPut(() => ScrollPerformanceTracker(), fenix: true);
      Get.lazyPut(() => ImageCacheMonitor(), fenix: true);
      Get.lazyPut(() => SubscriptionRegistry(), fenix: true);
      Get.lazyPut(() => GetXControllerAuditor(), fenix: true);
    }

    // ── Splash ───────────────────────────────────────────────────────────────
    Get.put(SplashController());

    // ── Repositories ─────────────────────────────────────────────────────
    Get.lazyPut<FeedRepository>(() => FeedRepositoryImpl(), fenix: true);
  }
}
