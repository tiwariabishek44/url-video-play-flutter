import 'dart:async';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';
import 'package:video_play_url/core/debug/memory_monitor.dart';
import 'package:video_play_url/core/network/connectivity_service.dart';
import 'package:video_play_url/core/utils/rate_limiter.dart';
import 'package:video_play_url/features/feed/controllers/scroll_state_manager.dart';
import 'package:video_play_url/features/feed/domain/entities/feed_item.dart';
import 'package:video_play_url/features/video/controllers/video_player_pool.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// PrefetchScheduler — velocity-aware, cancellable content preparation pipeline.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Facebook/Twitter-style multi-stage prefetch that replaces the one-shot
/// `prewarm()` at splash and the crude 400px heuristic in FeedController.
///
/// Content lifecycle stages:
///   unknown → discovered → prepared → visible → active → offscreen → recycled
///
/// Behavior by scroll state:
///   idle      → prefetch next 2 videos + 3 image thumbnails
///   dragging  → slow: prefetch 1 video ahead. fast: pause prefetch
///   flinging  → no prefetch at all (waste of bandwidth + CPU)
///   settling  → prefetch 1 video ahead (about to stop)
///
/// Priority:
///   P1: Next 1-2 videos below viewport (about to be visible)
///   P2: Next 1 video above viewport (for upward scroll)
///   P3: Cancel all prefetch when scroll direction reverses
/// ─────────────────────────────────────────────────────────────────────────────
class PrefetchScheduler extends GetxController {
  // ── Dependencies ──────────────────────────────────────────────────────
  VideoPlayerPool get _pool => Get.find<VideoPlayerPool>();

  ScrollStateManager? get _scrollState {
    try {
      return Get.find<ScrollStateManager>();
    } catch (_) {
      return null;
    }
  }

  ConnectivityService? get _connectivity {
    try {
      return Get.find<ConnectivityService>();
    } catch (_) {
      return null;
    }
  }

  // Rate limiter: 5 requests per second, burst capacity 10
  final _rateLimiter = RateLimiter(
    maxTokens: 10,
    refillDuration: const Duration(seconds: 1),
    refillAmount: 5,
  );

  // ── State ─────────────────────────────────────────────────────────────
  /// Per-tab state tracking for prefetch context isolation.
  final Map<String, _TabPrefetchState> _perTabState = {};

  /// Current active tab ID.
  String? _currentTabId;

  /// Debounce timer for prefetch evaluation.
  Timer? _prefetchTimer;

  /// Whether a frame callback is already scheduled.
  bool _framePending = false;

  /// Whether prefetch is globally paused (e.g. by memory pressure).
  bool prefetchPaused = false;

  /// Subscription to memory pressure changes.
  Worker? _pressureWorker;

  // ── Configuration ─────────────────────────────────────────────────────
  /// Max videos to prefetch ahead in idle state.
  static const int _maxPrefetchIdle = 2;

  /// Max videos to prefetch ahead during slow drag/settling.
  static const int _maxPrefetchActive = 1;

  // ── Lifecycle ─────────────────────────────────────────────────────────

  @override
  void onInit() {
    super.onInit();
    _listenToMemoryPressure();
  }

  void _listenToMemoryPressure() {
    try {
      final monitor = Get.find<MemoryMonitor>();
      _pressureWorker = ever(monitor.pressure, (MemoryPressure level) {
        switch (level) {
          case MemoryPressure.critical:
            prefetchPaused = true;
          case MemoryPressure.elevated:
            // Allow minimal prefetch but clear the backlog
            prefetchPaused = false;
          case MemoryPressure.gentle:
            // Normal prefetch, but system is monitoring
            prefetchPaused = false;
          case MemoryPressure.nominal:
            prefetchPaused = false;
        }
      });
    } catch (_) {
      // MemoryMonitor not registered — operate without pressure awareness.
    }
  }

  // ── Public API ────────────────────────────────────────────────────────

