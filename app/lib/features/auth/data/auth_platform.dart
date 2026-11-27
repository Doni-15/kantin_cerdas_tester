import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';

typedef ProfilePhoto = ({Uint8List bytes, String mimeType});
typedef GoogleExchange = ({String code, String codeVerifier, String origin});

final authPlatformProvider = Provider((ref) => AuthPlatform());

class AuthPlatform {
  AuthPlatform({Future<bool> Function(Uri)? openBrowser})
    : _openBrowser = openBrowser ?? _openExternal;
  final Future<bool> Function(Uri) _openBrowser;
  static Future<bool> _openExternal(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);
  static const _storage = FlutterSecureStorage();
  static const _pendingKey = 'kc_google_pkce';
  static const _imageTypes = XTypeGroup(
    label: 'Foto profil',
    extensions: ['jpg', 'jpeg', 'png', 'webp'],
    mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
  );

  Future<ProfilePhoto?> pickPhoto() async {
    final file = await openFile(acceptedTypeGroups: [_imageTypes]);
    if (file == null) return null;
    if (await file.length() > 2 * 1024 * 1024) {
      throw const FormatException('Ukuran foto maksimal 2 MB.');
    }
    final mime =
        file.mimeType ??
        switch (file.name.split('.').last.toLowerCase()) {
          'jpg' || 'jpeg' => 'image/jpeg',
          'png' => 'image/png',
          'webp' => 'image/webp',
          _ => '',
        };
    if (!_imageTypes.mimeTypes!.contains(mime)) {
      throw const FormatException('Pilih foto JPEG, PNG, atau WebP.');
    }
    return (bytes: await file.readAsBytes(), mimeType: mime);
  }

  String _randomToken() {
    final random = Random.secure();
    return base64UrlEncode(
      List.generate(32, (_) => random.nextInt(256)),
    ).replaceAll('=', '');
  }

  Future<void> launchGoogle(Uri origin) async {
    final verifier = _randomToken();
    final state = _randomToken();
    final challenge = base64UrlEncode(
      sha256.convert(ascii.encode(verifier)).bytes,
    ).replaceAll('=', '');
    final redirect = Uri(
      scheme: KcAppConfig.androidOAuthScheme,
      host: 'auth',
      path: '/google',
      queryParameters: {'kc_state': state},
    );
    final url = origin.replace(
      path: '/auth/v1/authorize',
      queryParameters: {
        'provider': 'google',
        'redirect_to': redirect.toString(),
        'code_challenge': challenge,
        'code_challenge_method': 's256',
      },
    );
    await _storage.write(
      key: _pendingKey,
      value: jsonEncode({
        'state': state,
        'verifier': verifier,
        'origin': origin.origin,
        'created': DateTime.now().millisecondsSinceEpoch,
      }),
    );
    if (!await _openBrowser(url)) {
      await _storage.delete(key: _pendingKey);
      throw StateError('Browser Google tidak tersedia.');
    }
  }

  Future<GoogleExchange?> consumeGoogleCallback(Uri uri) async {
    if (!isGoogleCallback(uri)) return null;
    final raw = await _storage.read(key: _pendingKey);
    if (raw == null) return null;
    final attempt = jsonDecode(raw) as Map;
    if (attempt['state'] != uri.queryParameters['kc_state']) return null;
    await _storage.delete(key: _pendingKey);
    final age = DateTime.now().difference(
      DateTime.fromMillisecondsSinceEpoch(attempt['created'] as int),
    );
    if (age.isNegative || age > const Duration(minutes: 15)) return null;
    if (uri.queryParameters['error'] == 'access_denied') return null;
    final code = uri.queryParameters['code'];
    if (code == null || code.isEmpty) throw KcApiException.invalidResponse();
    return (
      code: code,
      codeVerifier: attempt['verifier'] as String,
      origin: attempt['origin'] as String,
    );
  }

  static bool isGoogleCallback(Uri uri) =>
      uri.scheme == KcAppConfig.androidOAuthScheme &&
      uri.host == 'auth' &&
      uri.userInfo.isEmpty &&
      !uri.hasPort &&
      uri.path == '/google';
}
