import 'package:flutter/material.dart';

/// ─────────────────────────────────────────────────────────────────────────────
/// MediaQueryFreeze — Captures and freezes MediaQuery data to prevent
/// layout shifts when overlaying pages change system UI mode.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// Problem:
///   When VideoDetailPage enters immersive mode (hiding nav bar), the underlying
///   HomePage's Scaffold re-layouts to fill the extra space. When returning,
///   the nav bar reappears and the HomePage shrinks — visible as a "black flash"
///   at the bottom during the transition.
///
/// Solution:
///   Freeze the MediaQuery for the home page. It ignores system UI changes
///   caused by overlay pages and maintains its original dimensions throughout.
///
/// Usage:
///   Wrap the page that should NOT react to system UI changes:
///   ```dart
///   Navigator(
///     pages: [
///       MaterialPage(child: MediaQueryFreeze(child: HomePage())),
///       if (showDetail) MaterialPage(child: VideoDetailPage()),
///     ],
///   )
///   ```
/// ─────────────────────────────────────────────────────────────────────────────
class MediaQueryFreeze extends StatefulWidget {
  const MediaQueryFreeze({
    super.key,
    required this.child,
    this.freezeViewInsets = true,
    this.freezeViewPadding = true,
    this.freezePadding = true,
  });

  final Widget child;

  /// Whether to freeze viewInsets (keyboard, system UI overlays).
  final bool freezeViewInsets;

  /// Whether to freeze viewPadding (status bar, navigation bar).
  final bool freezeViewPadding;

  /// Whether to freeze padding (combined safe area).
  final bool freezePadding;

  @override
  State<MediaQueryFreeze> createState() => _MediaQueryFreezeState();
}

class _MediaQueryFreezeState extends State<MediaQueryFreeze> {
  MediaQueryData? _frozenData;

  @override
  Widget build(BuildContext context) {
    final current = MediaQuery.of(context);

    // Capture on first build (when nav bar is visible, normal state)
    _frozenData ??= current;

    // Build frozen data by selectively using captured values
    final frozen = current.copyWith(
      viewInsets: widget.freezeViewInsets ? _frozenData!.viewInsets : null,
      viewPadding: widget.freezeViewPadding ? _frozenData!.viewPadding : null,
      padding: widget.freezePadding ? _frozenData!.padding : null,
    );

    return MediaQuery(data: frozen, child: widget.child);
  }
}

/// ─────────────────────────────────────────────────────────────────────────────
/// SystemUIStableScaffold — A Scaffold wrapper that maintains stable dimensions
/// regardless of system UI visibility changes.
/// ─────────────────────────────────────────────────────────────────────────────
///
/// This is useful when the page might be visible behind an overlay that
/// toggles immersive mode. The content area remains stable.
///
/// Under the hood, it captures the initial bottom padding and maintains it
/// even when the navigation bar disappears/reappears.
/// ─────────────────────────────────────────────────────────────────────────────
class SystemUIStableScaffold extends StatefulWidget {
  const SystemUIStableScaffold({
    super.key,
    this.appBar,
    required this.body,
    this.floatingActionButton,
    this.bottomNavigationBar,
    this.backgroundColor,
    this.resizeToAvoidBottomInset = true,
  });

  final PreferredSizeWidget? appBar;
  final Widget body;
  final Widget? floatingActionButton;
  final Widget? bottomNavigationBar;
  final Color? backgroundColor;
  final bool resizeToAvoidBottomInset;

  @override
  State<SystemUIStableScaffold> createState() => _SystemUIStableScaffoldState();
}

class _SystemUIStableScaffoldState extends State<SystemUIStableScaffold> {
  double? _capturedBottomPadding;

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);

    // Capture the bottom padding on first build (normal state with nav bar)
    _capturedBottomPadding ??= mediaQuery.padding.bottom;

    // Create stable padding that doesn't shrink when nav bar hides
    final stablePadding = mediaQuery.padding.copyWith(
      bottom: _capturedBottomPadding,
    );

    final stableViewPadding = mediaQuery.viewPadding.copyWith(
      bottom: _capturedBottomPadding,
    );

    return MediaQuery(
      data: mediaQuery.copyWith(
        padding: stablePadding,
        viewPadding: stableViewPadding,
      ),
      child: Scaffold(
        appBar: widget.appBar,
        body: widget.body,
        floatingActionButton: widget.floatingActionButton,
        bottomNavigationBar: widget.bottomNavigationBar,
        backgroundColor: widget.backgroundColor,
        resizeToAvoidBottomInset: widget.resizeToAvoidBottomInset,
      ),
    );
  }
}
