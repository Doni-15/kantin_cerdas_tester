import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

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

final kcHttpTransportProvider = Provider<KcHttpTransport>((ref) {
  final transport = IoKcHttpTransport();
  ref.onDispose(transport.close);
  return transport;
});
