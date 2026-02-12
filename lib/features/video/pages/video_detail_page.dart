import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:video_player/video_player.dart';
import 'package:video_play_url/features/feed/domain/entities/feed_item.dart';
import 'package:video_play_url/features/video/controllers/playback_manager.dart';
import 'package:video_play_url/features/video/controllers/video_player_pool.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// VideoDetailPage — Twitter-style full-screen immersive video playback.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Design:
///   • Full black background, no AppBar, no comments section.
///   • Video centered at its natural aspect ratio (letterboxed if landscape).
///   • Gradient overlays at top (close + mute) and bottom (author + engagement).
///   • Auto-hiding controls (3 s), tap anywhere to toggle.
///   • Close button (×) top-left, or system back gesture.
///   • Immersive sticky system UI while on this page.
///
/// Uses the same Position Passing strategy as before — grabs the SAME
/// controller from the Pool, seeks to the captured position, plays.
/// ─────────────────────────────────────────────────────────────────────────────
class VideoDetailPage extends StatefulWidget {
  const VideoDetailPage({
    super.key,
    required this.item,
    required this.resumePosition,
  });

  final FeedItem item;
  final Duration resumePosition;

  @override
  State<VideoDetailPage> createState() => _VideoDetailPageState();
}

class _VideoDetailPageState extends State<VideoDetailPage> {
  final _pool = Get.find<VideoPlayerPool>();
  final _manager = Get.find<PlaybackManager>();

  VideoPlayerController? _controller;
  bool _isReady = false;
  VoidCallback? _initListener;

  // ── Overlay / controls state ────────────────────────────────────────────
  final _showControls = true.obs;
  Timer? _hideTimer;
  final _currentPosition = Duration.zero.obs;
  final _totalDuration = Duration.zero.obs;
  VoidCallback? _videoListener;

  // ── Drag-to-dismiss state ───────────────────────────────────────────────
  double _dragOffset = 0.0;
  bool _isDragging = false;

  /// Tracks whether we've pre-restored system UI during a drag gesture.
  /// This allows the underlying home feed to stabilize its layout WHILE
  /// the user is still dragging (and we're still occluding the view).
  bool _hasPreRestoredUI = false;

  /// Threshold at which to pre-restore system UI during drag.
  /// Lower than the dismiss threshold (100px) to give layout time to settle.
  static const double _uiRestoreThreshold = 40.0;

