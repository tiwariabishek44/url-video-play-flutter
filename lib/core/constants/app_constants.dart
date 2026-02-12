/// App-wide constants. Centralised to avoid magic numbers in the codebase.
import 'dart:ui';

abstract final class AppConstants {
  // ── Feed & Pagination ───────────────────────────────────────────────────
  static const int feedPageSize = 20;
  static const int feedPrefetchThreshold =
      5; // items before end to trigger fetch

  // ── Video Playback ──────────────────────────────────────────────────────
  /// Minimum visible fraction (0.0–1.0) before a video auto-plays.
  /// Increased to 0.85 for very large video cards (require almost full view).
  static const double videoAutoPlayThreshold = 0.85;

  /// Maximum concurrent VideoPlayerControllers kept alive in memory.
  /// Tuned for 2-4 GB RAM devices — keep this **low**.
  /// 3 is optimal: 1 active + 2 prefetch buffer. 4 causes memory pressure.
  static const int videoPlayerPoolSize = 3;

  // ── Theme ───────────────────────────────────────────────────────────────
  /// Primary brand color — single source of truth.
  static const Color brandColor = Color(0xFF1E5C97);

  /// How long an off-screen controller survives before being evicted (ms).
  static const int controllerEvictionDelayMs = 2000;

  // ── Bunny CDN ───────────────────────────────────────────────────────────
  static const String bunnyCdnBaseUrl = 'https://vz-xxxxxxxx.b-cdn.net';
  static const String bunnyCdnPullZone = 'your-pull-zone';

  // ── Image Cache ─────────────────────────────────────────────────────────
  /// Max memory-cache size for decoded images (bytes). 100 MB.
  static const int imageCacheMaxBytes = 100 * 1024 * 1024;

  /// Max items in the memory cache.
  static const int imageCacheMaxItems = 200;

  // ── Adaptive Bitrate ────────────────────────────────────────────────────
  /// Priority order: try lowest acceptable quality first on mobile data.
  static const List<int> hlsPreferredHeights = [360, 480, 720, 1080];
}
