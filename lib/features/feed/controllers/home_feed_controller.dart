import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:video_play_url/core/constants/feed_type.dart';
import 'package:video_play_url/features/feed/controllers/feed_controller.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// HomeFeedController — orchestrates the twin-tab system.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Owns [TabController] and two child [FeedController]s (via GetX tags).
///
/// Scroll-position preservation strategy:
///   Each FeedController has its own ScrollController. Because both are kept
///   alive simultaneously (via `Get.put` + Offstage / IndexedStack in the
///   widget tree), neither is disposed on tab switch. The PageView / TabBarView
///   keeps both children in memory. On mid-range devices this is acceptable
///   because the list items themselves are lazy (ListView.builder).
/// ─────────────────────────────────────────────────────────────────────────────
class HomeFeedController extends GetxController
    with GetSingleTickerProviderStateMixin {
  late final TabController tabController;

  final activeTab = 0.obs;

  // Child controllers retrieved via tags (Initialized in onInit)
  FeedController get followingFeed =>
      Get.find<FeedController>(tag: FeedType.following.value);
  FeedController get forYouFeed =>
      Get.find<FeedController>(tag: FeedType.forYou.value);

  @override
  void onInit() {
    super.onInit();

    // Register controllers here so they persist alongside HomeFeedController
    // Using permanent: true or just relying on HomeFeedController's lifecycle
    Get.lazyPut(() => FeedController(FeedType.following),
        tag: FeedType.following.value, fenix: true);
    Get.lazyPut(() => FeedController(FeedType.forYou),
        tag: FeedType.forYou.value, fenix: true);

    // Force find them to ensure they are initialized if we need them immediately
    Get.find<FeedController>(tag: FeedType.following.value);
    Get.find<FeedController>(tag: FeedType.forYou.value);

    tabController = TabController(length: 2, vsync: this)
      ..addListener(_onTabChanged);
  }

  void _onTabChanged() {
    if (tabController.indexIsChanging) return; // fire only on settle

    final prev = activeTab.value;
    final next = tabController.index;

    if (prev == next) return;

    activeTab.value = next;

    // Notify outgoing tab to pause videos.
    _controllerForIndex(prev).onTabDeactivated();

    // Notify incoming tab to re-evaluate visibility.
    _controllerForIndex(next).onTabActivated();
  }

  FeedController _controllerForIndex(int index) {
    return index == 0 ? followingFeed : forYouFeed;
  }

  @override
  void onClose() {
    tabController.dispose();
    super.onClose();
  }
}