  @override
  void initState() {
    super.initState();

    // Fix Layout Glitch: Go immersive IMMEDIATELY to prevent "jump" after transition.
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    _controller = _pool.getOrCreate(
      widget.item.id,
      videoUrl: widget.item.videoUrl,
    );

    if (_controller != null) {
      _videoListener = _onVideoTick;

      if (_controller!.value.isInitialized) {
        _isReady = true;
        _smartResume(); // Use smart resume
        _controller!.addListener(_videoListener!);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _manager.forceActivate(widget.item.id);
        });
      } else {
        _initListener = () {
          if (_controller!.value.isInitialized && !_isReady) {
            setState(() => _isReady = true);
            _smartResume(); // Use smart resume
            _controller!.addListener(_videoListener!);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _manager.forceActivate(widget.item.id);
            });
            _controller!.removeListener(_initListener!);
            _initListener = null;
          }
        };
        _controller!.addListener(_initListener!);
      }
    }

    _scheduleHide();
  }

  /// Avoids seeking if we are essentially already there (within 200ms).
  /// This prevents the "pause/seek/play" stutter.
  void _smartResume() {
    if (_controller == null) return;

    final current = _controller!.value.position;
    final target = widget.resumePosition;
    final diff = (current - target).abs().inMilliseconds;

    // If within 200ms, just let it play. Don't seek.
    if (diff > 200) {
      _controller!.seekTo(target);
    }
    // Ensure we are playing
    if (!_controller!.value.isPlaying) {
      _controller!.play();
    }
  }

  /// Flag to prevent multiple exit attempts (from drag + back button race).
  bool _isExiting = false;

  /// Handles the exit animation sequence with layout stabilization:
  ///
  /// 1. Restore System UI (Status/Nav bars) *while* VideoPage is still visible.
  /// 2. Wait 2 frames for the underlying HomePage to resize/re-layout *behind*
  ///    this page (which is still occluding the view).
  /// 3. Pop the page — revealing a stable, already-laid-out home feed.
  ///
  /// This prevents the "visual jolt/shift" of the Home content after the pop
  /// because all layout changes happen while this page is still visible.
  Future<void> _handleExit() async {
    // Prevent duplicate exits from simultaneous triggers
    if (_isExiting) return;
    _isExiting = true;

    // Stop any active timers
    _hideTimer?.cancel();

    // Step 1: Restore system UI while we're still visible
    await SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );

    // Step 2: Wait for layout stabilization — 2 frames is sufficient for:
    //   Frame 1: Flutter receives new MediaQuery → marks home page dirty
    //   Frame 2: Home page rebuilds + layout pass completes
    await _waitFrames(2);

    // Step 3: Pop now that underlying layout is stable
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  /// Waits for [count] frames to complete. Used for layout stabilization.
  Future<void> _waitFrames(int count) async {
    for (var i = 0; i < count; i++) {
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  /// Handles exit specifically from drag-to-dismiss gesture.
  ///
  /// Since system UI was pre-restored during the drag (when threshold was
  /// exceeded), we only need to wait for layout stabilization before popping.
  Future<void> _handleExitFromDrag() async {
    if (_isExiting) return;
    _isExiting = true;

    _hideTimer?.cancel();

    // If drag exceeded threshold, system UI was already restored.
    // If not (fast swipe), restore it now.
    if (!_hasPreRestoredUI) {
      await SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: SystemUiOverlay.values,
      );
    }

    // Wait for layout stabilization
    await _waitFrames(2);

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    // Safety fallback: ensure UI is restored if we exited abnormally
    // (e.g. app lifecycle change or parent pop).
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );

    if (_initListener != null && _controller != null) {
      _controller!.removeListener(_initListener!);
    }
    if (_videoListener != null && _controller != null) {
      _controller!.removeListener(_videoListener!);
    }
    _hideTimer?.cancel();
    _manager.returnToFeed();
    super.dispose();
  }

  // ── Video tick → update seek bar observables ────────────────────────────
  void _onVideoTick() {
    if (_controller == null) return;
    _currentPosition.value = _controller!.value.position;
    _totalDuration.value = _controller!.value.duration;
  }

  // ── Controls auto-hide ──────────────────────────────────────────────────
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

  // ── Play / Pause / Mute / Seek ──────────────────────────────────────────
  void _togglePlayPause() {
    if (_manager.isPlaying(widget.item.id)) {
      _manager.requestPause(widget.item.id);
    } else {
      _manager.requestPlay(widget.item.id);
    }
    _scheduleHide();
  }

  void _toggleMute() {
    _manager.toggleMute(widget.item.id);
    _scheduleHide();
  }

  void _seekRelative(int seconds) {
    if (_controller == null) return;
    final current = _controller!.value.position;
    final target = current + Duration(seconds: seconds);
    _controller!.seekTo(target);
    _scheduleHide();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  // ── Build ───────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false, // Intercept back button to handle UI restoration manually
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleExit();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: GestureDetector(
          onTap: _toggleControls,
          // ── Drag-down-to-dismiss ─────────────────────────────────────
          onVerticalDragStart: (_) {
            _isDragging = true;
            _hasPreRestoredUI = false;
          },
          onVerticalDragUpdate: (d) {
            if (!_isDragging) return;
            setState(
              () => _dragOffset = (_dragOffset + d.delta.dy).clamp(0.0, 300.0),
            );

            // Pre-restore system UI when drag exceeds threshold.
            // This allows the home feed to stabilize its layout WHILE
            // we're still dragging and occluding the view.
            if (!_hasPreRestoredUI && _dragOffset > _uiRestoreThreshold) {
              _hasPreRestoredUI = true;
              SystemChrome.setEnabledSystemUIMode(
                SystemUiMode.manual,
                overlays: SystemUiOverlay.values,
              );
            }
          },
          onVerticalDragEnd: (d) {
            _isDragging = false;
            if (_dragOffset > 100 ||
                (d.primaryVelocity != null && d.primaryVelocity! > 600)) {
              // Exit — system UI already restored if drag exceeded threshold
              _handleExitFromDrag();
            } else {
              // Cancelled — snap back and restore immersive mode if needed
              setState(() => _dragOffset = 0);
              if (_hasPreRestoredUI) {
                _hasPreRestoredUI = false;
                SystemChrome.setEnabledSystemUIMode(
                  SystemUiMode.immersiveSticky,
                );
              }
            }
          },
          child: AnimatedContainer(
            duration: _isDragging
                ? Duration.zero
                : const Duration(milliseconds: 200),
            transform: Matrix4.translationValues(0, _dragOffset, 0),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // ── Video layer ───────────────────────────────────────────
                _buildVideoLayer(),

                // ── Controls overlay ──────────────────────────────────────
                _buildControlsOverlay(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _flightShuttleBuilder(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection flightDirection,
    BuildContext fromHeroContext,
    BuildContext toHeroContext,
  ) {
    // 1. Try to get the active controller for this item from the pool
    final pool = Get.find<VideoPlayerPool>();
    final controller = pool.peek(widget.item.id);

    // 2. If the controller is valid and ready, display the live video texture.
    if (controller != null && controller.value.isInitialized) {
      return AspectRatio(
        // Use the item's aspect ratio to ensure the flight shape matches
        aspectRatio: widget.item.mediaAspectRatio ?? 16 / 9,
        // Return the bare VideoPlayer to keep it lightweight (no overlays)
        child: VideoPlayer(controller),
      );
    }

    // 3. Fallback: If video isn't ready, show the destination widget's child
    //    (usually the thumbnail or loading state).
    final Hero hero = toHeroContext.widget as Hero;
    return hero.child;
  }

  // ── Video + thumbnail ───────────────────────────────────────────────────
  Widget _buildVideoLayer() {
    return Center(
      child: Hero(
        tag: 'video_${widget.item.id}',
        flightShuttleBuilder: _flightShuttleBuilder,
        child: AspectRatio(
          aspectRatio: widget.item.mediaAspectRatio ?? 16 / 9,
          child: RepaintBoundary(
            child: Obx(() {
              // Trigger rebuilds on tick to check position
              final pos = _currentPosition.value;
              final controller = _controller;

              // Logic: Only hide thumbnail if we have a valid Frame rendered.
              // "pos > Duration.zero" is a proxy for "first frame rendered".
              final showVideo =
                  controller != null &&
                  controller.value.isInitialized &&
                  pos > Duration.zero;

              return Stack(
                fit: StackFit.expand,
                children: [
                  // ── Layer 1: Thumbnail (Fade out only when video renders)
                  AnimatedOpacity(
                    opacity: showVideo ? 0.0 : 1.0,
                    duration: const Duration(milliseconds: 300),
                    child: widget.item.videoThumbnailUrl != null
                        ? CachedNetworkImage(
                            imageUrl: widget.item.videoThumbnailUrl!,
                            fit: BoxFit.cover,
                            memCacheWidth: 1080,
                          )
                        : Container(color: Colors.black),
                  ),

                  // ── Layer 2: Video texture (Fade in)
                  if (controller != null && _isReady)
                    AnimatedOpacity(
                      opacity: showVideo ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 300),
                      child: VideoPlayer(controller),
                    ),

                  // Spinner while initialising.
                  if (!_isReady)
                    const Center(
                      child: CircularProgressIndicator(
                        color: Colors.white54,
                        strokeWidth: 2,
                      ),
                    ),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }

  // ── Full-screen controls overlay ────────────────────────────────────────
  Widget _buildControlsOverlay(BuildContext context) {
    return Obx(() {
      final visible = _showControls.value;
      return AnimatedOpacity(
        opacity: visible ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 200),
        child: IgnorePointer(
          ignoring: !visible,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // ── Top gradient ──────────────────────────────────────────
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 120,
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.black54, Colors.transparent],
                    ),
                  ),
                ),
              ),

              // ── Bottom gradient ───────────────────────────────────────
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                height: 260,
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [Colors.black87, Colors.transparent],
                    ),
                  ),
                ),
              ),

              // ── Top bar: Close × · Mute 🔊 ──────────────────────────
              Positioned(
                top: MediaQuery.of(context).padding.top + 8,
                left: 4,
                right: 4,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      onPressed: _handleExit, // Use proper exit handling
                      icon: const Icon(
                        Icons.close,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                    Obx(
                      () => IconButton(
                        onPressed: _toggleMute,
                        icon: Icon(
                          _manager.isMuted(widget.item.id)
                              ? Icons.volume_off
                              : Icons.volume_up,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // ── Centre: ◀10 s  ▶⏸  10 s▶ ────────────────────────────
              Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _CircleButton(
                      icon: Icons.replay_10,
                      onTap: () => _seekRelative(-10),
                    ),
                    const SizedBox(width: 32),
                    Obx(
                      () => _CircleButton(
                        icon: _manager.isPlaying(widget.item.id)
                            ? Icons.pause_circle_filled
                            : Icons.play_circle_fill,
                        onTap: _togglePlayPause,
                        size: 56,
                      ),
                    ),
                    const SizedBox(width: 32),
                    _CircleButton(
                      icon: Icons.forward_10,
                      onTap: () => _seekRelative(10),
                    ),
                  ],
                ),
              ),

              // ── Bottom section: author + engagement + seek bar ───────
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: SafeArea(top: false, child: _buildBottomSection()),
              ),
            ],
          ),
        ),
      );
    });
  }

  // ── Author + caption + engagement + seek bar ────────────────────────────
  Widget _buildBottomSection() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Author row ──────────────────────────────────────────────
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                child: ClipOval(
                  child: CachedNetworkImage(
                    imageUrl: widget.item.authorAvatarUrl,
                    width: 36,
                    height: 36,
                    fit: BoxFit.cover,
                    memCacheWidth: 72,
                    placeholder: (_, __) => Container(color: Colors.grey[700]),
                    errorWidget: (_, __, ___) =>
                        Icon(Icons.person, color: Colors.grey[400]),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.item.authorName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      '@${widget.item.authorId}',
                      style: TextStyle(color: Colors.grey[400], fontSize: 12),
                    ),
                  ],
                ),
              ),
              OutlinedButton(
                onPressed: () {},
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white54),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Follow', style: TextStyle(fontSize: 13)),
              ),
            ],
          ),

          // ── Caption ─────────────────────────────────────────────────
          if (widget.item.textContent != null &&
              widget.item.textContent!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                widget.item.textContent!,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),

          const SizedBox(height: 12),

          // ── Engagement row ──────────────────────────────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _EngagementIcon(
                icon: widget.item.isLiked
                    ? Icons.favorite
                    : Icons.favorite_border,
                label: '${widget.item.likeCount}',
                color: widget.item.isLiked ? Colors.red : Colors.white70,
              ),
              _EngagementIcon(
                icon: Icons.chat_bubble_outline,
                label: '${widget.item.commentCount}',
              ),
              _EngagementIcon(
                icon: Icons.repeat,
                label: '${widget.item.shareCount}',
              ),
              const _EngagementIcon(icon: Icons.bookmark_border, label: ''),
              const _EngagementIcon(icon: Icons.ios_share_outlined, label: ''),
            ],
          ),

          const SizedBox(height: 12),

          // ── Seek bar + timestamps ───────────────────────────────────
          _buildSeekBar(),
        ],
      ),
    );
  }

  // ── Draggable seek bar with time labels ─────────────────────────────────
  Widget _buildSeekBar() {
    return Obx(() {
      final totalMs = _totalDuration.value.inMilliseconds;
      final currentMs = _currentPosition.value.inMilliseconds;
      final fraction = totalMs > 0
          ? (currentMs / totalMs).clamp(0.0, 1.0)
          : 0.0;

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => _seekTo(d.localPosition.dx, constraints),
                onHorizontalDragUpdate: (d) =>
                    _seekTo(d.localPosition.dx, constraints),
                child: SizedBox(
                  height: 24,
                  child: CustomPaint(
                    size: Size(constraints.maxWidth, 24),
                    painter: _SeekBarPainter(fraction: fraction),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _fmt(_currentPosition.value),
                style: const TextStyle(color: Colors.white60, fontSize: 11),
              ),
              Text(
                _fmt(_totalDuration.value),
                style: const TextStyle(color: Colors.white60, fontSize: 11),
              ),
            ],
          ),
        ],
      );
    });
  }

  void _seekTo(double localX, BoxConstraints constraints) {
    if (_controller == null || !_isReady) return;
    final clamped = localX.clamp(0.0, constraints.maxWidth);
    final frac = clamped / constraints.maxWidth;
    final target = _controller!.value.duration * frac;
    _controller!.seekTo(target);
    _scheduleHide();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Private helper widgets
// ─────────────────────────────────────────────────────────────────────────────

class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.icon,
    required this.onTap,
    this.size = 32,
  });
  final IconData icon;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Icon(icon, color: Colors.white, size: size),
    );
  }
}

class _EngagementIcon extends StatelessWidget {
  const _EngagementIcon({required this.icon, required this.label, this.color});
  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20, color: color ?? Colors.white70),
        if (label.isNotEmpty) ...[
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(color: color ?? Colors.white70, fontSize: 12),
          ),
        ],
      ],
    );
  }
}

class _SeekBarPainter extends CustomPainter {
  _SeekBarPainter({required this.fraction});
  final double fraction;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;

    // Background track.
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width, y),
      Paint()
        ..color = Colors.white24
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );

    // Progress fill.
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width * fraction, y),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );

    // Thumb circle.
    canvas.drawCircle(
      Offset(size.width * fraction, y),
      5,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _SeekBarPainter old) => old.fraction != fraction;
}