  /// Switch to a different tab context, preserving each tab's prefetch state.
  void switchTab(String tabId) {
    _currentTabId = tabId;
    _prefetchTimer?.cancel(); // Cancel pending operations from old tab
    // No need to reset scroll state - each tab maintains its own via _TabPrefetchState
  }

  /// Update the items list when feed data changes.
  /// Now tab-aware - stores items in per-tab state.
  void updateItems(List<FeedItem> items, {String? tabId}) {
    final effectiveTabId = tabId ?? _currentTabId ?? 'default';
    _getOrCreateTabState(effectiveTabId).items = items;
  }

  /// Update visible range from scroll position.
  /// Called by FeedController when scroll updates occur.
  void updateVisibleRange({
    required int firstVisible,
    required int lastVisible,
    required double scrollDirection,
  }) {
    final effectiveTabId = _currentTabId ?? 'default';
    final tabState = _getOrCreateTabState(effectiveTabId);

    tabState.visibleStart = firstVisible;
    tabState.visibleEnd = lastVisible;

    // Track direction changes for cancellation
    final directionChanged =
        (tabState.lastDirection > 0 && scrollDirection < 0) ||
        (tabState.lastDirection < 0 && scrollDirection > 0);
    tabState.lastDirection = scrollDirection;

    // If direction reversed, cancel pending prefetch — the items we were
    // preparing are now scrolling away, not toward the user.
    if (directionChanged) {
      _prefetchTimer?.cancel();
    }

    _schedulePrefetch();
  }

  /// Manual trigger for prefetch evaluation (e.g., on scroll end).
  void evaluateNow() {
    _prefetchTimer?.cancel();
    _scheduleFrameCallback();
  }

  /// Clear all state (e.g., on tab switch or feed refresh).
  void reset({String? tabId}) {
    if (tabId != null) {
      _perTabState.remove(tabId);
    } else {
      _perTabState.clear();
    }
    _prefetchTimer?.cancel();
  }

  /// Helper: Get or create tab state.
  _TabPrefetchState _getOrCreateTabState(String tabId) {
    return _perTabState.putIfAbsent(tabId, () => _TabPrefetchState());
  }

  // ── Internal ──────────────────────────────────────────────────────────

  void _schedulePrefetch() {
    if (prefetchPaused) return;

    final sm = _scrollState;
    if (sm == null) {
      // No state machine — use frame callback for efficient batching
      _scheduleFrameCallback();
      return;
    }

    switch (sm.state.value) {
      case ScrollState.idle:
        // Immediate prefetch via frame callback (no timer overhead)
        _scheduleFrameCallback();
        break;
      case ScrollState.dragging:
        if (sm.isFastScroll) return; // Too fast — skip
        // Slow drag: short debounce then frame callback
        _prefetchTimer?.cancel();
        _prefetchTimer = Timer(
          const Duration(milliseconds: 200),
          _scheduleFrameCallback,
        );
        break;
      case ScrollState.flinging:
        // No prefetch during fling — waste of bandwidth
        return;
      case ScrollState.settling:
        // About to stop — minimal debounce then frame callback
        _prefetchTimer?.cancel();
        _prefetchTimer = Timer(
          const Duration(milliseconds: 100),
          _scheduleFrameCallback,
        );
        break;
    }
  }

  /// Schedules prefetch to run on the next idle frame.
  /// Coalesces multiple calls into a single execution.
  void _scheduleFrameCallback() {
    if (_framePending) return;
    _framePending = true;

    SchedulerBinding.instance.scheduleTask(
      () {
        _framePending = false;
        _executePrefetch();
      },
      Priority.animation, // Run at animation priority, not blocking UI
    );
  }

