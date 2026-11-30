import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:kantin_cerdas_backend/src/modules/notifications/data/google_oauth_jwt_signer.dart';
import 'package:kantin_cerdas_backend/src/modules/notifications/domain/fcm_transport.dart';
import 'package:kantin_cerdas_backend/src/modules/notifications/domain/notification_models.dart';
import 'package:kantin_cerdas_backend/src/modules/notifications/domain/notifications_config.dart';

/// Real Firebase Cloud Messaging HTTP v1 transport (RT-TECH-002).
/// Stays completely inactive unless FCM_ENABLED=true and full env config is provided.
class HttpFcmTransport implements FcmTransport {
  factory HttpFcmTransport({
    required NotificationsConfig config,
    http.Client? httpClient,
    GoogleOAuth2TokenProvider? tokenProvider,
  }) {
    final resolvedClient = httpClient ?? http.Client();
    return HttpFcmTransport._(
      config: config,
      httpClient: resolvedClient,
      tokenProvider:
          tokenProvider ??
          (config.isFcmActive
              ? GoogleOAuth2TokenProvider(
                  clientEmail: config.fcmClientEmail,
                  privateKeyPem: config.fcmPrivateKey,
                  tokenUri: config.fcmTokenUri,
                  httpClient: resolvedClient,
                  timeout: config.fcmRequestTimeout,
                )
              : null),
    );
  }

  HttpFcmTransport._({
    required this._config,
    required this._httpClient,
    required this._tokenProvider,
  });

  final NotificationsConfig _config;
  final http.Client _httpClient;
  final GoogleOAuth2TokenProvider? _tokenProvider;

  @override
  bool get isLiveEnabled => _config.isFcmActive;

  @override
  void close() {
    _httpClient.close();
  }

  @override
  Future<FcmSendResult> send(FcmMessagePayload payload) async {
    if (!_config.isFcmActive || _tokenProvider == null) {
      return const FcmSendResult.skipped('FCM_DISABLED');
    }

    final Uri endpoint;
    try {
      final base = _config.fcmApiBaseUrl.replaceFirst(RegExp(r'/+$'), '');
      endpoint = Uri.parse(
        '$base/v1/projects/${Uri.encodeComponent(_config.fcmProjectId)}/messages:send',
      );
    } on FormatException {
      return const FcmSendResult.failedPermanent('FCM_INVALID_ENDPOINT');
    }

    final String bearer;
    try {
      bearer = await _tokenProvider.getAccessToken();
    } on TimeoutException {
      return const FcmSendResult.retryable('OAUTH_TIMEOUT');
    } on IOException {
      return const FcmSendResult.retryable('OAUTH_NETWORK_ERROR');
    } on http.ClientException {
      return const FcmSendResult.retryable('OAUTH_CLIENT_ERROR');
    } on FormatException {
      return const FcmSendResult.failedPermanent('OAUTH_CONFIG_INVALID');
    } on StateError catch (error) {
      final msg = error.message;
      if (msg.contains('500') || msg.contains('502') || msg.contains('503')) {
        return FcmSendResult.retryable(msg);
      }
      return FcmSendResult.failedPermanent(msg);
    }

    try {
      final request = http.Request('POST', endpoint)
        ..followRedirects = false
        ..headers.addAll({
          'authorization': 'Bearer $bearer',
          'content-type': 'application/json; charset=utf-8',
        })
        ..body = jsonEncode(payload.toFcmV1RequestBody());
      final response = await () async {
        final streamed = await _httpClient.send(request);
        return http.Response.fromStream(streamed);
      }().timeout(_config.fcmRequestTimeout);

      return _classifyResponse(response);
    } on TimeoutException {
      return const FcmSendResult.retryable('FCM_TIMEOUT');
    } on IOException {
      return const FcmSendResult.retryable('FCM_NETWORK_ERROR');
    } on http.ClientException {
      return const FcmSendResult.retryable('FCM_CLIENT_ERROR');
    }
  }

  FcmSendResult _classifyResponse(http.Response response) {
    final code = response.statusCode;
    final body = _tryDecodeMap(response.body);
    if (code >= 200 && code < 300) {
      final messageName = (body?['name'] as String?)?.trim() ?? 'fcm_sent';
      return FcmSendResult.sent(messageName);
    }

    final fcmErrorCode = _extractFcmErrorCode(body);
    if (code == 401) {
      _tokenProvider?.invalidateCache();
      return FcmSendResult.retryable(fcmErrorCode ?? 'FCM_UNAUTHENTICATED');
    }
    if (code == 429 || code >= 500) {
      return FcmSendResult.retryable(fcmErrorCode ?? 'FCM_HTTP_$code');
    }
    // A plain NOT_FOUND can be an unknown project. Only a typed FCM error
    // proves that the registration no longer belongs to this sender.
    final registrationError = _extractFcmErrorCode(body, typedOnly: true);
    if (registrationError == 'UNREGISTERED') {
      return const FcmSendResult.failedPermanent(
        'UNREGISTERED',
        deactivateDevice: true,
      );
    }
    return FcmSendResult.failedPermanent(fcmErrorCode ?? 'FCM_HTTP_$code');
  }

  Map<String, Object?>? _tryDecodeMap(String raw) {
    try {
      final parsed = jsonDecode(raw);
      if (parsed is Map) return Map<String, Object?>.from(parsed);
    } on FormatException {
      return null;
    }
    return null;
  }

  String? _extractFcmErrorCode(
    Map<String, Object?>? body, {
    bool typedOnly = false,
  }) {
    final error = body?['error'];
    if (error is! Map) return null;
    final details = error['details'];
    if (details is List) {
      for (final item in details) {
        if (item is Map &&
            item['@type'] ==
                'type.googleapis.com/google.firebase.fcm.v1.FcmError' &&
            item['errorCode'] is String) {
          return item['errorCode'] as String;
        }
      }
    }
    if (!typedOnly && error['status'] is String) {
      return error['status'] as String;
    }
    return null;
  }
}
