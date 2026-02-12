import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// ScrollState — finite state machine for scroll behavior.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Facebook/Twitter-style state machine that replaces the binary
/// `isScrolling` flag. Each state drives different behavior:
///
///   idle      → Evaluate visibility, play best candidate, allow prefetch
///   dragging  → Slow: debounced evaluation. Fast: skip evaluation
///   flinging  → Skip ALL evaluation, pause active, no allocations
///   settling  → Prepare but don't play, evaluate on completion
///
/// State transitions:
///   idle → dragging         on ScrollStartNotification
///   dragging → flinging     on UserScrollNotification(idle) + high velocity
///   dragging → idle         on ScrollEndNotification (low velocity release)
///   flinging → settling     when velocity drops below threshold
///   settling → idle         on ScrollEndNotification
/// ─────────────────────────────────────────────────────────────────────────────
enum ScrollState { idle, dragging, flinging, settling }

class ScrollStateManager extends GetxController {
  // ── Public reactive state ─────────────────────────────────────────────
  final Rx<ScrollState> state = ScrollState.idle.obs;

  /// Current absolute scroll velocity in pixels/second.
  final RxDouble scrollVelocity = 0.0.obs;

  /// Scroll direction: positive = down (toward end), negative = up.
  final RxDouble scrollDirection = 0.0.obs;

  // ── Thresholds ────────────────────────────────────────────────────────
  /// Velocity above this = "fast scroll" → fling behavior.
  static const double flingVelocityThreshold = 1500.0; // px/s

  /// Velocity below this while flinging → transition to settling.
  static const double settleVelocityThreshold = 300.0; // px/s

  /// Velocity above this during drag → suppress evaluation.
  static const double fastDragThreshold = 800.0; // px/s

  // ── Internal tracking ─────────────────────────────────────────────────
  DateTime? _lastScrollTime;
  double _lastScrollOffset = 0.0;
  Timer? _velocityDecayTimer;

  // ── Callbacks ─────────────────────────────────────────────────────────
  /// Fires when state transitions. Components subscribe for behavior changes.
  final _onStateChange = <void Function(ScrollState prev, ScrollState next)>[];

  void addStateListener(void Function(ScrollState prev, ScrollState next) cb) {
    _onStateChange.add(cb);
  }

  void removeStateListener(
    void Function(ScrollState prev, ScrollState next) cb,
  ) {
    _onStateChange.remove(cb);
  }

  // ── Convenience getters ───────────────────────────────────────────────
  bool get isIdle => state.value == ScrollState.idle;
  bool get isDragging => state.value == ScrollState.dragging;
  bool get isFlinging => state.value == ScrollState.flinging;
  bool get isSettling => state.value == ScrollState.settling;
  bool get isScrolling => state.value != ScrollState.idle;
  bool get isFastScroll => scrollVelocity.value > fastDragThreshold && !isIdle;

  // ── Core API: Process scroll notifications ────────────────────────────

  /// Feed every ScrollNotification from the ListView into this method.
  /// Returns false to allow notification propagation.
  bool onScrollNotification(ScrollNotification notification) {
    if (notification is ScrollStartNotification) {
      _onScrollStart(notification);
    } else if (notification is ScrollUpdateNotification) {
      _onScrollUpdate(notification);
    } else if (notification is ScrollEndNotification) {
      _onScrollEnd(notification);
    } else if (notification is UserScrollNotification) {
      _onUserScrollDirectionChange(notification);
    }
    return false; // Don't consume — let other listeners see it
  }

  // ── State transitions ─────────────────────────────────────────────────

  void _onScrollStart(ScrollStartNotification n) {
    _lastScrollTime = DateTime.now();
    _lastScrollOffset = n.metrics.pixels;
    _velocityDecayTimer?.cancel();

    _transition(ScrollState.dragging);
  }

  void _onScrollUpdate(ScrollUpdateNotification n) {
    final now = DateTime.now();
    final dt = _lastScrollTime != null
        ? now.difference(_lastScrollTime!).inMicroseconds / 1e6
        : 0.016; // ~60fps fallback

    if (dt > 0.001) {
      // Avoid divide by zero for sub-ms updates
      final delta = n.metrics.pixels - _lastScrollOffset;
      final velocity = (delta / dt).abs();

      // Exponential moving average for smooth velocity tracking
      scrollVelocity.value = scrollVelocity.value * 0.3 + velocity * 0.7;
      scrollDirection.value = delta;
    }

    _lastScrollTime = now;
    _lastScrollOffset = n.metrics.pixels;

    // State machine: dragging → flinging when velocity exceeds threshold
    if (state.value == ScrollState.dragging &&
        scrollVelocity.value > flingVelocityThreshold) {
      _transition(ScrollState.flinging);
    }

    // State machine: flinging → settling when velocity drops
    if (state.value == ScrollState.flinging &&
        scrollVelocity.value < settleVelocityThreshold) {
      _transition(ScrollState.settling);
    }
  }

  void _onScrollEnd(ScrollEndNotification n) {
    // Start a short decay timer — sometimes ScrollEnd fires while momentum
    // is still settling. Give it 50ms to confirm truly idle.
    _velocityDecayTimer?.cancel();
    _velocityDecayTimer = Timer(const Duration(milliseconds: 50), () {
      scrollVelocity.value = 0.0;
      _transition(ScrollState.idle);
    });
  }

  void _onUserScrollDirectionChange(UserScrollNotification n) {
    // When user lifts finger during a drag, if velocity was high,
    // the framework starts a ballistic simulation (fling).
    if (n.direction == ScrollDirection.idle &&
        state.value == ScrollState.dragging) {
      if (scrollVelocity.value > flingVelocityThreshold) {
        _transition(ScrollState.flinging);
      }
      // Otherwise stays in dragging until ScrollEnd
    }
  }

  void _transition(ScrollState next) {
    final prev = state.value;
    if (prev == next) return;

    state.value = next;

    // Notify listeners
    for (final cb in _onStateChange) {
      cb(prev, next);
    }
  }

  @override
  void onClose() {
    _velocityDecayTimer?.cancel();
    _onStateChange.clear();
    super.onClose();
  }
}