  void _executePrefetch() {
    if (prefetchPaused) return;

    final effectiveTabId = _currentTabId ?? 'default';
    final tabState = _getOrCreateTabState(effectiveTabId);
    final items = tabState.items;

    if (items.isEmpty) return;

    final sm = _scrollState;
    int maxPrefetch = (sm == null || sm.isIdle)
        ? _maxPrefetchIdle
        : _maxPrefetchActive;

    // Memory-aware throttling
    try {
      final monitor = Get.find<MemoryMonitor>();
      final pressureLevel = monitor.pressure.value;
      if (pressureLevel == MemoryPressure.elevated || pressureLevel == MemoryPressure.gentle) {
        maxPrefetch = 1; // Minimal prefetch under memory pressure
      }
    } catch (_) {}

    // Determine if we should be conservative with bandwidth
    final isOnMobile = _connectivity?.isOnMobileData ?? false;
    final effectiveMax = isOnMobile
        ? (maxPrefetch ~/ 2).clamp(1, maxPrefetch)
        : maxPrefetch;

    final Map<String, String> toPrefetch = {};

    // ── P1: Videos below viewport (scrolling down) ──────────────────────
    if (tabState.lastDirection >= 0) {
      final startIdx = (tabState.visibleEnd + 1).clamp(0, items.length - 1);
      _collectVideos(
        items: items,
        prefetchedIds: tabState.prefetchedIds,
        startIndex: startIdx,
        maxCount: effectiveMax,
        target: toPrefetch,
      );
    }

    // ── P2: Videos above viewport (scrolling up) ────────────────────────
    if (tabState.lastDirection < 0) {
      final endIdx = (tabState.visibleStart - 1).clamp(0, items.length - 1);
      _collectVideosReverse(
        items: items,
        prefetchedIds: tabState.prefetchedIds,
        endIndex: endIdx,
        maxCount: effectiveMax,
        target: toPrefetch,
      );
    }

    // ── P3: If scrolling down and we still have budget, also pre-warm
    //       1 video above (in case user reverses) ─────────────────────────
    if (tabState.lastDirection >= 0 && toPrefetch.length < effectiveMax) {
      final endIdx = (tabState.visibleStart - 1).clamp(0, items.length - 1);
      _collectVideosReverse(
        items: items,
        prefetchedIds: tabState.prefetchedIds,
        endIndex: endIdx,
        maxCount: 1,
        target: toPrefetch,
      );
    }

    // Send to pool with rate limiting
    if (toPrefetch.isNotEmpty) {
      // Rate limit: Only prefetch if tokens are available
      if (_rateLimiter.tryConsume(tokens: toPrefetch.length)) {
        _pool.prewarm(toPrefetch, tabId: effectiveTabId);
        tabState.prefetchedIds.addAll(toPrefetch.keys);
      }
      // If rate limited, silently skip - will retry on next scroll event
    }
  }

  void _collectVideos({
    required List<FeedItem> items,
    required Set<String> prefetchedIds,
    required int startIndex,
    required int maxCount,
    required Map<String, String> target,
  }) {
    int found = 0;
    for (int i = startIndex; i < items.length && found < maxCount; i++) {
      // Defensive guard: ensure index is valid
      if (i < 0 || i >= items.length) break;

      final item = items[i];
      if (item.isVideo &&
          item.videoUrl != null &&
          !prefetchedIds.contains(item.id)) {
        target[item.id] = item.videoUrl!;
        found++;
      }
    }
  }

  void _collectVideosReverse({
    required List<FeedItem> items,
    required Set<String> prefetchedIds,
    required int endIndex,
    required int maxCount,
    required Map<String, String> target,
  }) {
    int found = 0;
    for (int i = endIndex; i >= 0 && found < maxCount; i--) {
      // Defensive guard: ensure index is valid
      if (i < 0 || i >= items.length) break;

      final item = items[i];
      if (item.isVideo &&
          item.videoUrl != null &&
          !prefetchedIds.contains(item.id)) {
        target[item.id] = item.videoUrl!;
        found++;
      }
    }
  }

  @override
  void onClose() {
    _prefetchTimer?.cancel();
    _pressureWorker?.dispose();
    super.onClose();
  }
}

/// Per-tab prefetch state container.
class _TabPrefetchState {
  List<FeedItem> items = [];
  Set<String> prefetchedIds = {};

  // Tab-scoped scroll tracking (prevents stale state contamination)
  int visibleStart = 0;
  int visibleEnd = 0;
  double lastDirection = 1.0; // positive = down, negative = up
}
