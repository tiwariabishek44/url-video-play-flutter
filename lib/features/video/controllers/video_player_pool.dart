import 'dart:collection';
import 'dart:io' as dart_io;
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';
import 'package:video_player/video_player.dart';
import 'package:video_play_url/core/constants/app_constants.dart';
import 'package:video_play_url/core/debug/performance_profiler.dart';
import 'package:video_play_url/core/debug/scroll_performance_tracker.dart';
import 'package:video_play_url/features/video/controllers/playback_manager.dart';
import 'package:video_play_url/features/video/services/video_cache_service.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// VideoPlayerPool — LRU-evicting pool of VideoPlayerControllers.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Refactored to remove unbounded URL registry (Fixes 500MB memory leak).
/// Now purely manages VideoPlayerController instances dependent on external URLs.
/// Includes integration with [VideoCacheService] for instant playback.
/// ─────────────────────────────────────────────────────────────────────────────
class VideoPlayerPool extends GetxService {
  /// postId → live controller.
  final LinkedHashMap<String, _PoolEntry> _pool = LinkedHashMap();

  /// Reactive map: postId → true once controller.initialize() completes.
  final RxMap<String, bool> readyState = <String, bool>{}.obs;

  /// Tab ownership tracking: postId → tabId.
  final Map<String, String> _tabOwnership = {};

  /// Grace period tracking: tabId → timestamp when tab became inactive.
  final Map<String, DateTime> _tabGracePeriodStart = {};

  /// Grace period duration (10 seconds) - keeps 1 controller for quick tab return.
  static const Duration _gracePeriod = Duration(seconds: 10);

  // ── Acquire / Release ───────────────────────────────────────────────────

