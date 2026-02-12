import 'dart:async';

/// Circuit breaker exception thrown when circuit is open.
class CircuitBreakerException implements Exception {
  final String message;
  CircuitBreakerException(this.message);
  
  @override
  String toString() => 'CircuitBreakerException: $message';
}

/// Circuit breaker states.
enum CircuitBreakerState { closed, open, halfOpen }

/// Circuit breaker pattern for network resilience.
/// 
/// States:
///   - closed: Normal operation, requests pass through
///   - open: Too many failures, block all requests
///   - halfOpen: Testing recovery with single request
/// 
/// Configuration:
///   - Threshold: 5 failures in 30s → open circuit
///   - Cooldown: 60s before attempting recovery
class CircuitBreaker {
  final String name;
  final int failureThreshold;
  final Duration failureWindow;
  final Duration cooldownDuration;
  
  CircuitBreakerState _state = CircuitBreakerState.closed;
  final List<DateTime> _failures = [];
  DateTime? _lastOpenTime;
  
  CircuitBreaker({
    required this.name,
    this.failureThreshold = 5,
    this.failureWindow = const Duration(seconds: 30),
    this.cooldownDuration = const Duration(seconds: 60),
  });
  
  CircuitBreakerState get state => _state;
  int get failureCount => _failures.length;
  
  /// Execute a function with circuit breaker protection.
  Future<T> execute<T>(Future<T> Function() fn) async {
    // Check if circuit is open
    if (_state == CircuitBreakerState.open) {
      // Check if cooldown period has elapsed
      if (_lastOpenTime != null &&
          DateTime.now().difference(_lastOpenTime!) >= cooldownDuration) {
        // Transition to half-open for recovery test
        _state = CircuitBreakerState.halfOpen;
      } else {
        throw CircuitBreakerException(
          'Circuit breaker is open for $name. Too many recent failures. '
          'Please try again later.',
        );
      }
    }
    
    try {
      final result = await fn();
      _onSuccess();
      return result;
    } catch (e) {
      _onFailure();
      rethrow;
    }
  }
  
  void _onSuccess() {
    // On success in half-open state, close the circuit
    if (_state == CircuitBreakerState.halfOpen) {
      _state = CircuitBreakerState.closed;
      _failures.clear();
    }
  }
  
  void _onFailure() {
    final now = DateTime.now();
    
    // Add failure to history
    _failures.add(now);
    
    // Remove failures outside the window
    _failures.removeWhere((time) => now.difference(time) > failureWindow);
    
    // Check if we've exceeded the threshold
    if (_failures.length >= failureThreshold) {
      _state = CircuitBreakerState.open;
      _lastOpenTime = now;
    } else if (_state == CircuitBreakerState.halfOpen) {
      // Failed recovery attempt, reopen circuit
      _state = CircuitBreakerState.open;
      _lastOpenTime = now;
    }
  }
  
  /// Manually reset the circuit breaker.
  void reset() {
    _state = CircuitBreakerState.closed;
    _failures.clear();
    _lastOpenTime = null;
  }
}
