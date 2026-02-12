/// Domain-layer model — zero dependency on any framework.
///
/// These are plain Dart classes. JSON serialisation lives in the data layer.
class FeedItem {
  const FeedItem({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.authorAvatarUrl,
    required this.createdAt,
    required this.contentType,
    this.textContent,
    this.imageUrls = const [],
    this.videoUrl,
    this.videoDurationMs,
    this.videoThumbnailUrl,
    this.mediaAspectRatio,
    this.dominantColor,
    this.likeCount = 0,
    this.commentCount = 0,
    this.shareCount = 0,
    this.isLiked = false,
  });

  final String id;
  final String authorId;
  final String authorName;
  final String authorAvatarUrl;
  final DateTime createdAt;

  /// 'text' | 'image' | 'video' — kept as String for forward-compat.
  final String contentType;

  // ── Text ─────────────────────────────────────────────────────────────
  final String? textContent;

  // ── Image ────────────────────────────────────────────────────────────
  /// Could be 1..N images for a gallery post.
  final List<String> imageUrls;

  // ── Video / HLS ──────────────────────────────────────────────────────
  /// Full Bunny CDN HLS URL (.m3u8).
  final String? videoUrl;
  final int? videoDurationMs;
  final String? videoThumbnailUrl;

  // ── Layout Stability (Phase 5) ──────────────────────────────────────
  /// Server-provided aspect ratio for media content (width / height).
  /// Used to reserve exact space in layout BEFORE content loads.
  /// Eliminates layout shifts / jumping feed during scroll.
  final double? mediaAspectRatio;

  /// Hex color string (e.g. '#3B7A9E') for instant placeholder rendering.
  /// Costs only 7 bytes in the API response but provides immediate visual.
  final String? dominantColor;

  // ── Engagement ───────────────────────────────────────────────────────
  final int likeCount;
  final int commentCount;
  final int shareCount;
  final bool isLiked;

  bool get isVideo => contentType == 'video' && videoUrl != null;
  bool get isImage => contentType == 'image' && imageUrls.isNotEmpty;
  bool get isText => contentType == 'text';

  /// Shallow copy with overrides — used by local optimistic-update logic.
  FeedItem copyWith({
    int? likeCount,
    bool? isLiked,
    int? commentCount,
    int? shareCount,
  }) {
    return FeedItem(
      id: id,
      authorId: authorId,
      authorName: authorName,
      authorAvatarUrl: authorAvatarUrl,
      createdAt: createdAt,
      contentType: contentType,
      textContent: textContent,
      imageUrls: imageUrls,
      videoUrl: videoUrl,
      videoDurationMs: videoDurationMs,
      videoThumbnailUrl: videoThumbnailUrl,
      mediaAspectRatio: mediaAspectRatio,
      dominantColor: dominantColor,
      likeCount: likeCount ?? this.likeCount,
      commentCount: commentCount ?? this.commentCount,
      shareCount: shareCount ?? this.shareCount,
      isLiked: isLiked ?? this.isLiked,
    );
  }
}
