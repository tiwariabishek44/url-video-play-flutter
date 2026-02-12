import 'dart:async';
import 'dart:developer';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';
import 'package:video_play_url/core/constants/app_constants.dart';
import 'package:video_play_url/features/feed/controllers/scroll_state_manager.dart';
import 'package:video_play_url/features/video/controllers/video_player_pool.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// PlaybackManager — THE single source-of-truth for "which video plays NOW."
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Design contract:
///   1. At most ONE video plays at any time. No exceptions.
///   2. The currently-visible item with ≥ 70 % area wins.
///   3. When the winning item changes, the old controller is paused (not
///      disposed — the Pool owns disposal via LRU eviction).
///   4. Zero allocation on every scroll tick — we only diff a single ID.
///
/// This controller is registered as `permanent: true` at app startup and
/// survives all route transitions.
/// ─────────────────────────────────────────────────────────────────────────────
class PlaybackManager extends GetxService {
  // ── Internal state ──────────────────────────────────────────────────────
  /// The post-id of the item currently authorised to play.
  final _activePostId = Rxn<String>();
  String? get activePostId => _activePostId.value;

  /// Reactive stream for activePostId — use with `ever()` or `Obx`.
  Rxn<String> get activePostIdRx => _activePostId;

  /// Worker that auto-plays when an active post's controller finishes init.
  Worker? _readyWatcher;

  /// Safety Timer to catch "Silent Killer" zombies that escape the event loop.
  Timer? _zombieHunterTimer;

  /// Visibility fractions reported by each on-screen video card.
  /// Key = postId, Value = visible fraction (0.0 – 1.0).
  final Map<String, double> _visibilityMap = {};

  /// Temporary cache of URLs for visible items (needed for Pool).
  final Map<String, String> _urlMap = {};

  /// Tracks which tab owns each post (for cleanup on tab switch).
  final Map<String, String> _postTabOwnership = {};

  /// Whether user is currently dragging/flinging the list.
  /// DEPRECATED: Use ScrollStateManager.state instead.
  /// Kept for backward compatibility — reads from scroll state machine.
  RxBool get isScrolling {
    try {
      return Get.find<ScrollStateManager>().isScrolling.obs;
    } catch (_) {
      return false.obs;
    }
  }

  /// Reference to the scroll state machine.
  ScrollStateManager? get _scrollState {
    try {
      return Get.find<ScrollStateManager>();
    } catch (_) {
      return null;
    }
  }

  /// Whether auto-play is globally enabled (e.g. user preference / low-battery).
  final autoPlayEnabled = true.obs;

  /// Whether the app is in the foreground.
  bool _appInForeground = true;

  /// Timer to debounce visibility updates and prevent flickering.
  Timer? _debounceTimer;

  // ── Per-post mute state (shared across feed + detail page) ──────────────
  /// Defaults to `false` (unmuted) for new posts — audio plays on auto-play.
  /// Once the user toggles, the preference persists across pause/resume.
  final RxMap<String, bool> _muteState = <String, bool>{}.obs;

  /// Whether the given post's audio is muted.
  bool isMuted(String postId) => _muteState[postId] ?? false;

  /// Toggle mute for a post and apply to the controller immediately.
  void toggleMute(String postId) {
    final newState = !isMuted(postId);
    _muteState[postId] = newState;
    _pool.peek(postId)?.setVolume(newState ? 0 : 1);
  }

  // ── Pool reference ──────────────────────────────────────────────────────
  VideoPlayerPool get _pool => Get.find<VideoPlayerPool>();

