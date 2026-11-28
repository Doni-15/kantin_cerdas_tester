import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/network/kc_request_deduplicator.dart';
import 'package:kantin_cerdas/core/session/kc_auth_refresh_bridge.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';

/// Respons mentah dari layer transport HTTP klien.
class KcHttpResponse {
  const KcHttpResponse({
    required this.statusCode,
    required this.headers,
    required this.bodyBytes,
  });

  final int statusCode;
  final Map<String, String> headers;
  final Uint8List bodyBytes;

  String get bodyText => utf8.decode(bodyBytes, allowMalformed: true);
}

/// Kontrak transport HTTP yang mudah di-mock pada unit test.
abstract interface class KcHttpTransport {
  Future<KcHttpResponse> send({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    Uint8List? body,
    required Duration timeout,
  });

  void close();
}

/// Transport HTTP produksi berbasis `dart:io` [HttpClient] dengan
/// penonaktifan redirect otomatis (`followRedirects = false`) agar token
/// bearer tidak pernah diteruskan ke host lain.
class IoKcHttpTransport implements KcHttpTransport {
  IoKcHttpTransport({HttpClient? httpClient})
    : _httpClient = httpClient ?? HttpClient();

  final HttpClient _httpClient;

  @override
  Future<KcHttpResponse> send({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    Uint8List? body,
    required Duration timeout,
  }) async {
    var expired = false;
    HttpClientRequest? activeRequest;
    try {
      return await () async {
        final request = await _httpClient.openUrl(method, uri);
        if (expired) {
          request.abort();
          throw KcApiException.timeout();
        }
        activeRequest = request;
        request.followRedirects = false;
        request.maxRedirects = 0;
        headers.forEach(request.headers.set);
        if (body != null && body.isNotEmpty) {
          request.contentLength = body.length;
          request.add(body);
        }
        final response = await request.close();
        final chunks = BytesBuilder(copy: false);
        await for (final chunk in response) {
          chunks.add(chunk);
        }
        final responseHeaders = <String, String>{};
        response.headers.forEach((name, values) {
          if (values.isNotEmpty) {
            responseHeaders[name.toLowerCase()] = values.join(', ');
          }
        });
        return KcHttpResponse(
          statusCode: response.statusCode,
          headers: responseHeaders,
          bodyBytes: chunks.takeBytes(),
        );
      }().timeout(timeout);
    } on TimeoutException {
      expired = true;
      try {
        activeRequest?.abort();
      } catch (_) {}
      throw KcApiException.timeout();
    } on SocketException {
      throw KcApiException.network();
    } on HandshakeException {
      throw KcApiException.network();
    } on HttpException {
      throw KcApiException.network();
    } on IOException {
      throw KcApiException.network();
    }
  }

  @override
  void close() {
    _httpClient.close(force: true);
  }
}

/// Klien HTTP bersama ke backend Dart Shelf (`/v1`).
class KcHttpClient {
  KcHttpClient({
    required this.config,
    KcHttpTransport? transport,
    this.sessionEpoch,
    this.refreshBridge,
    this.deduplicator,
  }) : _transport = transport ?? IoKcHttpTransport();

  final KcAppConfig config;
  final KcHttpTransport _transport;
  final KcSessionEpoch? sessionEpoch;
  final KcAuthRefreshBridge? refreshBridge;
  final KcRequestDeduplicator? deduplicator;

  String _dedupKey({
    required String method,
    required Uri uri,
    required String accept,
    String? bearerToken,
  }) {
    final epoch = sessionEpoch?.current ?? 0;
    final accountId = sessionEpoch?.activeAccountId ?? '';
    return '$epoch|$accountId|${bearerToken ?? ''}|$method|$uri|$accept';
  }

  Future<Object?> getJson(
    String path, {
    String? bearerToken,
    Map<String, String>? queryParameters,
    Duration? timeoutOverride,
    bool deduplicate = false,
  }) {
    Future<Object?> run() => _requestJson(
      method: 'GET',
      path: path,
      bearerToken: bearerToken,
      queryParameters: queryParameters,
      timeoutOverride: timeoutOverride,
    );
    final dedup = deduplicator;
    if (!deduplicate || dedup == null) return run();
    final uri = config.resolveApiUri(path, queryParameters: queryParameters);
    return dedup.run(
      _dedupKey(
        method: 'GET',
        uri: uri,
        accept: 'application/json',
        bearerToken: bearerToken,
      ),
      run,
    );
  }

