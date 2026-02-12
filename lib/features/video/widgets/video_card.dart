import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:video_player/video_player.dart';
import 'package:video_play_url/features/feed/domain/entities/feed_item.dart';
import 'package:video_play_url/features/video/controllers/playback_manager.dart';
import 'package:video_play_url/features/video/controllers/video_player_pool.dart';
import 'package:video_play_url/features/video/widgets/video_overlay.dart';
import 'package:video_play_url/features/video/widgets/visibility_tracker.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// VideoCard — the feed-embedded video tile.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Wrapped in [VisibilityTracker] so the PlaybackManager gets per-frame
/// visibility data for the 70 % rule.
///
/// Wrapped in [RepaintBoundary] to isolate the video texture from the rest
/// of the list. Without this, every frame decoded by the video player would
/// mark the ENTIRE list as needing repaint.
///
/// Phase 9: Uses [AutomaticKeepAliveClientMixin] — the card stays alive while
/// its video is actively playing. Once paused/scrolled away, the keep-alive
/// is released and the ListView can recycle the widget normally.
///
/// TAP ZONES:
///   • Tapping the VIDEO AREA shows/hides the overlay or starts playback.
///   • Navigation to the detail page happens from the non-video parts
///     of the card (author header, text, engagement bar) — see FeedItemCard.
/// ─────────────────────────────────────────────────────────────────────────────
class VideoCard extends StatefulWidget {
  const VideoCard({super.key, required this.item, this.tabId});

  final FeedItem item;
  final String? tabId;

  @override
  State<VideoCard> createState() => _VideoCardState();
}

class _VideoCardState extends State<VideoCard>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive {
    // Keep alive only while this video is actively playing.
    // This is checked lazily by the framework when needed.
    try {
      final manager = Get.find<PlaybackManager>();
      return manager.isPlaying(widget.item.id);
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required by AutomaticKeepAliveClientMixin

    return RepaintBoundary(
      child: VisibilityTracker(
        postId: widget.item.id,
        videoUrl: widget.item.videoUrl ?? '',
        tabId: widget.tabId,
        child: _VideoCardContent(item: widget.item),
      ),
    );
  }
}

class _VideoCardContent extends StatelessWidget {
  const _VideoCardContent({required this.item});

  final FeedItem item;

  @override
  Widget build(BuildContext context) {
    final pool = Get.find<VideoPlayerPool>();
    final manager = Get.find<PlaybackManager>();

    return AspectRatio(
      aspectRatio: item.mediaAspectRatio ?? 16 / 9,
      child: Obx(() {
        final isActive = manager.isPlaying(item.id);
        // Reactive readyState from pool — triggers rebuild when init completes.
        final isReady = pool.readyState[item.id] == true;

        // If ready, we delegate to a widget that listens to the controller for the "first frame" event.
        if (isReady) {
          final controller = pool.peek(item.id);
          if (controller != null) {
            return _VideoContentWithFirstFrame(
              item: item,
              controller: controller,
              isActive: isActive,
              manager: manager,
            );
          }
        }

        // Fallback: Just the thumbnail (Video not ready yet)
        return Stack(
          fit: StackFit.expand,
          children: [
            _buildThumbnail(item),
            const Center(
              child: CircularProgressIndicator(
                color: Colors.white54,
                strokeWidth: 2,
              ),
            ),
            // ── Layer 5: Duration badge (always visible)
            if (item.videoDurationMs != null)
              Positioned(
                right: 8,
                bottom: 8,
                child: _DurationBadge(
                  duration: Duration(milliseconds: item.videoDurationMs!),
                ),
              ),
          ],
        );
      }),
    );
  }

  Widget _buildThumbnail(FeedItem item) {
    if (item.videoThumbnailUrl != null) {
      return CachedNetworkImage(
        imageUrl: item.videoThumbnailUrl!,
        fit: BoxFit.cover,
        memCacheWidth: 720,
        placeholder: (context, url) =>
            Container(color: _parseDominantColor(item.dominantColor)),
        errorWidget: (context, url, error) =>
            Container(color: _parseDominantColor(item.dominantColor)),
      );
    }
    return Container(color: _parseDominantColor(item.dominantColor));
  }
}

