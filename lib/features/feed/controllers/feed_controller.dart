import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';
import 'package:video_play_url/core/constants/app_constants.dart';
import 'package:video_play_url/core/constants/feed_type.dart';
import 'package:video_play_url/core/network/circuit_breaker.dart';
import 'package:video_play_url/core/network/retry_policy.dart';
import 'package:video_play_url/features/feed/controllers/prefetch_scheduler.dart';
import 'package:video_play_url/features/feed/controllers/scroll_state_manager.dart';
import 'package:video_play_url/features/feed/domain/entities/feed_item.dart';
import 'package:video_play_url/features/feed/domain/repositories/feed_repository.dart';
import 'package:video_play_url/features/video/controllers/playback_manager.dart';
import 'package:video_play_url/features/video/controllers/video_player_pool.dart';
import 'package:video_play_url/features/video/widgets/visibility_tracker.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// FeedController — drives ONE feed tab (Following OR ForYou).
/// ─────────────────────────────────────────────────────────────────────────────
///
/// KEY DESIGN DECISION: We use **GetX tags** to keep two independent instances
/// alive simultaneously. The HomeFeedController (parent) owns the active-tab
/// index and the PageController, while each FeedController manages its own:
///   • data list
///   • ScrollController (preserves position across tab switches)
///   • pagination cursor
///   • loading / error states
///
/// Registration example:
///   Get.put(FeedController(FeedType.following), tag: 'feed_following');
///   Get.put(FeedController(FeedType.forYou),    tag: 'feed_for_you');
/// ─────────────────────────────────────────────────────────────────────────────
class FeedController extends GetxController {
  FeedController(this.feedType, {this.initialOffset = 0.0});

  final FeedType feedType;
  final double initialOffset;

  // ── Dependencies ────────────────────────────────────────────────────────
  final FeedRepository _repo = Get.find<FeedRepository>();
  final PlaybackManager _playbackManager = Get.find<PlaybackManager>();
  final ScrollStateManager _scrollState = Get.find<ScrollStateManager>();
  final PrefetchScheduler _prefetch = Get.find<PrefetchScheduler>();

  // ── Scroll & Data Loading ───────────────────────────────────────────────
  late final ScrollController scrollController;

  /// Initialize the controller and set up the Paging Controller.
  /// Phase 2 Upgrade: No longer manages raw lists directly for memory control.
  /// Delegating storage to local DB (in future) or strictly append-only in RAM.
  @override
  void onInit() {
    super.onInit();
    scrollController = ScrollController();
    scrollController.addListener(_onScroll);

    // Initial fetch
    _fetchPage(0);
  }

  void _onScroll() {
    if (!scrollController.hasClients) return;

    final maxScroll = scrollController.position.maxScrollExtent;
    final currentScroll = scrollController.position.pixels;

    // Load next page when 80% scrolled
    if (currentScroll >= (maxScroll * 0.8) && !_isLoading && _hasMore) {
      _fetchPage(_currentPage + 1);
    }
  }

  // ── State ───────────────────────────────────────────────────────────────
  final items = <FeedItem>[].obs;
  final isLoading = true.obs; // Initial load is true
  final isLoadingMore = false.obs;
  final hasError = false.obs;

  int _currentPage = 0;
  bool _hasMore = true;
  bool _isLoading = false;

  Future<void> _fetchPage(int pageKey) async {
    if (_isLoading) return;

    _isLoading = true;
    if (pageKey > 0) isLoadingMore.value = true;

    try {
      final page = await _repo.fetchFeed(
        type: feedType,
        cursor: pageKey.toString(),
        pageSize: AppConstants.feedPageSize, // 20
      );

      if (pageKey == 0) {
        items.assignAll(page.items);
        isLoading.value = false;
      } else {
        items.addAll(page.items);
      }

      _currentPage = pageKey;
      _hasMore = page.hasMore;

      // ── Smart Pre-fetching (Video) ─────────────────────────────────────
      // Identify upcoming videos and pre-warm them
      _preWarmVideos(page.items);
    } catch (e) {
      if (pageKey == 0) hasError.value = true;
    } finally {
      _isLoading = false;
      isLoadingMore.value = false;
    }
  }

  void _preWarmVideos(List<FeedItem> newItems) {
    if (newItems.isEmpty) return;

    final upcomingMap = <String, String>{};
    for (var item in newItems) {
      if (item.isVideo && item.videoUrl != null) {
        upcomingMap[item.id] = item.videoUrl!;
      }
    }

    // Helper to interact with the Pool
    if (Get.isRegistered<VideoPlayerPool>()) {
      Get.find<VideoPlayerPool>().prewarm(upcomingMap, tabId: feedType.value);
    }
  }

  Future<void> fetchInitial() async {
    await refresh();
  }

  // Public wrapper for RefreshIndicator
  Future<void> refresh() async {
    isLoading.value = true;
    _currentPage = 0;
    _hasMore = true;
    await _fetchPage(0);
  }

  // ── Scroll listener (pagination + pre-warming) ──────────────────────────

  bool onScrollNotification(ScrollNotification notification) {
    // 1. Feed scroll state machine (Phase 2)
    _scrollState.onScrollNotification(notification);

    // 2. Update Visibility Registry (batched — Phase 3)
    if (notification is ScrollUpdateNotification ||
        notification is ScrollEndNotification) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        VisibilityRegistry.onScroll();
      });
    }

    // 3. Feed PrefetchScheduler with visible range (Phase 4)
    if (notification is ScrollUpdateNotification) {
      _updatePrefetchRange();
    }

    // 4. On scroll end: evaluate + prefetch
    if (notification is ScrollEndNotification) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!scrollController.hasClients) return;
        _playbackManager.evaluateVisibilityImmediately();
        _prefetch.evaluateNow();
      });
    }

    return false;
  }

  /// Compute visible index range from scroll position and feed it
  /// to the PrefetchScheduler for velocity-aware prefetching.
  void _updatePrefetchRange() {
    if (!scrollController.hasClients) return;

    final pos = scrollController.position;
    final viewportHeight = pos.viewportDimension;
    // Estimate item height (~400px conservative average)
    const estimatedItemHeight = 400.0;
    final firstVisible = (pos.pixels / estimatedItemHeight).floor().clamp(
      0,
      items.length - 1,
    );
    final lastVisible = ((pos.pixels + viewportHeight) / estimatedItemHeight)
        .ceil()
        .clamp(0, items.length - 1);

    _prefetch.updateVisibleRange(
      firstVisible: firstVisible,
      lastVisible: lastVisible,
      scrollDirection: _scrollState.scrollDirection.value,
    );
  }

  /// Called when this tab becomes VISIBLE.
  void onTabActivated() {
    // Trigger an availability check
    SchedulerBinding.instance.addPostFrameCallback((_) {
      VisibilityRegistry.onScroll();
    });
  }

  /// Called when this tab goes OFF-SCREEN.
  void onTabDeactivated() {
    // Pause active video when tab is hidden
    if (Get.isRegistered<PlaybackManager>()) {
      Get.find<PlaybackManager>().suspendFeed(tabId: feedType.value);
    }
  }

  // ── Lifecycle cleanup ───────────────────────────────────────────────────
  @override
  void onClose() {
    scrollController.dispose();
    super.onClose();
  }

  // ── Helpers ─────────────────────────────────────────────────────────────
}
