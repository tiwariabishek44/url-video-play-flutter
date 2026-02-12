/// Token bucket rate limiter for controlling request rates.
///
/// Use this to prevent overwhelming services with too many requests.
/// The bucket refills at a constant rate, and requests consume tokens.
class RateLimiter {
  final int maxTokens;
  final Duration refillDuration;
  final int refillAmount;

  int _tokens;
  DateTime _lastRefill;

  RateLimiter({
    required this.maxTokens,
    this.refillDuration = const Duration(seconds: 1),
    int? refillAmount,
  }) : _tokens = maxTokens,
       _lastRefill = DateTime.now(),
       refillAmount = refillAmount ?? maxTokens;

  /// Try to consume a token. Returns true if successful, false if rate limited.
  bool tryConsume({int tokens = 1}) {
    _refill();

    if (_tokens >= tokens) {
      _tokens -= tokens;
      return true;
    }

    return false;
  }

  /// Wait until tokens are available, then consume.
  Future<void> consume({int tokens = 1}) async {
    while (!tryConsume(tokens: tokens)) {
      // Calculate wait time until next refill
      final timeSinceLastRefill = DateTime.now().difference(_lastRefill);
      final timeUntilNextRefill = refillDuration - timeSinceLastRefill;

      if (timeUntilNextRefill.inMilliseconds > 0) {
        await Future.delayed(timeUntilNextRefill);
      } else {
        await Future.delayed(const Duration(milliseconds: 100));
      }
    }
  }

  void _refill() {
    final now = DateTime.now();
    final elapsed = now.difference(_lastRefill);

    if (elapsed >= refillDuration) {
      final refills = elapsed.inMilliseconds ~/ refillDuration.inMilliseconds;
      _tokens = (_tokens + (refillAmount * refills)).clamp(0, maxTokens);
      _lastRefill = now;
    }
  }

  /// Get current available tokens.
  int get availableTokens {
    _refill();
    return _tokens;
  }

  /// Reset the rate limiter to full capacity.
  void reset() {
    _tokens = maxTokens;
    _lastRefill = DateTime.now();
  }
}
