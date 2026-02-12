import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:video_player/video_player.dart';
import 'package:video_play_url/features/video/controllers/playback_manager.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// VideoOverlay — custom HUD over the playing video.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Contains:
///   • Play / Pause toggle (centre)
///   • Mute / Unmute toggle (top-right)
///   • ±10 s seek (double-tap left / right)
///   • Draggable progress bar
///
/// GESTURE FIGHTING SOLUTION:
///   The progress bar is wrapped in a [GestureDetector] whose
///   `onHorizontalDragStart` immediately calls
///   `Scrollable.maybeOf(context)?.position.hold(() {})`.
///   This **freezes the parent ListView** for the duration of the drag,
///   then releases on `onHorizontalDragEnd`.
///
///   The entire overlay uses `HitTestBehavior.opaque` to prevent taps
///   from falling through to the scroll view.
/// ─────────────────────────────────────────────────────────────────────────────
class VideoOverlay extends StatefulWidget {
  const VideoOverlay({
    super.key,
    required this.controller,
    required this.postId,
  });

  final VideoPlayerController controller;
  final String postId;

  @override
  State<VideoOverlay> createState() => _VideoOverlayState();
}

class _VideoOverlayState extends State<VideoOverlay> {
  // Default to hidden when video starts playing (per user request)
  final _showControls = false.obs;
  Timer? _hideTimer;

  /// Holds the parent scroll when the user is dragging the seek bar.
  ScrollHoldController? _scrollHold;

  // Progress tracking.
  final _currentPosition = Duration.zero.obs;
  final _totalDuration = Duration.zero.obs;

  late final VoidCallback _videoListener;
  PlaybackManager get _manager => Get.find<PlaybackManager>();

  @override
  void initState() {
    super.initState();
    _videoListener = _onVideoTick;
    widget.controller.addListener(_videoListener);
    // REMOVED: _scheduleHide();
    // We don't want controls to flash on start. They appear only on tap.
  }

  @override
  void dispose() {
    widget.controller.removeListener(_videoListener);
    _hideTimer?.cancel();
    _scrollHold?.cancel();
    super.dispose();
  }

