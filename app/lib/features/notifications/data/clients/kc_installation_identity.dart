import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Loads the random Android installation identifier used to register push.
class KcInstallationIdentity {
  const KcInstallationIdentity();

  static const _channel = MethodChannel(
    'id.kantincerdas.app/installation_identity',
  );
  static final _validIdentity = RegExp(
    r'^android-[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
  );

  Future<String?> load() async {
    try {
      final result = await _channel
          .invokeMethod<Object?>('readOrCreate')
          .timeout(const Duration(seconds: 2));
      return result is String && _validIdentity.hasMatch(result)
          ? result
          : null;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    } on TimeoutException {
      return null;
    }
  }
}

final kcInstallationIdentityProvider = Provider<KcInstallationIdentity>(
  (ref) => const KcInstallationIdentity(),
);
