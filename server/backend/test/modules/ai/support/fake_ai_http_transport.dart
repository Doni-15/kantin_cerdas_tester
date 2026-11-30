import 'dart:async';
import 'dart:io';

import 'package:kantin_cerdas_backend/src/modules/ai/data/ai_http_transport.dart';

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
