class AiCircuitBreaker {
  AiCircuitBreaker({
    required this.failureThreshold,
    required this.cooldown,
    required this.rpmLimit,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final int failureThreshold;
  final Duration cooldown;
  final int rpmLimit;
  final DateTime Function() _clock;

  int _consecutiveFailures = 0;
  DateTime? _openUntil;
  final List<DateTime> _recentRequests = [];

  bool get isCircuitOpen {
    final openUntil = _openUntil;
    if (openUntil == null) return false;
    if (_clock().isBefore(openUntil)) return true;
    _openUntil = null;
    _consecutiveFailures = 0;
    return false;
  }

  /// Checks both circuit state and per-minute project rate cap without mutating
  /// unless allowed (`true`).
  bool tryAcquireSlot() {
    if (isCircuitOpen) return false;
    final now = _clock();
    final cutoff = now.subtract(const Duration(minutes: 1));
    _recentRequests.removeWhere((ts) => ts.isBefore(cutoff));
    if (_recentRequests.length >= rpmLimit) {
      return false;
    }
    _recentRequests.add(now);
    return true;
  }

  void recordSuccess() {
    _consecutiveFailures = 0;
    _openUntil = null;
  }

  void recordFailure({bool immediateOpen = false}) {
    if (immediateOpen) {
      _consecutiveFailures = failureThreshold;
      _openUntil = _clock().add(cooldown);
      return;
    }
    _consecutiveFailures += 1;
    if (_consecutiveFailures >= failureThreshold) {
      _openUntil = _clock().add(cooldown);
    }
  }
}
