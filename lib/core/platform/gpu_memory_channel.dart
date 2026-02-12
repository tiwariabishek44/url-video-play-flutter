import 'package:flutter/services.dart';

/// Platform channel for querying GPU/texture memory usage.
///
/// Android: Uses ActivityManager.getMemoryInfo()
/// iOS: Uses MTLDevice.currentAllocatedSize
class GpuMemoryChannel {
  static const MethodChannel _channel = MethodChannel(
    'video_play_url/gpu_memory',
  );

  /// Get current GPU memory usage in bytes.
  /// Returns 0 if platform doesn't support or query fails.
  static Future<int> getGpuMemoryBytes() async {
    try {
      final result = await _channel.invokeMethod<int>('getGpuMemory');
      return result ?? 0;
    } on PlatformException {
      // Platform doesn't support GPU memory tracking
      return 0;
    } catch (e) {
      return 0;
    }
  }

  /// Get texture memory usage specifically (Android only).
  /// Returns 0 if platform doesn't support or query fails.
  static Future<int> getTextureMemoryBytes() async {
    try {
      final result = await _channel.invokeMethod<int>('getTextureMemory');
      return result ?? 0;
    } on PlatformException {
      return 0;
    } catch (e) {
      return 0;
    }
  }
}
