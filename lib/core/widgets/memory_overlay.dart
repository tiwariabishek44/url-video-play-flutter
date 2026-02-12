import 'dart:async';
import 'dart:io' show ProcessInfo;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:video_play_url/core/debug/memory_monitor.dart';
import 'package:video_play_url/core/debug/scroll_performance_tracker.dart';
import 'package:video_play_url/features/video/controllers/video_player_pool.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// MemoryOverlay — Visual memory/performance indicator in the top-right corner.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Shows real-time metrics:
///   • Memory usage (RSS) with color-coded pressure indicator
///   • Video player pool status
///   • Frame smoothness score
///   • Expandable for detailed stats
///
/// Automatically updates every 2 seconds. Only shown in debug builds by default.
/// ─────────────────────────────────────────────────────────────────────────────
class MemoryOverlay extends StatefulWidget {
  const MemoryOverlay({super.key, this.showInRelease = false});

  /// If true, shows the overlay even in release builds.
  final bool showInRelease;

  @override
  State<MemoryOverlay> createState() => _MemoryOverlayState();
}

class _MemoryOverlayState extends State<MemoryOverlay> {
  Timer? _timer;
  bool _isExpanded = false;
  int _rssBytes = 0;
  MemoryPressure _pressure = MemoryPressure.nominal;
  int _poolSize = 0;
  int _poolMax = 0;
  double _smoothness = 1.0;
  double _avgFrameMs = 0.0;
  double _p95FrameMs = 0.0;

  @override
  void initState() {
    super.initState();
    _updateMetrics();
    _timer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _updateMetrics(),
    );
  }

  void _updateMetrics() {
    if (!mounted) return;

    setState(() {
      _rssBytes = ProcessInfo.currentRss;

      // Get MemoryMonitor pressure level
      try {
        final monitor = Get.find<MemoryMonitor>();
        _pressure = monitor.pressure.value;
      } catch (_) {
        // Calculate pressure manually if monitor not available
        if (_rssBytes > 450 * 1024 * 1024) {
          _pressure = MemoryPressure.critical;
        } else if (_rssBytes > 300 * 1024 * 1024) {
          _pressure = MemoryPressure.elevated;
        } else {
          _pressure = MemoryPressure.nominal;
        }
      }

      // Get pool stats
      try {
        final pool = Get.find<VideoPlayerPool>();
        _poolSize = pool.poolSize;
        _poolMax = pool.maxSize;
      } catch (_) {
        _poolSize = 0;
        _poolMax = 0;
      }

      // Get performance stats
      try {
        final perf = Get.find<ScrollPerformanceTracker>();
        _smoothness = perf.smoothnessScore;
        _avgFrameMs = perf.avgFrameTimeMs;
        _p95FrameMs = perf.p95FrameTimeMs;
      } catch (_) {
        _smoothness = 1.0;
        _avgFrameMs = 0.0;
        _p95FrameMs = 0.0;
      }
    });
  }

  Color _pressureColor() {
    switch (_pressure) {
      case MemoryPressure.nominal:
        return Colors.green;
      case MemoryPressure.gentle:
        return Colors.yellow[700]!;
      case MemoryPressure.elevated:
        return Colors.orange;
      case MemoryPressure.critical:
        return Colors.red;
    }
  }

  String _formatMB(int bytes) {
    if (bytes <= 0) return '0';
    return (bytes / (1024 * 1024)).toStringAsFixed(0);
  }

  String _pressureEmoji() {
    switch (_pressure) {
      case MemoryPressure.nominal:
        return '✓';
      case MemoryPressure.gentle:
        return '~';
      case MemoryPressure.elevated:
        return '⚠';
      case MemoryPressure.critical:
        return '🔥';
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Only show in debug mode unless explicitly enabled
    if (kReleaseMode && !widget.showInRelease) {
      return const SizedBox.shrink();
    }

    return Positioned(
      top: MediaQuery.of(context).padding.top + 8,
      right: 8,
      child: GestureDetector(
        onTap: () => setState(() => _isExpanded = !_isExpanded),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.6),
            borderRadius: BorderRadius.circular(20),
          ),
          child: _isExpanded ? _buildExpanded() : _buildCompact(),
        ),
      ),
    );
  }

  Widget _buildCompact() {
    return Text(
      'MEM: ${_formatMB(_rssBytes)} MB',
      style: const TextStyle(
        color: Colors.white,
        fontSize: 11,
        fontWeight: FontWeight.bold,
        fontFamily: 'monospace',
      ),
    );
  }

  Widget _buildExpanded() {
    final smoothnessPercent = (_smoothness * 100).toStringAsFixed(0);
    final smoothnessColor = _smoothness > 0.95
        ? Colors.green
        : _smoothness > 0.85
        ? Colors.orange
        : Colors.red;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Memory row
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.memory, color: Colors.white70, size: 14),
            const SizedBox(width: 4),
            Text(
              '${_formatMB(_rssBytes)} MB',
              style: TextStyle(
                color: _pressureColor(),
                fontSize: 12,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
              ),
            ),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: _pressureColor().withOpacity(0.2),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                _pressure.name.toUpperCase(),
                style: TextStyle(
                  color: _pressureColor(),
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        // Pool row
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.videocam, color: Colors.white70, size: 14),
            const SizedBox(width: 4),
            Text(
              'Pool: $_poolSize / $_poolMax',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 11,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        // FPS row
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.speed, color: Colors.white70, size: 14),
            const SizedBox(width: 4),
            Text(
              '$smoothnessPercent% smooth',
              style: TextStyle(
                color: smoothnessColor,
                fontSize: 11,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        // Frame timing
        Text(
          'Avg: ${_avgFrameMs.toStringAsFixed(1)}ms  P95: ${_p95FrameMs.toStringAsFixed(1)}ms',
          style: const TextStyle(
            color: Colors.white54,
            fontSize: 9,
            fontFamily: 'monospace',
          ),
        ),
        const SizedBox(height: 6),
        // Tap to collapse hint
        const Text(
          'tap to collapse',
          style: TextStyle(
            color: Colors.white38,
            fontSize: 8,
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    );
  }
}

/// Wrapper widget that adds MemoryOverlay to any screen.
/// Usage: Wrap your Scaffold with MemoryOverlayWrapper.
class MemoryOverlayWrapper extends StatelessWidget {
  const MemoryOverlayWrapper({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(children: [child, const MemoryOverlay(showInRelease: true)]);
  }
}
