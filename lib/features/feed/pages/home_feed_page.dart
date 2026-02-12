import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:video_play_url/core/widgets/memory_overlay.dart';
import 'package:video_play_url/core/widgets/skeleton_loader.dart';
import 'package:video_play_url/features/feed/controllers/feed_controller.dart';
import 'package:video_play_url/features/feed/controllers/home_feed_controller.dart';
import 'package:video_play_url/features/feed/widgets/feed_item_card.dart';
import 'package:video_play_url/main.dart' show routeObserver;

/// ─────────────────────────────────────────────────────────────────────────────
/// HomeFeedPage — Twitter-style top-bar with "Following" / "For You" tabs.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Uses [RouteAware] to detect when returning from VideoDetailPage and
/// restore system UI (status bar + navigation bar) that may have been hidden.
/// ─────────────────────────────────────────────────────────────────────────────
class HomeFeedPage extends StatefulWidget {
  const HomeFeedPage({super.key});

  @override
  State<HomeFeedPage> createState() => _HomeFeedPageState();
}

class _HomeFeedPageState extends State<HomeFeedPage> with RouteAware {
  HomeFeedController get controller => Get.find<HomeFeedController>();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Subscribe to route changes
    routeObserver.subscribe(this, ModalRoute.of(context)!);
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    super.dispose();
  }

  /// Called when a route has been popped off and this page becomes visible again.
  /// This is the KEY fix — ensures system UI is always visible on the feed.
  @override
  void didPopNext() {
    // Restore system UI when returning from VideoDetailPage (or any overlay)
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MemoryOverlayWrapper(
      child: Scaffold(
        body: NestedScrollView(
          headerSliverBuilder: (_, __) => [
            SliverAppBar(
              floating: true,
              snap: true,
              title: const Text(
                'Nepali Nextdoor',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              bottom: TabBar(
                controller: controller.tabController,
                indicatorColor: Theme.of(context).colorScheme.primary,
                tabs: const [
                  Tab(text: 'Following'),
                  Tab(text: 'For You'),
                ],
              ),
            ),
          ],
          body: TabBarView(
            controller: controller.tabController,
            children: [
              _FeedTabBody(feedController: controller.followingFeed),
              _FeedTabBody(feedController: controller.forYouFeed),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeedTabBody extends StatefulWidget {
  const _FeedTabBody({required this.feedController});
  final FeedController feedController;

  @override
  State<_FeedTabBody> createState() => _FeedTabBodyState();
}

/// Uses [AutomaticKeepAliveClientMixin] to prevent the feed tab from being
/// disposed when navigating to the video detail page or switching tabs.
/// This is critical for maintaining scroll position and avoiding rebuilds.
class _FeedTabBodyState extends State<_FeedTabBody>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required by AutomaticKeepAliveClientMixin

    // PERFORMANCE FIX: Single Obx that observes all state changes at once.
    // Previously had nested Obx causing double rebuilds.
    return Obx(() {
      // Observe all reactive values in ONE place
      final isLoading = widget.feedController.isLoading.value;
      final hasError = widget.feedController.hasError.value;
      final itemCount = widget.feedController.items.length;

      // Loading state - show skeleton screens (perceived performance boost)
      if (isLoading && itemCount == 0) {
        return ListView.builder(
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 5, // Show 5 skeleton cards
          itemBuilder: (_, __) => const SkeletonFeedCard(),
        );
      }

      // Error state
      if (hasError && itemCount == 0) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Something went wrong.'),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: widget.feedController.refresh,
                child: const Text('Retry'),
              ),
            ],
          ),
        );
      }

      // Feed list — NO additional Obx wrapper needed here since we
      // already observed items.length above. ListView.builder handles
      // lazy child creation efficiently.
      return RefreshIndicator(
        onRefresh: widget.feedController.refresh,
        child: NotificationListener<ScrollNotification>(
          onNotification: widget.feedController.onScrollNotification,
          child: ListView.builder(
            // PageStorageKey preserves scroll position across navigations
            key: PageStorageKey<String>(
              'feed_${widget.feedController.feedType.value}',
            ),
            controller: widget.feedController.scrollController,
            addAutomaticKeepAlives: false,
            // Reduced cacheExtent — let prefetch pipeline handle preparation
            cacheExtent: 300,
            itemCount: itemCount + 1, // +1 for loader
            itemBuilder: (context, index) {
              if (index >= itemCount) {
                return _PaginationLoader(feedController: widget.feedController);
              }

              final item = widget.feedController.items[index];

              // RepaintBoundary per feed card — isolates repaints.
              return RepaintBoundary(
                child: FeedItemCard(
                  item: item,
                  tabId: widget.feedController.feedType.value,
                ),
              );
            },
          ),
        ),
      );
    });
  }
}

class _PaginationLoader extends StatelessWidget {
  const _PaginationLoader({required this.feedController});
  final FeedController feedController;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (feedController.isLoadingMore.value) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        );
      }
      return const SizedBox(height: 24);
    });
  }
}
