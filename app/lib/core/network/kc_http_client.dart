import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';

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
    try {
      return await () async {
        final request = await _httpClient.openUrl(method, uri);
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
  KcHttpClient({required this.config, KcHttpTransport? transport})
    : _transport = transport ?? IoKcHttpTransport();

  final KcAppConfig config;
  final KcHttpTransport _transport;

  Future<Object?> getJson(
    String path, {
    String? bearerToken,
    Map<String, String>? queryParameters,
  }) => _requestJson(
    method: 'GET',
    path: path,
    bearerToken: bearerToken,
    queryParameters: queryParameters,
  );

  Future<Object?> postJson(
    String path, {
    Map<String, Object?>? body,
    String? bearerToken,
    String? idempotencyKey,
  }) => _requestJson(
    method: 'POST',
    path: path,
    body: body,
    bearerToken: bearerToken,
    idempotencyKey: idempotencyKey,
  );

  Future<Object?> putJson(
    String path, {
    Map<String, Object?>? body,
    String? bearerToken,
  }) => _requestJson(
    method: 'PUT',
    path: path,
    body: body,
    bearerToken: bearerToken,
  );

  Future<Object?> patchJson(
    String path, {
    Map<String, Object?>? body,
    String? bearerToken,
  }) => _requestJson(
    method: 'PATCH',
    path: path,
    body: body,
    bearerToken: bearerToken,
  );

  Future<Object?> deleteJson(String path, {String? bearerToken}) =>
      _requestJson(method: 'DELETE', path: path, bearerToken: bearerToken);

  Future<Uint8List?> getBytes(
    String path, {
    required String bearerToken,
  }) async {
    final response = await _transport.send(
      method: 'GET',
      uri: config.resolveApiUri(path),
      headers: _buildHeaders(bearerToken: bearerToken, accept: 'image/*'),
      timeout: config.requestTimeout,
    );
    if (response.statusCode == 204) {
      return null;
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    }
    throw _parseError(response);
  }

  Future<Uint8List> putBytes(
    String path, {
    required Uint8List bytes,
    required String contentType,
    required String bearerToken,
  }) async {
    final response = await _transport.send(
      method: 'PUT',
      uri: config.resolveApiUri(path),
      headers: _buildHeaders(
        bearerToken: bearerToken,
        contentType: contentType,
        accept: 'image/jpeg, application/json',
      ),
      body: bytes,
      timeout: config.requestTimeout,
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    }
    throw _parseError(response);
  }

  Future<Uint8List> postBytes(
    String path, {
    required String bearerToken,
  }) async {
    final response = await _transport.send(
      method: 'POST',
      uri: config.resolveApiUri(path),
      headers: _buildHeaders(
        bearerToken: bearerToken,
        accept: 'image/jpeg, application/json',
      ),
      timeout: config.requestTimeout,
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    }
    throw _parseError(response);
  }

  void close() => _transport.close();

  Future<Object?> _requestJson({
    required String method,
    required String path,
    Map<String, Object?>? body,
    String? bearerToken,
    String? idempotencyKey,
    Map<String, String>? queryParameters,
  }) async {
    final encodedBody = body == null
        ? null
        : Uint8List.fromList(utf8.encode(jsonEncode(body)));

    final response = await _transport.send(
      method: method,
      uri: config.resolveApiUri(path, queryParameters: queryParameters),
      headers: _buildHeaders(
        bearerToken: bearerToken,
        contentType: encodedBody == null
            ? null
            : 'application/json; charset=utf-8',
        idempotencyKey: idempotencyKey,
      ),
      body: encodedBody,
      timeout: config.requestTimeout,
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
      return KcApiException(
        statusCode: response.statusCode,
        code: code,
        message: message,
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
  );
});
