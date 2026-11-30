import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:kantin_cerdas/features/customer/data/models/customer_models.dart';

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
