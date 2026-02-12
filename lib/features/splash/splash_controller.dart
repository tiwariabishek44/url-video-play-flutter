import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:video_play_url/core/utils/cache_warmer.dart';
import 'package:video_play_url/core/widgets/media_query_freeze.dart';
import 'package:video_play_url/features/feed/controllers/home_feed_controller.dart';
import 'package:video_play_url/features/feed/pages/home_feed_page.dart';
import 'package:video_play_url/features/video/controllers/video_player_pool.dart';
import 'package:video_play_url/main.dart'; // To access AppLifecycleWrapper if needed, or import where it is defined

class SplashController extends GetxController {
  @override
  void onReady() {
    super.onReady();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    final startTime = DateTime.now();

    // 0. Warm caches (fonts, shaders, images) for smooth initial experience
    // Run in background — don't block data fetching
    final context = Get.context;
    if (context != null) {
      CacheWarmer.warmAll(context).catchError((e) {
        debugPrint('Cache warming failed (non-critical): $e');
      });
    }

    // 1. Initialize the Home controller (which in turn inits the FeedControllers)
    // We put it here so it stays alive when we navigate to the page.
    final homeCtrl = Get.put(HomeFeedController(), permanent: true);

    // 2. Fetch data for BOTH feeds in parallel so both tabs are ready.
    final followingFeed = homeCtrl.followingFeed;
    final forYouFeed = homeCtrl.forYouFeed;

    await Future.wait([
      followingFeed.refresh(),
      forYouFeed.refresh(),
    ]);

    // 3. New Requirement: Fetch & Pre-buffer top 3 videos from the active tab.
    final feedCtrl = followingFeed; // default tab
    final videosToPreload = feedCtrl.items
        .where((item) => item.isVideo && item.videoUrl != null)
        .take(3)
        .toList();

    if (videosToPreload.isNotEmpty) {
      final pool = Get.find<VideoPlayerPool>();

      // Start buffering all 3 immediately
      final preloadMap = {
        for (var item in videosToPreload) item.id: item.videoUrl!,
      };
      pool.prewarm(preloadMap);

      // Wait ONLY for the first video to be ready (Critical for UX)
      // The other 2 will continue buffering in the background.
      final firstId = videosToPreload.first.id;

      await Future.any([
        // Poll every 50ms until first video is ready
        Stream.periodic(const Duration(milliseconds: 50))
            .map((_) => pool.readyState[firstId] == true)
            .firstWhere((isReady) => isReady),
        // Max wait 3.5s (longer timeout to ensure buffer fills)
        Future.delayed(const Duration(milliseconds: 3500)),
      ]);
    }

    // 4. Ensure Splash is visible for at least 2 seconds (User asked for 2s)
    final elapsed = DateTime.now().difference(startTime);
    const minSplashDuration = Duration(milliseconds: 2000);
    if (elapsed < minSplashDuration) {
      await Future.delayed(minSplashDuration - elapsed);
    }

    // 5. Navigate with Fade Transition
    // Wrap with MediaQueryFreeze to prevent layout shifts when VideoDetailPage
    // enters/exits immersive mode. The home page maintains stable dimensions.
    Get.off(
      () => const AppLifecycleWrapper(
        child: MediaQueryFreeze(child: HomeFeedPage()),
      ),
      transition: Transition.fade,
      duration: const Duration(milliseconds: 800),
    );
  }
}
