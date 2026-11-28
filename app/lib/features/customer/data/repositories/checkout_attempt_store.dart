import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/customer/data/models/customer_models.dart';

final checkoutOfflineProvider = StreamProvider.autoDispose<bool>((ref) async* {
  final connectivity = Connectivity();
  bool offline(List<ConnectivityResult> values) =>
      values.isEmpty ||
      values.every((value) => value == ConnectivityResult.none);
  yield offline(await connectivity.checkConnectivity());
  yield* connectivity.onConnectivityChanged.map(offline).distinct();
});

final checkoutAttemptStoreProvider = Provider((ref) {
  final account = ref.watch(
    authControllerProvider.select((s) => s.account?.id),
  );
  final base = ref.watch(kcAppConfigProvider).apiV1BaseUri;
  if (account == null) throw StateError('Sesi checkout diperlukan.');
  return CheckoutAttemptStore('$base/$account');
});

class CheckoutAttemptStore {
  CheckoutAttemptStore(String scope)
    : _key = 'checkout_${base64Url.encode(utf8.encode(scope))}';
  final String _key;
  static const _storage = FlutterSecureStorage();

  Future<CheckoutAttemptDto?> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return null;
    return CheckoutAttemptDto.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> write(CheckoutAttemptDto attempt) => _storage.write(
    key: _key,
    value: jsonEncode({
      'attempt_id': attempt.attemptId,
      'cart_version': attempt.cartVersion,
      'payload_hash': attempt.payloadHash,
    }),
  );

  Future<void> clear() => _storage.delete(key: _key);
}
