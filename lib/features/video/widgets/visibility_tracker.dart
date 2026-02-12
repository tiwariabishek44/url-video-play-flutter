import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:video_play_url/features/video/controllers/playback_manager.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// VisibilityRegistry — Central hub for batched scroll-coordinated checks.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Phase 3 upgrade: Instead of N individual reportVisibility() calls per
/// scroll frame, we now:
///   1. Collect ALL visibility fractions in a single pass
///   2. Report the entire batch to PlaybackManager in ONE atomic call
///   3. PlaybackManager evaluates ONCE, not N times
///
/// This eliminates redundant _evaluate() calls and reduces CPU cost from
/// O(N * eval) to O(N + eval) per frame.
/// ─────────────────────────────────────────────────────────────────────────────
class VisibilityRegistry {
  static final Set<_RenderVisibilityTracker> _trackers = {};

  static void register(_RenderVisibilityTracker tracker) {
    _trackers.add(tracker);
  }

  static void unregister(_RenderVisibilityTracker tracker) {
    _trackers.remove(tracker);
  }

  /// Iterates all trackers, collects visibility fractions into a batch,
  /// then reports the batch to PlaybackManager in a single call.
  static void onScroll() {
    if (_trackers.isEmpty) return;

    final Map<String, double> visibilityBatch = {};
    final Map<String, String> urlBatch = {};
    final Map<String, String> tabBatch = {};

    for (final tracker in _trackers) {
      final fraction = tracker.calculateVisibility();
      if (fraction == null) continue; // not attached / no size

      final postId = tracker.postId;
      final lastReported = tracker.lastReported;

      // Dead-zone filter: only include if changed significantly
      if ((fraction - lastReported).abs() > 0.05 || lastReported < 0) {
        tracker.lastReported = fraction;
        visibilityBatch[postId] = fraction;
        if (tracker.videoUrl.isNotEmpty) {
          urlBatch[postId] = tracker.videoUrl;
        }
        if (tracker.tabId != null) {
          tabBatch[postId] = tracker.tabId!;
        }
      }
    }

    // Single atomic batch report — PlaybackManager evaluates ONCE
    if (visibilityBatch.isNotEmpty) {
      try {
        final manager = Get.find<PlaybackManager>();
        manager.reportBatchVisibility(
          visibilityBatch,
          urlBatch: urlBatch,
          tabBatch: tabBatch,
        );
      } catch (_) {
        // PlaybackManager not yet registered
      }
    }
  }
}

/// ─────────────────────────────────────────────────────────────────────────────
/// VisibilityTracker — Passive render object.
/// ─────────────────────────────────────────────────────────────────────────────
class VisibilityTracker extends SingleChildRenderObjectWidget {
  const VisibilityTracker({
    super.key,
    required this.postId,
    required this.videoUrl,
    this.tabId,
    required super.child,
  });

  final String postId;
  final String videoUrl;
  final String? tabId;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderVisibilityTracker(
      postId: postId,
      videoUrl: videoUrl,
      tabId: tabId,
      manager: Get.find<PlaybackManager>(),
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderVisibilityTracker renderObject,
  ) {
    if (renderObject.postId != postId) {
      renderObject.updatePostId(postId);
    }
    renderObject.videoUrl = videoUrl;
    renderObject.tabId = tabId;
  }
}

class _RenderVisibilityTracker extends RenderProxyBox {
  _RenderVisibilityTracker({
    required String postId,
    required this.videoUrl,
    this.tabId,
    required PlaybackManager manager,
  }) : _postId = postId,
       _manager = manager;

  String _postId;
  String get postId => _postId;

  String videoUrl;
  String? tabId;
  final PlaybackManager _manager;
  double _lastReported = -1;
  double get lastReported => _lastReported;
  set lastReported(double v) => _lastReported = v;

  void updatePostId(String newId) {
    if (_postId == newId) return;
    _manager.reportVisibility(_postId, 0.0);
    _postId = newId;
    _lastReported = -1;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    VisibilityRegistry.register(this);
  }

  @override
  void detach() {
    VisibilityRegistry.unregister(this);
    _manager.reportVisibility(postId, 0.0);
    super.detach();
  }

  /// Calculate visibility fraction without reporting it.
  /// Returns null if this render object cannot be measured.
  double? calculateVisibility() {
    if (!attached || !hasSize) return null;

    final viewport = RenderAbstractViewport.of(this);
    // ignore: unnecessary_type_check
    if (viewport is! RenderBox) return null;
    final vpBox = viewport as RenderBox;

    final selfOffset = localToGlobal(Offset.zero);
    final selfRect = selfOffset & size;

    final vpOffset = vpBox.localToGlobal(Offset.zero);
    final vpRect = vpOffset & vpBox.size;

    final intersection = selfRect.intersect(vpRect);

    if (intersection.width <= 0 || intersection.height <= 0) return 0.0;

    final visibleArea = intersection.width * intersection.height;
    final totalArea = selfRect.width * selfRect.height;

    if (totalArea <= 0) return 0.0;

    return (visibleArea / totalArea).clamp(0.0, 1.0);
  }

  /// Legacy per-item report — still used by detach/updatePostId for cleanup.
  void reportVisibility({bool force = false}) {
    final fraction = calculateVisibility();
    if (fraction == null) return;

    if (force || (fraction - _lastReported).abs() > 0.05) {
      _lastReported = fraction;
      _manager.reportVisibility(
        postId,
        fraction,
        videoUrl: videoUrl,
        tabId: tabId,
      );
    }
  }
}
