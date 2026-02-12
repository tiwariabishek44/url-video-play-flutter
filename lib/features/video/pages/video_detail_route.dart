import 'package:flutter/material.dart';
import 'package:video_play_url/features/feed/domain/entities/feed_item.dart';
import 'package:video_play_url/features/video/pages/video_detail_page.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// VideoDetailRoute — custom PageRoute for smooth video detail transitions.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Key design choices for preventing feed layout shifts:
///
/// 1. **Non-opaque route** — The underlying home feed stays in the render tree.
///    This prevents dispose/rebuild cycles and maintains state.
///
/// 2. **System UI coordination** — We restore the system UI during the exit
///    animation (before the route is popped) so the home page can stabilize
///    its layout while still occluded by this page.
///
/// 3. **Barrier color** — Semi-transparent black allows the home feed to be
///    visible during drag-to-dismiss, creating a "peeking" effect.
///
/// 4. **Slide-up animation** — Natural feel for video detail entry/exit.
/// ─────────────────────────────────────────────────────────────────────────────
class VideoDetailRoute extends PageRouteBuilder<void> {
  VideoDetailRoute({required this.item, required this.resumePosition})
    : super(
        // Don't occlude the underlying route — keeps home feed alive
        opaque: false,
        // Maintain state of underlying routes
        maintainState: true,
        // Disable default barrier (we handle it in the builder)
        barrierDismissible: false,
        barrierColor: null,
        // Twitter-like snappy timing: 250ms open, 200ms close
        transitionDuration: const Duration(milliseconds: 250),
        reverseTransitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (context, animation, secondaryAnimation) {
          return VideoDetailPage(item: item, resumePosition: resumePosition);
        },
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          // Twitter-style: Exponential curve for that "Instant" feel.
          // Starts extremely fast, then decelerates gently.
          final fadeAnimation = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutExpo,
            reverseCurve: Curves.easeInExpo,
          );

          return FadeTransition(opacity: fadeAnimation, child: child);
        },
      );

  final FeedItem item;
  final Duration resumePosition;

  @override
  bool get willDisposeAnimationController => true;
}

/// ─────────────────────────────────────────────────────────────────────────────
/// navigateToVideoDetail — Helper function for consistent navigation.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Handles:
/// 1. Pre-restoring system UI before navigation begins (entering immersive will
///    happen inside VideoDetailPage.initState)
/// 2. Creating the proper route type
/// 3. Returning a cleanup callback for the exit scenario
/// ─────────────────────────────────────────────────────────────────────────────
Future<void> navigateToVideoDetail(
  BuildContext context, {
  required FeedItem item,
  required Duration resumePosition,
}) {
  return Navigator.of(
    context,
  ).push(VideoDetailRoute(item: item, resumePosition: resumePosition));
}
