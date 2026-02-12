import 'package:video_play_url/core/constants/feed_type.dart';
import 'package:video_play_url/features/feed/domain/entities/feed_item.dart';

/// Clean-Architecture repository contract.
abstract class FeedRepository {
  /// Returns a page of feed items.
  /// [cursor] is an opaque pagination token from the previous response.
  Future<FeedPage> fetchFeed({
    required FeedType type,
    String? cursor,
    int pageSize = 20,
  });
}

class FeedPage {
  const FeedPage({required this.items, this.nextCursor, this.hasMore = true});

  final List<FeedItem> items;

  /// Opaque server-side cursor. `null` means no more pages.
  final String? nextCursor;
  final bool hasMore;
}