  Future<Object?> postJson(
    String path, {
    Map<String, Object?>? body,
    String? bearerToken,
    String? idempotencyKey,
    Duration? timeoutOverride,
  }) => _requestJson(
    method: 'POST',
    path: path,
    body: body,
    bearerToken: bearerToken,
    idempotencyKey: idempotencyKey,
    timeoutOverride: timeoutOverride,
  );

  Future<Object?> putJson(
    String path, {
    Map<String, Object?>? body,
    String? bearerToken,
    Duration? timeoutOverride,
  }) => _requestJson(
    method: 'PUT',
    path: path,
    body: body,
    bearerToken: bearerToken,
    timeoutOverride: timeoutOverride,
  );

  Future<Object?> patchJson(
    String path, {
    Map<String, Object?>? body,
    String? bearerToken,
    Duration? timeoutOverride,
  }) => _requestJson(
    method: 'PATCH',
    path: path,
    body: body,
    bearerToken: bearerToken,
    timeoutOverride: timeoutOverride,
  );

  Future<Object?> deleteJson(
    String path, {
    String? bearerToken,
    Duration? timeoutOverride,
  }) => _requestJson(
    method: 'DELETE',
    path: path,
    bearerToken: bearerToken,
    timeoutOverride: timeoutOverride,
  );

  Future<Uint8List?> getBytes(
    String path, {
    required String bearerToken,
    Duration? timeoutOverride,
    bool deduplicate = false,
  }) async {
    Future<Uint8List?> run() async {
      final response = await _sendAuthorized(
        'GET',
        path,
        bearerToken,
        (token) => _transport.send(
          method: 'GET',
          uri: config.resolveApiUri(path),
          headers: _buildHeaders(bearerToken: token, accept: 'image/*'),
          timeout: timeoutOverride ?? config.requestTimeout,
        ),
      );
      if (response.statusCode == 204) {
        return null;
      }
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response.bodyBytes;
      }
      throw _parseError(response);
    }