  @override
  void onInit() {
    super.onInit();
    // Watch pool readyState: when a controller finishes initializing,
    // auto-play it if it's the currently active post.
    _readyWatcher = ever(_pool.readyState, _onReadyStateChanged);

    // Start the Zombie Hunter (Checks every 2 seconds)
    _zombieHunterTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _huntZombies(),
    );
  }

  /// Periodic scan to detect and kill controllers playing without permission.
  void _huntZombies() {
    final permittedId = _activePostId.value;

    for (final pid in _pool.alivePostIds) {
      if (pid == permittedId) continue; // This one is allowed

      final ctrl = _pool.peek(pid);
      if (ctrl != null && ctrl.value.isPlaying) {
        log(
          '🧟 ZOMBIE HUNTED: $pid (Was playing unauthorized!)',
          name: 'PlaybackManager',
        );
        ctrl.setVolume(0);
        ctrl.pause();
      }
    }
  }

  /// Called whenever any controller in the pool finishes initializing.
  void _onReadyStateChanged(Map<String, bool> ready) {
    final active = _activePostId.value;
    if (active == null) return;
    if (ready[active] != true) return;
    if (!_appInForeground || !autoPlayEnabled.value) return;

    // The active post just became ready — play it now.
    final ctrl = _pool.peek(active);
    if (ctrl != null && !ctrl.value.isPlaying) {
      ctrl.setVolume(isMuted(active) ? 0 : 1);
      ctrl.play();
    }
  }

  // ── Public API ──────────────────────────────────────────────────────────

  /// Called by every VideoCard's VisibilityDetector on each scroll frame.
  ///
  /// This is the HOT PATH — keep it O(n) over visible items only.
  void reportVisibility(
    String postId,
    double fraction, {
    String? videoUrl,
    String? tabId,
  }) {
    if (fraction <= 0.0) {
      _visibilityMap.remove(postId);
      _urlMap.remove(postId); // Cleanup URL when not visible
      _postTabOwnership.remove(postId);
    } else {
      _visibilityMap[postId] = fraction;
      if (videoUrl != null) {
        _urlMap[postId] = videoUrl;
      }
      if (tabId != null) {
        _postTabOwnership[postId] = tabId;
      }
    }

    // Debounce checks to prevent flickering during rapid scrolls
    if (_debounceTimer?.isActive ?? false) _debounceTimer!.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 100), _evaluate);
  }

  /// Phase 3: Batched visibility update from VisibilityRegistry.
  ///
  /// Receives ALL visibility changes in a single atomic map, updates internal
  /// state, then evaluates ONCE. This replaces N individual reportVisibility()
  /// calls + N debounced _evaluate() calls with a single pass.
  void reportBatchVisibility(
    Map<String, double> visibilities, {
    Map<String, String>? urlBatch,
    Map<String, String>? tabBatch,
  }) {
    // Apply all visibility changes atomically
    for (final entry in visibilities.entries) {
      if (entry.value <= 0.0) {
        _visibilityMap.remove(entry.key);
        _urlMap.remove(entry.key);
        _postTabOwnership.remove(entry.key);
      } else {
        _visibilityMap[entry.key] = entry.value;
      }
    }

    // Apply URL cache updates
    if (urlBatch != null) {
      for (final entry in urlBatch.entries) {
        if (visibilities[entry.key] != null && visibilities[entry.key]! > 0.0) {
          _urlMap[entry.key] = entry.value;
        }
      }
    }

    // Apply tab ownership tracking
    if (tabBatch != null) {
      for (final entry in tabBatch.entries) {
        if (visibilities[entry.key] != null && visibilities[entry.key]! > 0.0) {
          _postTabOwnership[entry.key] = entry.value;
        }
      }
    }

    // Single evaluation — no debounce needed, batch is already throttled
    // by the scroll notification system (once per frame).
    _evaluate();
  }

  /// Called when the user manually taps play on a paused video.
  void requestPlay(String postId) {
    _activatePost(postId);
  }

  /// Called when the user manually taps pause on a playing video.
  /// Unlike clearVisibility(), this ONLY pauses the target post —
  /// the visibility map and other state remain untouched.
  void requestPause(String postId) {
    if (_activePostId.value == postId) {
      _pool.peek(postId)?.pause();
      _activePostId.value = null;
    }
  }

  /// Called when the user navigates to VideoDetailPage — forces this ID.
  void forceActivate(String postId) {
    _activatePost(postId);
  }

  /// Called when the user navigates away from VideoDetailPage.
  void returnToFeed() {
    _evaluate();
  }

  /// Lifecycle: app went to background.
  void onAppPaused() {
    _appInForeground = false;
    _pauseActive();
  }

  /// Lifecycle: app came back.
  void onAppResumed() {
    _appInForeground = true;
    _evaluate();
  }

  /// Tear down when navigating away from a feed tab.
  void clearVisibility() {
    _visibilityMap.clear();
    _urlMap.clear();
    _pauseActive();
    _activePostId.value = null;
  }

  /// Non-destructive tab switch: pause playback and clear visibility for the suspended tab.
  /// New signatures accept tab context for proper isolation.
  void suspendFeed({String? tabId}) {
    // Mute all first as safety net against audio bleeding
    muteAll();
    _pauseActive();

    // Clear visibility entries for this specific tab to prevent contamination
    if (tabId != null) {
      final toRemove = <String>[];
      _postTabOwnership.forEach((postId, ownerId) {
        if (ownerId == tabId) {
          toRemove.add(postId);
        }
      });
      for (final postId in toRemove) {
        _visibilityMap.remove(postId);
        _urlMap.remove(postId);
        _postTabOwnership.remove(postId);
      }
    }
  }

  /// Resume after a non-destructive tab switch. Re-evaluates visibility
  /// so the correct video starts playing immediately.
  void resumeFeed({String? tabId}) {
    _evaluate();
  }

  /// Emergency mute all controllers — safety net against audio bleeding during tab switches.
  void muteAll() {
    // Iterate through all alive controllers in pool and set volume to 0
    try {
      for (final postId in _pool.alivePostIds) {
        _pool.peek(postId)?.setVolume(0);
      }
    } catch (_) {}
  }

  /// Called when the user STOPS scrolling (ScrollEndNotification).
  /// Forces an immediate re-evaluation of who should play.
  void evaluateVisibilityImmediately() {
    // Cancel debounce and run immediately
    if (_debounceTimer?.isActive ?? false) _debounceTimer!.cancel();
    _evaluate();
  }

  // ── Internal logic ──────────────────────────────────────────────────────

  /// Core decision: find the BEST candidate, activate it, deactivate the rest.
  ///
  /// Behavior varies by scroll state (Phase 2 — Scroll State Machine):
  ///   idle      → evaluate immediately, play best candidate
  ///   dragging  → evaluate with debounce if slow, skip if fast
  ///   flinging  → skip entirely, pause active video
  ///   settling  → evaluate but wait for idle to play
  void _evaluate() {
    // ── Scroll-state-aware gating ─────────────────────────────────────
    final sm = _scrollState;
    if (sm != null) {
      switch (sm.state.value) {
        case ScrollState.flinging:
          // During fast fling: pause active to save CPU/battery, don't switch.
          _pauseActive();
          return;
        case ScrollState.dragging:
          // If dragging fast (> 800 px/s), skip evaluation.
          if (sm.isFastScroll) return;
          // Slow drag: allow evaluation (debounced externally).
          break;
        case ScrollState.settling:
          // Let evaluation run but we're about to become idle.
          break;
        case ScrollState.idle:
          // Full evaluation.
          break;
      }
    }

    // Safety guard: if called during layout/paint (shouldn't happen after
    // the VisibilityTracker fix, but belt-and-suspenders), defer to next
    // idle phase to avoid "Build scheduled during frame" crashes.
    if (SchedulerBinding.instance.schedulerPhase != SchedulerPhase.idle &&
        SchedulerBinding.instance.schedulerPhase !=
            SchedulerPhase.postFrameCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _evaluate());
      return;
    }

    if (!_appInForeground || !autoPlayEnabled.value) {
      _pauseActive();
      return;
    }

    String? current = _activePostId.value;
    String? winnerId;
    double maxFraction = 0.0;

    // 1. Identify valid candidates (visible enough to matter)
    // We use a "sticky" threshold:
    // - To START playing, needs > 0.65 (AppConstants.videoAutoPlayThreshold -ish)
    // - To KEEP playing, needs > 0.50
    // This hysteresis prevents sound cutting out just because 10% of the video scrolled off.

    // If current is still valid (>50%), favor it unless someone is WAY better
    const double keepThreshold = 0.50;
    const double startThreshold =
        AppConstants.videoAutoPlayThreshold; // Strictly 0.70+

    if (current != null) {
      final currentVis = _visibilityMap[current] ?? 0.0;
      if (currentVis >= keepThreshold) {
        winnerId = current;
        maxFraction = currentVis;
      }
    }

    // Look for a stronger challenger
    _visibilityMap.forEach((id, fraction) {
      // Must be visible enough to start
      if (fraction >= startThreshold) {
        // Switch if we have no winner yet, OR if this one is clearly better
        // (If current is playing at 0.55, and this one is 0.70, maybe switch?
        // Let's say we switch if new > current + 0.1 to avoid flickering)
        if (winnerId == null || fraction > maxFraction + 0.1) {
          winnerId = id;
          maxFraction = fraction;
        }
      }
    });

    // 2. Apply Decision
    if (winnerId != current) {
      _pauseActive(); // Stop old
      if (winnerId != null) {
        _activatePost(winnerId!); // Start new
      } else {
        _activePostId.value = null;
      }
    } else {
      // Same winner - ensure playing if it was paused explicitly
      // (Optional: _pool.play(winnerId) if you want to force resume)
    }
  }

  void _activatePost(String postId) {
    if (_activePostId.value == postId) return;

    // Enforce "Highlander Rule": Only one video plays.
    // 1. Pause the previously active video
    _pauseActive();

    // 2. SAFETY NET: Iterate ALL alive controllers and ensure they are paused/muted
    // This kills "Zombie Audio" from detail pages or background tabs that didn't clean up.
    _muteAllExcept(postId);

    log(
      '▶️ PLAY_REQUEST: $postId (Tab: ${_postTabOwnership[postId]})',
      name: 'PlaybackManager',
    );
    _activePostId.value = postId;

    // Request controller from pool (may trigger async init).
    // Pass tab ownership for proper eviction priority.
    final tabOwner = _postTabOwnership[postId];
    final ctrl = _pool.getOrCreate(
      postId,
      videoUrl: _urlMap[postId],
      tabId: tabOwner,
    );
    if (ctrl != null && ctrl.value.isInitialized) {
      // Already initialized — play immediately.
      ctrl.setVolume(isMuted(postId) ? 0 : 1);
      ctrl.play();
    }
    // If NOT initialized yet, _onReadyStateChanged will auto-play
    // once initialize() completes — no silent dropped play().
  }

  void _pauseActive() {
    final current = _activePostId.value;
    if (current != null) {
      log(
        '⏸️ PAUSE: $current (Tab: ${_postTabOwnership[current]})',
        name: 'PlaybackManager',
      );
      // Don't need URL to pause existing controller
      _pool.peek(current)?.pause();
    }
  }

  /// Safety kill switch: Pauses volume/playback on everything EXCEPT targetId.
  void _muteAllExcept(String targetId) {
    for (final pid in _pool.alivePostIds) {
      if (pid != targetId) {
        final ctrl = _pool.peek(pid);
        if (ctrl != null && ctrl.value.isPlaying) {
          log(
            '🧟 ZOMBIE KILLED: $pid (Tab: ${_postTabOwnership[pid]}) (Was playing in background)',
            name: 'PlaybackManager',
          );
          ctrl.setVolume(0);
          ctrl.pause();
        }
      }
    }
  }

  /// Reactive stream so widgets can listen:
  ///   `Obx(() => manager.isPlaying(postId) ? ... : ...)`
  bool isPlaying(String postId) => _activePostId.value == postId;

  /// Prune stale entries from all maps for postIds no longer in the pool.
  /// Called after aggressive disposal to prevent unbounded map growth.
  void pruneStaleEntries() {
    final alivePostIds = _pool.alivePostIds.toSet();

    // Remove entries from all maps that don't have live controllers
    _visibilityMap.removeWhere((postId, _) => !alivePostIds.contains(postId));
    _urlMap.removeWhere((postId, _) => !alivePostIds.contains(postId));
    _postTabOwnership.removeWhere(
      (postId, _) => !alivePostIds.contains(postId),
    );
    _muteState.removeWhere((postId, _) => !alivePostIds.contains(postId));
  }

  @override
  void onClose() {
    _visibilityMap.clear();
    _debounceTimer?.cancel();
    _zombieHunterTimer?.cancel(); // Cancel zombie hunter
    _readyWatcher?.dispose();
    super.onClose();
  }
}