/// A smart widget that listens to the controller primarily to detect
/// when the first frame has rendered (position > 0), to fade out the thumbnail.
/// It avoids rebuilding on every frame tick once the video is visible.
class _VideoContentWithFirstFrame extends StatefulWidget {
  const _VideoContentWithFirstFrame({
    required this.item,
    required this.controller,
    required this.isActive,
    required this.manager,
  });

  final FeedItem item;
  final VideoPlayerController controller;
  final bool isActive;
  final PlaybackManager manager;

  @override
  State<_VideoContentWithFirstFrame> createState() =>
      _VideoContentWithFirstFrameState();
}

class _VideoContentWithFirstFrameState
    extends State<_VideoContentWithFirstFrame> {
  bool _hasFirstFrame = false;

  @override
  void initState() {
    super.initState();
    // Allow checking immediately if already playing (e.g. reused controller)
    _checkFrame();
    widget.controller.addListener(_checkFrame);
  }

  @override
  void didUpdateWidget(covariant _VideoContentWithFirstFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_checkFrame);
      _hasFirstFrame = false;
      _checkFrame();
      widget.controller.addListener(_checkFrame);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_checkFrame);
    super.dispose();
  }

  void _checkFrame() {
    if (_hasFirstFrame) return; // Already visible, stop checking to save CPU

    final val = widget.controller.value;
    if (val.isInitialized && val.position > Duration.zero) {
      if (mounted) {
        setState(() => _hasFirstFrame = true);
      }
    }
  }

  Widget _buildThumbnail(FeedItem item) {
    if (item.videoThumbnailUrl != null) {
      return CachedNetworkImage(
        imageUrl: item.videoThumbnailUrl!,
        fit: BoxFit.cover,
        memCacheWidth: 720,
        placeholder: (context, url) =>
            Container(color: _parseDominantColor(item.dominantColor)),
        errorWidget: (context, url, error) =>
            Container(color: _parseDominantColor(item.dominantColor)),
      );
    }
    return Container(color: _parseDominantColor(item.dominantColor));
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // ── Layer 1: Thumbnail (Fade out when first frame detected) ──────
        AnimatedOpacity(
          opacity: _hasFirstFrame ? 0.0 : 1.0,
          duration: const Duration(milliseconds: 300),
          child: _buildThumbnail(widget.item),
        ),

        // ── Layer 2: Video player (Fade in) ──────────────
        AnimatedOpacity(
          opacity: _hasFirstFrame ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 300),
          child: RepaintBoundary(child: VideoPlayer(widget.controller)),
        ),

        // ── Layer 3: Play button (shown when paused) ──────────────────
        if (!widget.isActive)
          GestureDetector(
            onTap: () => widget.manager.requestPlay(widget.item.id),
            child: Container(
              color: Colors.black26, // Semi-transparent scrim
              child: const Center(
                child: Icon(
                  Icons.play_circle_fill,
                  size: 56,
                  color: Colors.white70,
                ),
              ),
            ),
          ),

        // ── Layer 4: Full overlay (seek, play/pause, mute, progress)
        if (widget.isActive)
          VideoOverlay(controller: widget.controller, postId: widget.item.id),

        // ── Layer 5: Duration badge (always visible)
        if (widget.item.videoDurationMs != null)
          Positioned(
            right: 8,
            bottom: 8,
            child: _DurationBadge(
              duration: Duration(milliseconds: widget.item.videoDurationMs!),
            ),
          ),
      ],
    );
  }
}

// ── Duration Badge ────────────────────────────────────────────────────────────

/// Parses a hex color string (e.g. '#2C5F2D') into a [Color].
Color _parseDominantColor(String? hex) {
  if (hex == null || hex.length < 7) return Colors.black12;
  final buffer = StringBuffer();
  buffer.write('FF');
  buffer.write(hex.substring(1)); // strip '#'
  return Color(int.parse(buffer.toString(), radix: 16));
}

class _DurationBadge extends StatelessWidget {
  const _DurationBadge({required this.duration});
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        '$minutes:${seconds.toString().padLeft(2, '0')}',
        style: const TextStyle(color: Colors.white, fontSize: 12),
      ),
    );
  }
}
