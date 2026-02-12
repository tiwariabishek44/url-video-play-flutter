import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:video_play_url/core/constants/app_constants.dart'
    show AppConstants;
import 'package:video_play_url/core/di/initial_bindings.dart';
import 'package:video_play_url/features/splash/splash_page.dart';
import 'package:video_play_url/features/video/controllers/playback_manager.dart';

void main() {
  // Set up global error handler FIRST, then initialize bindings
  runZonedGuarded(
    () {
      WidgetsFlutterBinding.ensureInitialized();

      // Catch Flutter framework errors
      FlutterError.onError = (FlutterErrorDetails details) {
        FlutterError.presentError(details);
        _logError(details.exception, details.stack);

        // In release mode, show user-friendly snackbar instead of crashing
        if (kReleaseMode) {
          _showErrorSnackbar('Something went wrong. Please restart the app.');
        }
      };

      // Optimise image cache to prevent OOM
      PaintingBinding.instance.imageCache.maximumSizeBytes =
          AppConstants.imageCacheMaxBytes;
      PaintingBinding.instance.imageCache.maximumSize =
          AppConstants.imageCacheMaxItems;

      // Lock to portrait on low-end devices for consistent layout.
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);

      runApp(const NepaliNextdoorApp());
    },
    // Catch async errors not caught by Flutter
    (error, stack) {
      _logError(error, stack);
      if (kReleaseMode) {
        _showErrorSnackbar('An unexpected error occurred.');
      }
    },
  );
}

/// Log error for debugging and telemetry
void _logError(dynamic error, StackTrace? stack) {
  debugPrint('============ ERROR ============');
  debugPrint(error.toString());
  if (stack != null) {
    debugPrint(stack.toString());
  }
  debugPrint('===============================');

  // TODO: Send to analytics/crashlytics in Phase 6
  // FirebaseCrashlytics.instance.recordError(error, stack);
}

/// Show user-friendly error message
void _showErrorSnackbar(String message) {
  // Use try-catch in case GetX context isn't ready
  try {
    Get.snackbar(
      'Error',
      message,
      snackPosition: SnackPosition.TOP,
      backgroundColor: Colors.red[800],
      colorText: Colors.white,
      duration: const Duration(seconds: 5),
      margin: const EdgeInsets.all(8),
    );
  } catch (e) {
    debugPrint('Could not show error snackbar: $e');
  }
}

/// Global RouteObserver for pages to detect navigation events.
/// Used by HomeFeedPage to know when returning from VideoDetailPage.
final RouteObserver<ModalRoute<void>> routeObserver =
    RouteObserver<ModalRoute<void>>();

class NepaliNextdoorApp extends StatelessWidget {
  const NepaliNextdoorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      debugShowCheckedModeBanner: false,
      showPerformanceOverlay: false, // Show GPU/CPU graphs for debugging
      title: 'Nepali Nextdoor',
      initialBinding: InitialBindings(),
      navigatorObservers: [routeObserver], // Track route changes
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: AppConstants.brandColor),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppConstants.brandColor,
          brightness: Brightness.dark,
        ),
      ),
      home: const SplashPage(),
    );
  }
}

/// Wraps the app root to forward AppLifecycleState to PlaybackManager.
class AppLifecycleWrapper extends StatefulWidget {
  const AppLifecycleWrapper({super.key, required this.child});
  final Widget child;

  @override
  State<AppLifecycleWrapper> createState() => _AppLifecycleWrapperState();
}

class _AppLifecycleWrapperState extends State<AppLifecycleWrapper>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Controller is registered in SplashController.
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final manager = Get.find<PlaybackManager>();
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      manager.onAppPaused();
    } else if (state == AppLifecycleState.resumed) {
      manager.onAppResumed();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
