import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:video_play_url/core/constants/app_constants.dart';
import 'package:video_play_url/features/splash/splash_controller.dart';

/// BUG FIX: Use GetView<SplashController> so the controller is injected
/// via a proper binding (tag-aware, safe against rebuild re-injection).
class SplashPage extends GetView<SplashController> {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    // Touch controller to ensure it's alive (GetView lazy-finds it).
    // ignore: unnecessary_statements
    controller;

    return Scaffold(
      backgroundColor: AppConstants.brandColor,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Logo / Icon
            const Icon(
              Icons.video_library_rounded,
              size: 80,
              color: Colors.white,
            ),
            const SizedBox(height: 24),
            // Title
            const Text(
              'Nepali Nextdoor',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: Colors.white,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 48),
            // Subtle loader
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                color: Colors.white.withOpacity(0.7),
                strokeWidth: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