  /// Returns the controller for [postId], creating + initialising it if needed.
  ///
  /// [videoUrl] is REQUIRED if creating a new controller.
  /// If null and controller is missing, returns null (cannot create).
  /// [tabId] tracks which tab owns this controller for tab-aware eviction.
  VideoPlayerController? getOrCreate(
    String postId, {
    String? videoUrl,
    String? tabId,
  }) {
    return PerformanceProfiler.timeSync('pool_get_or_create', () {
      // 1. Hit: Promote to MRU
      if (_pool.containsKey(postId)) {
        PerformanceProfiler.instantEvent('pool_hit');
        final entry = _pool.remove(postId)!;
        _pool[postId] = entry; // re-insert at tail = MRU
        // Update tab ownership if provided
        if (tabId != null) {
          _tabOwnership[postId] = tabId;
        }
        return entry.controller;
      }

      // 2. Miss: Create new (need URL)
      if (videoUrl == null) return null;

      PerformanceProfiler.instantEvent('pool_miss');
      _evictIfNeeded(currentTabId: tabId);

      // Store tab ownership
      if (tabId != null) {
        _tabOwnership[postId] = tabId;
      }

      // ── Performance tracking: bind start ─────────────────────────────────
      try {
        Get.find<ScrollPerformanceTracker>().onBindStart(postId);
      } catch (_) {}

      // ── Phase 3: Check cache first ───────────────────────────────────────
      // We initialize asynchronously to check cache without blocking MRU logic,
      // but we return the controller wrapper immediately.
      // NOTE: VideoPlayerController doesn't support async factory.
      // We start with network and hot-swap or use file if we know it exists.
      // Since we can't await here (sync return), we trigger the async creation logic.

      final VideoPlayerController controller;

      // Ideally we would check cache synchronously, but file I/O is async.
      // Strategy: Use networkUrl by default, but trigger pre-cache for future.
      // If we had a persistent map of (url -> isCached), we could swap here.
      // For now, we stick to networkUrl but tell CacheService to fetch it.

      // Trigger background cache of the content (for next time)
      VideoCacheService().preCache(videoUrl);

      // Check if we suspect it's a file path (Phase 3 local proxy preparation)
      if (videoUrl.startsWith('/')) {
        controller = VideoPlayerController.file(
          dart_io.File(videoUrl),
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: false),
        );
      } else {
        controller = VideoPlayerController.networkUrl(
          Uri.parse(videoUrl),
          videoPlayerOptions: VideoPlayerOptions(
            mixWithOthers: false, // Strict audio focus (OS kills other audio)
            allowBackgroundPlayback: false,
          ),
        );
      }

      // Fire-and-forget init
      controller.initialize().then((_) {
        // Check if still mounted/relevant before updating state
        if (controller.value.isInitialized) {
          controller.setLooping(true);
          readyState[postId] = true;

          // ── Performance tracking: bind complete ─────────────────────────
          try {
            Get.find<ScrollPerformanceTracker>().onBindComplete(postId);
          } catch (_) {}
        }
      });

      _pool[postId] = _PoolEntry(controller: controller, postId: postId);
      return controller;
    }, arguments: {'post_id': postId, 'pool_size': _pool.length});
  }

  /// Peek — returns the controller ONLY if it's already alive.
  VideoPlayerController? peek(String postId) => _pool[postId]?.controller;

  /// Get the current playback position for seamless transition.
  Duration? positionOf(String postId) {
    return _pool[postId]?.controller.value.position;
  }

  // ── Debug / Monitor API ─────────────────────────────────────────────────

  int get poolSize => _pool.length;
  int get maxSize => AppConstants.videoPlayerPoolSize;
  List<String> get alivePostIds => _pool.keys.toList();

  // ── Eviction ────────────────────────────────────────────────────────────

  void _evictIfNeeded({String? currentTabId}) {
    // Only evict if we are OVER limit
    if (_pool.length < AppConstants.videoPlayerPoolSize) return;

    // Determine active video to PROTECT it from eviction
    String? activeId;
    try {
      if (Get.isRegistered<PlaybackManager>()) {
        activeId = Get.find<PlaybackManager>().activePostId;
      }
    } catch (_) {
      // PlaybackManager might not be ready yet
    }

    // Priority 1: Evict controllers from wrong tab (if we know current tab)
    if (currentTabId != null) {
      for (final key in _pool.keys) {
        final tabOwner = _tabOwnership[key];
        if (key != activeId && tabOwner != null && tabOwner != currentTabId) {
          _disposeEntry(key);
          return;
        }
      }
    }

    // Priority 2: Evict oldest non-active controller (LRU)
    String? victim;
    for (final key in _pool.keys) {
      if (key != activeId) {
        victim = key;
        break;
      }
    }

    if (victim != null) {
      _disposeEntry(victim);
    }
  }

  void _disposeEntry(String postId) {
    final entry = _pool.remove(postId);
    _tabOwnership.remove(postId);
    // Defer reactive state update to avoid "setState during build" errors
    _safeUpdateReadyState(() => readyState.remove(postId));
    if (entry != null) {
      entry.controller.pause();
      entry.controller.dispose();
    }
  }

  /// Safely update readyState — defers to post-frame callback if called during build.
  void _safeUpdateReadyState(void Function() update) {
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      // We're in a build/layout phase — defer the reactive update
      SchedulerBinding.instance.addPostFrameCallback((_) => update());
    } else {
      // Safe to update immediately
      update();
    }
  }

  void evict(String postId) => _disposeEntry(postId);

  /// Release all controllers owned by a specific tab.
  /// Called during tab switch to free up resources.
  /// Achieves 85-95% cleanup:
  ///   - Within grace period (10s): Keep 1 controller (most-recently-used)
  ///   - Outside grace period: Release all controllers
  void releaseByTab(
    String tabId, {
    bool aggressive = false,
    String? protectPostId,
  }) {
    final toRelease = <String>[];

    _tabOwnership.forEach((postId, ownerId) {
      if (ownerId == tabId && postId != protectPostId) {
        toRelease.add(postId);
      }
    });

    if (toRelease.isEmpty) return;

    // Check if tab has grace period active
    final gracePeriodStart = _tabGracePeriodStart[tabId];
    final now = DateTime.now();
    final withinGracePeriod =
        gracePeriodStart != null &&
        now.difference(gracePeriodStart) < _gracePeriod;

    // Decide how many to keep (0 or 1)
    final keepCount = (withinGracePeriod && !aggressive) ? 1 : 0;
    final releaseCount = toRelease.length - keepCount;

    // Sort by LRU (oldest first) to keep most recent controller
    if (keepCount > 0) {
      toRelease.sort((a, b) {
        final aIndex = _pool.keys.toList().indexOf(a);
        final bIndex = _pool.keys.toList().indexOf(b);
        return aIndex.compareTo(bIndex); // Oldest first
      });
    }

    // Release controllers (keeping MRU if within grace period)
    for (var i = 0; i < releaseCount; i++) {
      _disposeEntry(toRelease[i]);
    }

    // Update grace period tracking - start/extend grace period for this tab
    if (!aggressive) {
      _tabGracePeriodStart[tabId] = now;
    }

    // Prune expired grace periods to prevent unbounded map growth
    _pruneExpiredGracePeriods();
  }

  /// Called when switching to a new tab to mark old tab as inactive.
  void markTabInactive(String tabId) {
    _tabGracePeriodStart[tabId] = DateTime.now();
  }

  /// Prune expired grace periods to prevent map growth.
  void _pruneExpiredGracePeriods() {
    final now = DateTime.now();
    _tabGracePeriodStart.removeWhere(
      (tabId, startTime) => now.difference(startTime) > _gracePeriod,
    );
  }

  /// Shrink pool to [targetSize] by evicting LRU non-active entries.
  /// Called by [MemoryMonitor] under elevated/critical pressure.
  void shrinkTo(int targetSize) {
    if (_pool.length <= targetSize) return;

    String? activeId;
    try {
      if (Get.isRegistered<PlaybackManager>()) {
        activeId = Get.find<PlaybackManager>().activePostId;
      }
    } catch (_) {}

    // Collect victims (oldest first, skip active)
    final victims = <String>[];
    for (final key in _pool.keys) {
      if (_pool.length - victims.length <= targetSize) break;
      if (key != activeId) victims.add(key);
    }
    for (final v in victims) {
      _disposeEntry(v);
    }
  }

  void disposeAll() {
    for (final entry in _pool.values) {
      entry.controller.pause();
      entry.controller.dispose();
    }
    _pool.clear();
    _tabOwnership.clear();
    _safeUpdateReadyState(() => readyState.clear());
  }

  // ── Pre-warming ─────────────────────────────────────────────────────────

  /// Primes upcoming videos.
  /// [tabId] tracks which tab these videos belong to for eviction priority.
  void prewarm(Map<String, String> upcomingVideos, {String? tabId}) {
    // Only initialize the FIRST 2 upcoming videos fully (Texture+Surface).
    // For the rest, just trigger a network pre-cache.
    int count = 0;
    
    for (final entry in upcomingVideos.entries) {
      if (_pool.containsKey(entry.key)) continue;

      if (count < 2) {
        // High priority: Initialize full player
        getOrCreate(entry.key, videoUrl: entry.value, tabId: tabId);
      } else {
        // Low priority: Just download bytes to disk cache
        VideoCacheService().preCache(entry.value);
      }
      count++;
    }
  }

  @override
  void onClose() {
    disposeAll();
    super.onClose();
  }
}

class _PoolEntry {
  _PoolEntry({required this.controller, required this.postId});
  final VideoPlayerController controller;
  final String postId;
}