    final dedup = deduplicator;
    if (!deduplicate || dedup == null) return run();
    return dedup.run(
      _dedupKey(
        method: 'GET',
        uri: config.resolveApiUri(path),
        accept: 'image/*',
        bearerToken: bearerToken,
      ),
      run,
    );
  }

  Future<Uint8List> putBytes(
    String path, {
    required Uint8List bytes,
    required String contentType,
    required String bearerToken,
    Duration? timeoutOverride,
  }) async {
    final response = await _sendAuthorized(
      'PUT',
      path,
      bearerToken,
      (token) => _transport.send(
        method: 'PUT',
        uri: config.resolveApiUri(path),
        headers: _buildHeaders(
          bearerToken: token,
          contentType: contentType,
          accept: 'image/jpeg, application/json',
        ),
        body: bytes,
        timeout: timeoutOverride ?? config.requestTimeout,
      ),
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    }
    throw _parseError(response);
  }

  Future<Uint8List> postBytes(
    String path, {
    required String bearerToken,
    Duration? timeoutOverride,
  }) async {
    final response = await _sendAuthorized(
      'POST',
      path,
      bearerToken,
      (token) => _transport.send(
        method: 'POST',
        uri: config.resolveApiUri(path),
        headers: _buildHeaders(
          bearerToken: token,
          accept: 'image/jpeg, application/json',
        ),
        timeout: timeoutOverride ?? config.requestTimeout,
      ),
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    }
    throw _parseError(response);
  }

  void close() => _transport.close();

  Future<KcHttpResponse> _sendAuthorized(
    String method,
    String path,
    String? bearer,
    Future<KcHttpResponse> Function(String?) send,
  ) async {
    final epoch = sessionEpoch?.current ?? 0;
    final response = await send(bearer);
    if (response.statusCode != 401 ||
        bearer == null ||
        bearer.isEmpty ||
        refreshBridge == null) {
      return response;
    }
    final endpoint = path.startsWith('/') ? path : '/$path';
    const protectedAuth = {
      '/auth/me',
      '/auth/profile',
      '/auth/profile/photo',
      '/auth/profile/photo/google',
      '/auth/account/email',
      '/auth/account/password',
    };
    if ((endpoint.startsWith('/auth/') && !protectedAuth.contains(endpoint)) ||
        (method == 'DELETE' &&
            endpoint.startsWith('/notifications/devices/')) ||
        _parseError(response).code == 'INVALID_CREDENTIALS') {
      return response;
    }
    final fresh = await _attemptSingleFlightRefresh(
      failedBearerToken: bearer,
      startEpoch: epoch,
    );
    if (fresh == null) return response;
    if (method != 'GET') {
      throw const KcApiException(
        statusCode: 409,
        code: 'AUTH_RETRY_REQUIRED',
        message: 'Sesi telah diperbarui. Ulangi tindakan ini.',
      );
    }
    final retried = await send(fresh);
    if (retried.statusCode == 401) {
      await refreshBridge?.sessionRejected?.call(fresh, epoch);
    }
    return retried;
  }

  Future<String?> _attemptSingleFlightRefresh({
    required String failedBearerToken,
    required int startEpoch,
  }) async {
    final bridge = refreshBridge;
    if (bridge == null) return null;
    if (sessionEpoch != null && !sessionEpoch!.isValid(startEpoch)) {
      return null;
    }
    final refreshed = await bridge.refreshOnUnauthorized(
      failedBearerToken: failedBearerToken,
      expectedEpoch: startEpoch,
    );
    if (refreshed == null || refreshed.isEmpty) return null;
    if (sessionEpoch != null && !sessionEpoch!.isValid(startEpoch)) {
      return null;
    }
    return refreshed;
  }

  Future<Object?> _requestJson({
    required String method,
    required String path,
    Map<String, Object?>? body,
    String? bearerToken,
    String? idempotencyKey,
    Map<String, String>? queryParameters,
    Duration? timeoutOverride,
  }) async {
    final encodedBody = body == null
        ? null
        : Uint8List.fromList(utf8.encode(jsonEncode(body)));
    final uri = config.resolveApiUri(path, queryParameters: queryParameters);
    final timeout = timeoutOverride ?? config.requestTimeout;
    final response = await _sendAuthorized(
      method,
      path,
      bearerToken,
      (token) => _transport.send(
        method: method,
        uri: uri,
        headers: _buildHeaders(
          bearerToken: token,
          contentType: encodedBody == null
              ? null
              : 'application/json; charset=utf-8',
          idempotencyKey: idempotencyKey,
        ),
        body: encodedBody,
        timeout: timeout,
      ),
    );
    if (response.statusCode == 204) {
      return null;
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.bodyBytes.isEmpty) {
        return null;
      }
      final decoded = _tryDecodeMap(response.bodyText);
      if (decoded == null || decoded['success'] != true) {
        throw KcApiException.invalidResponse(statusCode: response.statusCode);
      }
      return decoded['data'];
    }
    throw _parseError(response);
  }

  Map<String, String> _buildHeaders({
    String? bearerToken,
    String? contentType,
    String? idempotencyKey,
    String accept = 'application/json',
  }) {
    return <String, String>{
      'accept': accept,
      'content-type': ?contentType,
      if (bearerToken != null && bearerToken.isNotEmpty)
        'authorization': 'Bearer $bearerToken',
      if (idempotencyKey != null && idempotencyKey.isNotEmpty)
        'idempotency-key': idempotencyKey,
    };
  }

  KcApiException _parseError(KcHttpResponse response) {
    final decoded = _tryDecodeMap(response.bodyText);
    final errorObj = decoded?['error'];
    if (errorObj is Map) {
      final code = (errorObj['code'] as String?)?.trim() ?? 'SERVER_ERROR';
      final message =
          (errorObj['message'] as String?)?.trim() ??
          'Terjadi gangguan pada server. Silakan coba lagi.';
      final rawReason = errorObj['reason'];
      final reason = rawReason is String && rawReason.trim().isNotEmpty
          ? rawReason.trim()
          : null;
      return KcApiException(
        statusCode: response.statusCode,
        code: code,
        message: message,
        reason: reason,
      );
    }
    return KcApiException.invalidResponse(statusCode: response.statusCode);
  }

  Map<String, Object?>? _tryDecodeMap(String raw) {
    try {
      final parsed = jsonDecode(raw);
      if (parsed is Map) {
        return Map<String, Object?>.from(parsed);
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}

final kcHttpTransportProvider = Provider<KcHttpTransport>((ref) {
  final transport = IoKcHttpTransport();
  ref.onDispose(transport.close);
  return transport;
});

final kcHttpClientProvider = Provider<KcHttpClient>((ref) {
  return KcHttpClient(
    config: ref.watch(kcAppConfigProvider),
    transport: ref.watch(kcHttpTransportProvider),
    sessionEpoch: ref.watch(kcSessionEpochProvider),
    refreshBridge: ref.watch(kcAuthRefreshBridgeProvider),
    deduplicator: ref.watch(kcRequestDeduplicatorProvider),
  );
});
