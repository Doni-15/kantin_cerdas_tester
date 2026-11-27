import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kantin_cerdas/features/auth/data/auth_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('PKCE S256 mengikat browser dan callback pada satu percobaan', () async {
    FlutterSecureStorage.setMockInitialValues({});
    late Uri authorization;
    final platform = AuthPlatform(
      openBrowser: (uri) async {
        authorization = uri;
        return true;
      },
    );
    await platform.launchGoogle(Uri.parse('https://qa.example.test'));
    expect(authorization.path, '/auth/v1/authorize');
    final params = authorization.queryParameters;
    expect(params['provider'], 'google');
    expect(params['code_challenge_method'], 's256');
    final redirect = Uri.parse(params['redirect_to']!);
    final callback = redirect.replace(
      queryParameters: {...redirect.queryParameters, 'code': 'provider-code'},
    );
    final resumed = AuthPlatform();
    expect(
      await resumed.consumeGoogleCallback(callback.replace(host: 'other')),
      isNull,
    );
    expect(
      await resumed.consumeGoogleCallback(
        callback.replace(
          queryParameters: {
            'kc_state': 'unrelated-attempt',
            'code': 'provider-code',
          },
        ),
      ),
      isNull,
    );
    final result = await resumed.consumeGoogleCallback(callback);
    expect(result?.code, 'provider-code');
    expect(result?.origin, authorization.origin);
    final digest = sha256.convert(ascii.encode(result!.codeVerifier));
    expect(
      base64UrlEncode(digest.bytes).replaceAll('=', ''),
      params['code_challenge'],
    );
    expect(await resumed.consumeGoogleCallback(callback), isNull);
  });
}
