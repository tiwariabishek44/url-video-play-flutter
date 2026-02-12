import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:video_play_url/features/feed/domain/entities/feed_item.dart';
import 'package:video_play_url/features/video/controllers/video_player_pool.dart';
import 'package:video_play_url/features/video/pages/video_detail_route.dart';
import 'package:video_play_url/features/video/widgets/video_card.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// FeedItemCard — "Twitter-Style" Flat Layout
/// ─────────────────────────────────────────────────────────────────────────────
class FeedItemCard extends StatelessWidget {
  const FeedItemCard({super.key, required this.item, this.tabId});
  final FeedItem item;
  final String? tabId;

  @override
  Widget build(BuildContext context) {
    return Container(
      // Twitter uses a hairline divider, no shadow/elevation
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Colors.grey.shade200, width: 0.5),
        ),
      ),
      // Reduced padding to 4 for maximum video width
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Left Column: Avatar ───────────────────────────────────────────
          GestureDetector(
            onTap: () {
              // TODO: Navigate to Profile
            },
            child: CircleAvatar(
              radius: 20,
              backgroundColor: Colors.grey.shade200,
              backgroundImage: CachedNetworkImageProvider(item.authorAvatarUrl),
            ),
          ),

          const SizedBox(width: 8), // Reduced gap (12 -> 8)

          // ── Right Column: Content ─────────────────────────────────────────
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Header (Name @handle · time)
                _buildHeader(context),

                // 2. Text Content
                if (item.textContent != null && item.textContent!.isNotEmpty)
                  GestureDetector(
                    onTap: () => _navigateToDetail(context),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        item.textContent!,
                        style: const TextStyle(
                          fontSize: 15,
                          height: 1.3,
                          color: Colors.black, // High contrast
                        ),
                      ),
                    ),
                  ),

                // 3. Media (Video / Image)
                if (item.isVideo || item.isImage) _buildMedia(context),

                // 4. Action Bar
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: _buildActionBar(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      children: [
        // Name
        Flexible(
          child: Text(
            item.authorName,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: Colors.black,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 4),
        // Verified Badge (Mock)
        if (item.authorName.length % 2 == 0) // Randomly verified
          const Icon(Icons.verified, size: 14, color: Colors.blue),
        const SizedBox(width: 4),
        // Handle
        Flexible(
          child: Text(
            '@${item.authorId}',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        // Separator
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            '·',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
          ),
        ),
        // Time
        Text(
          _timeAgo(item.createdAt),
          style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
        ),
        const Spacer(),
        // More Options
        GestureDetector(
          onTap: () {},
          child: Icon(Icons.more_horiz, size: 16, color: Colors.grey.shade500),
        ),
      ],
    );
  }

  Widget _buildMedia(BuildContext context) {
    return GestureDetector(
      onTap: item.isVideo ? () => _navigateToDetail(context) : null,
      child: Container(
        margin: const EdgeInsets.only(top: 4),
        // Twitter uses rounded corners for media (approx 12-16px)
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200, width: 0.5),
        ),
        child: AspectRatio(
          // Default to 0.75 (Taller portrait-style) for bigger video display
          aspectRatio: item.mediaAspectRatio ?? 0.75,
          child: item.isVideo ? _buildVideo(context) : _buildImage(),
        ),
      ),
    );
  }

  Widget _buildVideo(BuildContext context) {
    return Hero(
      tag: 'video_${item.id}',
      child: VideoCard(item: item, tabId: tabId),
    );
  }

  Widget _buildImage() {
    return CachedNetworkImage(
      imageUrl: item.imageUrls.first,
      fit: BoxFit.cover,
      width: double.infinity,
      memCacheWidth: 720, // Memory optimization
      placeholder: (_, __) => Container(color: Colors.grey.shade200),
    );
  }

  Widget _buildActionBar() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _ActionButton(
          icon: CupertinoIcons.chat_bubble,
          count: item.commentCount,
          color: Colors.grey.shade600,
        ),
        _ActionButton(
          icon: CupertinoIcons.arrow_2_squarepath, // Retweet
          count: item.shareCount,
          color: Colors.grey.shade600,
        ),
        _ActionButton(
          icon: item.isLiked ? CupertinoIcons.heart_fill : CupertinoIcons.heart,
          count: item.likeCount,
          color: item.isLiked ? Colors.pink : Colors.grey.shade600,
          activeColor: Colors.pink,
        ),
        _ActionButton(
          icon: CupertinoIcons.chart_bar_alt_fill, // Views
          count: (item.likeCount * 55), // Mock views
          color: Colors.grey.shade600,
        ),
        Icon(CupertinoIcons.share, size: 18, color: Colors.grey.shade600),
      ],
    );
  }

  void _navigateToDetail(BuildContext context) {
    final pool = Get.find<VideoPlayerPool>();
    final position = pool.positionOf(item.id) ?? Duration.zero;
    navigateToVideoDetail(context, item: item, resumePosition: position);
  }

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return '${diff.inSeconds}s';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    return '${diff.inDays}d';
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.count,
    required this.color,
    this.activeColor,
  });

  final IconData icon;
  final int count;
  final Color color;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color), // Small icon size (~18-20px)
        const SizedBox(width: 4),
        if (count > 0)
          Text(
            _formatCount(count),
            style: TextStyle(fontSize: 13, color: color),
          ),
      ],
    );
  }

  String _formatCount(int count) {
    if (count < 1000) return '$count';
    if (count < 1000000) return '${(count / 1000).toStringAsFixed(1)}K';
    return '${(count / 1000000).toStringAsFixed(1)}M';
  }
}