  void _onVideoTick() {
    _currentPosition.value = widget.controller.value.position;
    _totalDuration.value = widget.controller.value.duration;
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      _showControls.value = false;
    });
  }

  void _toggleControls() {
    _showControls.value = !_showControls.value;
    if (_showControls.value) _scheduleHide();
  }

  // ── Play / Pause ────────────────────────────────────────────────────────
  void _togglePlayPause() {
    if (_manager.isPlaying(widget.postId)) {
      // BUG FIX: Was calling clearVisibility() which nukes the ENTIRE
      // visibility map for ALL posts. Now we only pause this single post.
      _manager.requestPause(widget.postId);
    } else {
      _manager.requestPlay(widget.postId);
    }
    _scheduleHide();
  }

  // ── Mute (shared via PlaybackManager) ───────────────────────────────────
  void _toggleMute() {
    _manager.toggleMute(widget.postId);
    _scheduleHide();
  }

  // ── Seek ±10 s ──────────────────────────────────────────────────────────
  void _seekRelative(int seconds) {
    final current = widget.controller.value.position;
    final target = current + Duration(seconds: seconds);
    widget.controller.seekTo(target);
    _scheduleHide();
  }

  // ── Drag-to-seek (with scroll lock) ─────────────────────────────────────

  void _onSeekDragStart(DragStartDetails details) {
    // Freeze the parent ListView so horizontal drag doesn't scroll.
    // Use maybeOf to avoid crash when there is no Scrollable ancestor
    // (e.g. inside VideoDetailPage where the video is in a Column, not a List).
    final scrollable = Scrollable.maybeOf(context);
    _scrollHold = scrollable?.position.hold(() {});
  }

  void _onSeekDragUpdate(
    DragUpdateDetails details,
    BoxConstraints constraints,
  ) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;

    final localX = details.localPosition.dx.clamp(0.0, constraints.maxWidth);
    final fraction = localX / constraints.maxWidth;
    final total = widget.controller.value.duration;
    final target = total * fraction;
    widget.controller.seekTo(target);
  }

  void _onSeekDragEnd(DragEndDetails details) {
    _scrollHold?.cancel();
    _scrollHold = null;
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggleControls,
      child: Obx(() {
        if (!_showControls.value) {
          return const SizedBox.expand(); // invisible, still captures taps
        }

        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Colors.black45],
              stops: [0.5, 1.0],
            ),
          ),
          child: Stack(
            children: [
              // ── Top-right: Mute toggle ──────────────────────────────────
              Positioned(
                top: 8,
                right: 8,
                child: Obx(
                  () => _OverlayButton(
                    icon: _manager.isMuted(widget.postId)
                        ? Icons.volume_off
                        : Icons.volume_up,
                    onTap: _toggleMute,
                    size: 22,
                  ),
                ),
              ),

              // ── Centre column: controls + progress bar ──────────────────
              Column(
                children: [
                  const Spacer(),

                  // ── Middle row: ◀ 10s | ▶⏸ | 10s ▶ ────────────────────
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _OverlayButton(
                        icon: Icons.replay_10,
                        onTap: () => _seekRelative(-10),
                      ),
                      Obx(
                        () => _OverlayButton(
                          icon: _manager.isPlaying(widget.postId)
                              ? Icons.pause_circle_filled
                              : Icons.play_circle_fill,
                          onTap: _togglePlayPause,
                          size: 40,
                        ),
                      ),
                      _OverlayButton(
                        icon: Icons.forward_10,
                        onTap: () => _seekRelative(10),
                      ),
                    ],
                  ),

                  const Spacer(),

                  // ── Bottom: draggable progress bar ──────────────────────
                  LayoutBuilder(
                    builder: (context, constraints) {
                      return GestureDetector(
                        onHorizontalDragStart: _onSeekDragStart,
                        onHorizontalDragUpdate: (d) =>
                            _onSeekDragUpdate(d, constraints),
                        onHorizontalDragEnd: _onSeekDragEnd,
                        child: Obx(() {
                          final total = _totalDuration.value.inMilliseconds;
                          final current = _currentPosition.value.inMilliseconds;
                          final fraction = total > 0
                              ? (current / total).clamp(0.0, 1.0)
                              : 0.0;

                          return SizedBox(
                            height: 32,
                            child: CustomPaint(
                              size: Size(constraints.maxWidth, 32),
                              painter: _ProgressBarPainter(fraction: fraction),
                            ),
                          );
                        }),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        );
      }),
    );
  }
}

// ── Overlay Icon Button ───────────────────────────────────────────────────────
class _OverlayButton extends StatelessWidget {
  const _OverlayButton({
    required this.icon,
    required this.onTap,
    this.size = 28,
  });
  final IconData icon;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: const BoxDecoration(
          color: Colors.black38,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: size),
      ),
    );
  }
}

// ── Custom painter for the progress bar ───────────────────────────────────────
class _ProgressBarPainter extends CustomPainter {
  _ProgressBarPainter({required this.fraction});
  final double fraction;

  @override
  void paint(Canvas canvas, Size size) {
    final trackY = size.height / 2;
    final trackPaint = Paint()
      ..color = Colors.white30
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    // Background track.
    canvas.drawLine(Offset(0, trackY), Offset(size.width, trackY), trackPaint);

    // Progress fill.
    final fillPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(0, trackY),
      Offset(size.width * fraction, trackY),
      fillPaint,
    );

    // Thumb circle.
    canvas.drawCircle(
      Offset(size.width * fraction, trackY),
      6,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _ProgressBarPainter oldDelegate) =>
      oldDelegate.fraction != fraction;
}
