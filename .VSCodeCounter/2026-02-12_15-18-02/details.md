# Details

Date : 2026-02-12 15:18:02

Directory /home/master-x/Desktop/update/video_play_url/lib

Total : 44 files,  5456 codes, 1533 comments, 1007 blanks, all 7996 lines

[Summary](results.md) / Details / [Diff Summary](diff.md) / [Diff Details](diff-details.md)

## Files
| filename | language | code | comment | blank | total |
| :--- | :--- | ---: | ---: | ---: | ---: |
| [lib/core/constants/app\_constants.dart](/lib/core/constants/app_constants.dart) | Dart | 15 | 16 | 10 | 41 |
| [lib/core/constants/feed\_type.dart](/lib/core/constants/feed_type.dart) | Dart | 6 | 1 | 2 | 9 |
| [lib/core/debug/getx\_controller\_auditor.dart](/lib/core/debug/getx_controller_auditor.dart) | Dart | 133 | 42 | 30 | 205 |
| [lib/core/debug/image\_cache\_monitor.dart](/lib/core/debug/image_cache_monitor.dart) | Dart | 118 | 31 | 24 | 173 |
| [lib/core/debug/memory\_monitor.dart](/lib/core/debug/memory_monitor.dart) | Dart | 199 | 45 | 42 | 286 |
| [lib/core/debug/performance\_profiler.dart](/lib/core/debug/performance_profiler.dart) | Dart | 79 | 64 | 19 | 162 |
| [lib/core/debug/scroll\_performance\_tracker.dart](/lib/core/debug/scroll_performance_tracker.dart) | Dart | 88 | 26 | 23 | 137 |
| [lib/core/debug/subscription\_registry.dart](/lib/core/debug/subscription_registry.dart) | Dart | 105 | 36 | 25 | 166 |
| [lib/core/di/initial\_bindings.dart](/lib/core/di/initial_bindings.dart) | Dart | 47 | 16 | 7 | 70 |
| [lib/core/network/api\_client.dart](/lib/core/network/api_client.dart) | Dart | 4 | 2 | 1 | 7 |
| [lib/core/network/circuit\_breaker.dart](/lib/core/network/circuit_breaker.dart) | Dart | 69 | 22 | 16 | 107 |
| [lib/core/network/connectivity\_service.dart](/lib/core/network/connectivity_service.dart) | Dart | 57 | 16 | 13 | 86 |
| [lib/core/network/retry\_policy.dart](/lib/core/network/retry_policy.dart) | Dart | 56 | 10 | 15 | 81 |
| [lib/core/platform/gpu\_memory\_channel.dart](/lib/core/platform/gpu_memory_channel.dart) | Dart | 26 | 9 | 4 | 39 |
| [lib/core/services/analytics\_service.dart](/lib/core/services/analytics_service.dart) | Dart | 61 | 41 | 16 | 118 |
| [lib/core/services/feature\_flag\_service.dart](/lib/core/services/feature_flag_service.dart) | Dart | 70 | 51 | 20 | 141 |
| [lib/core/state/optimistic\_action\_manager.dart](/lib/core/state/optimistic_action_manager.dart) | Dart | 143 | 69 | 35 | 247 |
| [lib/core/utils/cache\_warmer.dart](/lib/core/utils/cache_warmer.dart) | Dart | 81 | 49 | 20 | 150 |
| [lib/core/utils/rate\_limiter.dart](/lib/core/utils/rate_limiter.dart) | Dart | 50 | 9 | 12 | 71 |
| [lib/core/widgets/error\_boundary.dart](/lib/core/widgets/error_boundary.dart) | Dart | 88 | 16 | 12 | 116 |
| [lib/core/widgets/media\_query\_freeze.dart](/lib/core/widgets/media_query_freeze.dart) | Dart | 77 | 44 | 21 | 142 |
| [lib/core/widgets/memory\_overlay.dart](/lib/core/widgets/memory_overlay.dart) | Dart | 264 | 26 | 24 | 314 |
| [lib/core/widgets/skeleton\_loader.dart](/lib/core/widgets/skeleton_loader.dart) | Dart | 249 | 30 | 26 | 305 |
| [lib/features/feed/controllers/feed\_controller.dart](/lib/features/feed/controllers/feed_controller.dart) | Dart | 192 | 62 | 39 | 293 |
| [lib/features/feed/controllers/home\_feed\_controller.dart](/lib/features/feed/controllers/home_feed_controller.dart) | Dart | 37 | 17 | 15 | 69 |
| [lib/features/feed/controllers/prefetch\_scheduler.dart](/lib/features/feed/controllers/prefetch_scheduler.dart) | Dart | 254 | 71 | 51 | 376 |
| [lib/features/feed/controllers/scroll\_state\_manager.dart](/lib/features/feed/controllers/scroll_state_manager.dart) | Dart | 100 | 44 | 31 | 175 |
| [lib/features/feed/data/repositories/feed\_repository\_impl.dart](/lib/features/feed/data/repositories/feed_repository_impl.dart) | Dart | 218 | 16 | 20 | 254 |
| [lib/features/feed/domain/entities/feed\_item.dart](/lib/features/feed/domain/entities/feed_item.dart) | Dart | 67 | 17 | 11 | 95 |
| [lib/features/feed/domain/repositories/feed\_repository.dart](/lib/features/feed/domain/repositories/feed_repository.dart) | Dart | 15 | 4 | 5 | 24 |
| [lib/features/feed/pages/home\_feed\_page.dart](/lib/features/feed/pages/home_feed_page.dart) | Dart | 129 | 17 | 15 | 161 |
| [lib/features/feed/state/persistent\_feed\_state.dart](/lib/features/feed/state/persistent_feed_state.dart) | Dart | 114 | 53 | 31 | 198 |
| [lib/features/feed/widgets/feed\_item\_card.dart](/lib/features/feed/widgets/feed_item_card.dart) | Dart | 196 | 15 | 19 | 230 |
| [lib/features/splash/splash\_controller.dart](/lib/features/splash/splash_controller.dart) | Dart | 63 | 15 | 14 | 92 |
| [lib/features/splash/splash\_page.dart](/lib/features/splash/splash_page.dart) | Dart | 45 | 7 | 4 | 56 |
| [lib/features/video/controllers/playback\_manager.dart](/lib/features/video/controllers/playback_manager.dart) | Dart | 263 | 116 | 55 | 434 |
| [lib/features/video/controllers/video\_player\_pool.dart](/lib/features/video/controllers/video_player_pool.dart) | Dart | 200 | 60 | 48 | 308 |
| [lib/features/video/pages/video\_detail\_page.dart](/lib/features/video/pages/video_detail_page.dart) | Dart | 646 | 101 | 79 | 826 |
| [lib/features/video/pages/video\_detail\_route.dart](/lib/features/video/pages/video_detail_route.dart) | Dart | 68 | 35 | 7 | 110 |
| [lib/features/video/services/texture\_pool.dart](/lib/features/video/services/texture_pool.dart) | Dart | 124 | 101 | 38 | 263 |
| [lib/features/video/widgets/video\_card.dart](/lib/features/video/widgets/video_card.dart) | Dart | 146 | 33 | 22 | 201 |
| [lib/features/video/widgets/video\_overlay.dart](/lib/features/video/widgets/video_overlay.dart) | Dart | 236 | 40 | 37 | 313 |
| [lib/features/video/widgets/visibility\_tracker.dart](/lib/features/video/widgets/visibility_tracker.dart) | Dart | 141 | 25 | 31 | 197 |
| [lib/main.dart](/lib/main.dart) | Dart | 117 | 13 | 18 | 148 |

[Summary](results.md) / Details / [Diff Summary](diff.md) / [Diff Details](diff-details.md)