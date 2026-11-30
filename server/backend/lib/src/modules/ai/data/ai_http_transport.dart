import 'dart:convert';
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
