/// Retry configuration with exponential backoff.
class RetryConfig {
  final int maxAttempts;
  final Duration initialDelay;
  final double multiplier;
  final Duration maxDelay;
  final double jitterFactor;

  const RetryConfig({
    this.maxAttempts = 3,
    this.initialDelay = const Duration(milliseconds: 500),
    this.multiplier = 2.0,
    this.maxDelay = const Duration(seconds: 5),
    this.jitterFactor = 0.2,
  });

  /// Calculate delay for attempt number (0-indexed).
  Duration getDelay(int attempt) {
    if (attempt < 0) return Duration.zero;

    // Exponential: 500ms, 1s, 2s, 4s (capped at maxDelay)
    final exponentialDelay = initialDelay * (multiplier * attempt);
    final cappedDelay = exponentialDelay > maxDelay
        ? maxDelay
        : exponentialDelay;

    // Add jitter: ±20% randomization to prevent thundering herd
    final jitterRange = cappedDelay * jitterFactor;
    final jitter =
        (DateTime.now().millisecondsSinceEpoch % jitterRange.inMilliseconds) -
        (jitterRange.inMilliseconds ~/ 2);

    return cappedDelay + Duration(milliseconds: jitter);
  }
}

/// Exception indicating a retryable error.
class RetryableException implements Exception {
  final String message;
  final Exception? originalException;

  RetryableException(this.message, {this.originalException});

  @override
  String toString() => 'RetryableException: $message';
}

/// Retry a function with exponential backoff.
Future<T> retryWithBackoff<T>(
  Future<T> Function() fn, {
  RetryConfig config = const RetryConfig(),
  bool Function(Exception)? shouldRetry,
}) async {
  Exception? lastException;

  for (int attempt = 0; attempt < config.maxAttempts; attempt++) {
    try {
      return await fn();
    } on Exception catch (e) {
      lastException = e;

      // Check if we should retry this error
      if (shouldRetry != null && !shouldRetry(e)) {
        rethrow;
      }

      // If last attempt, don't delay
      if (attempt == config.maxAttempts - 1) {
        rethrow;
      }

      // Wait before retry
      final delay = config.getDelay(attempt);
      await Future.delayed(delay);
    }
  }

  // Should never reach here, but satisfy analyzer
  throw lastException ?? Exception('Retry failed with unknown error');
}
