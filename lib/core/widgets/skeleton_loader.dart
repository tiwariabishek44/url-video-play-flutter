import 'package:flutter/material.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// SkeletonLoader — Animated placeholder for loading content.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Provides a shimmer effect that indicates content is loading, improving
/// perceived performance by giving users immediate visual feedback.
///
/// USAGE:
///   SkeletonBox(width: 100, height: 20, borderRadius: 4)
///   SkeletonAvatar(size: 40)
///   SkeletonFeedCard() // Pre-built feed item skeleton
///
/// PSYCHOLOGY:
/// Studies show skeleton screens reduce perceived load time by ~36% compared
/// to spinners, even when actual load time is identical. Users perceive the
/// app as faster because they see "progress" (shapes appearing) rather than
/// waiting passively.
/// ─────────────────────────────────────────────────────────────────────────────

class SkeletonBox extends StatefulWidget {
  const SkeletonBox({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius = 0,
  });

  final double width;
  final double height;
  final double borderRadius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: false);

    _animation = Tween<double>(begin: -1.0, end: 2.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOutSine),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isDark ? Colors.grey[800]! : Colors.grey[300]!;
    final highlightColor = isDark ? Colors.grey[700]! : Colors.grey[100]!;

    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                baseColor,
                highlightColor,
                baseColor,
              ],
              stops: [
                (_animation.value - 0.3).clamp(0.0, 1.0),
                _animation.value.clamp(0.0, 1.0),
                (_animation.value + 0.3).clamp(0.0, 1.0),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Circular skeleton for avatars
class SkeletonAvatar extends StatelessWidget {
  const SkeletonAvatar({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: SkeletonBox(
        width: size,
        height: size,
        borderRadius: size / 2,
      ),
    );
  }
}

/// Pre-built skeleton for feed items (matches FeedItemCard structure)
class SkeletonFeedCard extends StatelessWidget {
  const SkeletonFeedCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Author header skeleton ────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Row(
              children: [
                const SkeletonAvatar(size: 36),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(
                      width: 120,
                      height: 14,
                      borderRadius: 4,
                    ),
                    const SizedBox(height: 4),
                    SkeletonBox(
                      width: 80,
                      height: 12,
                      borderRadius: 4,
                    ),
                  ],
                ),
              ],
            ),
          ),

          // ── Video/Image placeholder (16:9 aspect ratio) ───────────────
          AspectRatio(
            aspectRatio: 16 / 9,
            child: SkeletonBox(
              width: double.infinity,
              height: double.infinity,
              borderRadius: 0,
            ),
          ),

          // ── Text content skeleton ─────────────────────────────────────
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(
                  width: double.infinity,
                  height: 14,
                  borderRadius: 4,
                ),
                const SizedBox(height: 6),
                SkeletonBox(
                  width: double.infinity,
                  height: 14,
                  borderRadius: 4,
                ),
                const SizedBox(height: 6),
                SkeletonBox(
                  width: 200,
                  height: 14,
                  borderRadius: 4,
                ),
              ],
            ),
          ),

          // ── Engagement bar skeleton ───────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Row(
              children: [
                SkeletonBox(width: 60, height: 12, borderRadius: 4),
                const SizedBox(width: 16),
                SkeletonBox(width: 60, height: 12, borderRadius: 4),
                const SizedBox(width: 16),
                SkeletonBox(width: 60, height: 12, borderRadius: 4),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Skeleton for video thumbnails (used during prefetch)
class SkeletonVideoThumbnail extends StatelessWidget {
  const SkeletonVideoThumbnail({super.key, this.aspectRatio = 16 / 9});

  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: aspectRatio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          SkeletonBox(
            width: double.infinity,
            height: double.infinity,
            borderRadius: 0,
          ),
          // Play icon in center
          Center(
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: Colors.black26,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.play_arrow,
                size: 40,
                color: Colors.white38,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Skeleton for text-only posts
class SkeletonTextPost extends StatelessWidget {
  const SkeletonTextPost({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Author
            Row(
              children: [
                const SkeletonAvatar(size: 36),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 120, height: 14, borderRadius: 4),
                    const SizedBox(height: 4),
                    SkeletonBox(width: 80, height: 12, borderRadius: 4),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Text lines
            SkeletonBox(width: double.infinity, height: 14, borderRadius: 4),
            const SizedBox(height: 6),
            SkeletonBox(width: double.infinity, height: 14, borderRadius: 4),
            const SizedBox(height: 6),
            SkeletonBox(width: double.infinity, height: 14, borderRadius: 4),
            const SizedBox(height: 6),
            SkeletonBox(width: 180, height: 14, borderRadius: 4),
            const SizedBox(height: 12),

            // Engagement
            Row(
              children: [
                SkeletonBox(width: 60, height: 12, borderRadius: 4),
                const SizedBox(width: 16),
                SkeletonBox(width: 60, height: 12, borderRadius: 4),
                const SizedBox(width: 16),
                SkeletonBox(width: 60, height: 12, borderRadius: 4),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
