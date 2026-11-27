import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

class AiHttpResponse {
  const AiHttpResponse({required this.statusCode, required this.body});

  final int statusCode;
  final String body;
}

abstract class AiHttpTransport {
  Future<AiHttpResponse> postJson(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, Object?> body,
    required Duration timeout,
  });
}

class IoAiHttpTransport implements AiHttpTransport {
  IoAiHttpTransport({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  @override
  Future<AiHttpResponse> postJson(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, Object?> body,
    required Duration timeout,
  }) async {
    final request = http.Request('POST', uri)
      ..followRedirects = false
      ..headers.addAll(headers)
      ..body = jsonEncode(body);
    final response = await () async {
      final streamed = await _client.send(request);
      return http.Response.fromStream(streamed);
    }().timeout(timeout);
    return AiHttpResponse(statusCode: response.statusCode, body: response.body);
  }
}

typedef FakeAiResponder =
    FutureOr<AiHttpResponse> Function(
      Uri uri,
      Map<String, String> headers,
      Map<String, Object?> body,
    );

/// Test-only fake HTTP transport for verifying Gemini adapter behavior
/// (quota, timeout/uncertain, 429, 5xx, invalid JSON, hallucination guards)
/// without performing any real network calls.
class FakeAiHttpTransport implements AiHttpTransport {
  FakeAiHttpTransport(this._responder);

  final FakeAiResponder _responder;
  final List<
    ({Uri uri, Map<String, String> headers, Map<String, Object?> body})
  >
  recordedRequests = [];

  @override
  Future<AiHttpResponse> postJson(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, Object?> body,
    required Duration timeout,
  }) async {
    recordedRequests.add((uri: uri, headers: headers, body: body));
    try {
      final result = await Future.sync(
        () => _responder(uri, headers, body),
      ).timeout(timeout);
      return result;
    } on SocketException {
      rethrow;
    }
  }
}
