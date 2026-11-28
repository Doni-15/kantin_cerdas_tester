import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef KcUnauthorizedRefreshHandler =
    Future<String?> Function({
      required String failedBearerToken,
      required int expectedEpoch,
    });

/// Jembatan ringan antara [KcHttpClient] dan [AuthController] untuk
/// single-flight runtime access-token refresh tanpa menciptakan
/// `CircularDependencyError` pada grafik provider Riverpod.
class KcAuthRefreshBridge {
  KcUnauthorizedRefreshHandler? _handler;

  Future<void> Function(String token, int epoch)? sessionRejected;

  void register(KcUnauthorizedRefreshHandler handler) {
    _handler = handler;
  }

  void clear([KcUnauthorizedRefreshHandler? expected]) {
    if (expected == null || identical(_handler, expected)) {
      _handler = null;
      sessionRejected = null;
    }
  }

  Future<String?> refreshOnUnauthorized({
    required String failedBearerToken,
    required int expectedEpoch,
  }) async {
    final handler = _handler;
    if (handler == null) return null;
    return handler(
      failedBearerToken: failedBearerToken,
      expectedEpoch: expectedEpoch,
    );
  }
}

final kcAuthRefreshBridgeProvider = Provider<KcAuthRefreshBridge>(
  (ref) => KcAuthRefreshBridge(),
);
