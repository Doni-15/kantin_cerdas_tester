import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';

/// Parser SSE murni yang memproses baris demi baris (`id:`, `event:`, `data:`)
/// serta mengabaikan komentar heartbeat (`: ping`).
Stream<RealtimeSseEvent> parseRealtimeSseLines(Stream<String> lines) async* {
  String? currentEvent;
  String? currentId;
  final dataLines = <String>[];

  RealtimeSseEvent? flushFrame() {
    if (dataLines.isEmpty) {
      currentEvent = null;
      currentId = null;
      return null;
    }
    final event = RealtimeSseEvent.tryFromFrame(
      eventName: currentEvent ?? 'message',
      rawData: dataLines.join('\n'),
      rawId: currentId,
    );
    currentEvent = null;
    currentId = null;
    dataLines.clear();
    return event;
  }

  await for (final rawLine in lines) {
    final line = rawLine.endsWith('\r')
        ? rawLine.substring(0, rawLine.length - 1)
        : rawLine;
    if (line.isEmpty) {
      final event = flushFrame();
      if (event != null) yield event;
      continue;
    }
    // Abaikan komentar heartbeat SSE (`: ping`).
    if (line.startsWith(':')) continue;

    final colonIndex = line.indexOf(':');
    final field = colonIndex == -1 ? line : line.substring(0, colonIndex);
    var value = colonIndex == -1 ? '' : line.substring(colonIndex + 1);
    if (value.startsWith(' ')) {
      value = value.substring(1);
    }

    switch (field) {
      case 'event':
        currentEvent = value;
      case 'id':
        currentId = value;
      case 'data':
        dataLines.add(value);
    }
  }

  final trailing = flushFrame();
  if (trailing != null) yield trailing;
}

/// Kontrak klien SSE untuk `GET /v1/notifications/realtime/stream`.
abstract interface class KcSseClient {
  Stream<RealtimeSseEvent> connect({
    required String bearerToken,
    int afterSeq = 0,
  });

  void close();
}

/// Implementasi SSE produksi berbasis `dart:io` [HttpClient] dengan
/// `followRedirects = false` (mencegah kebocoran Bearer token).
class IoKcSseClient implements KcSseClient {
  IoKcSseClient({required this.config, HttpClient? httpClient})
    : _httpClient = httpClient ?? HttpClient();

  final KcAppConfig config;
  final HttpClient _httpClient;

  @override
  Stream<RealtimeSseEvent> connect({
    required String bearerToken,
    int afterSeq = 0,
  }) async* {
    final uri = config.resolveApiUri(
      '/notifications/realtime/stream',
      queryParameters: <String, String>{
        if (afterSeq > 0) 'after_seq': '$afterSeq',
      },
    );

    final HttpClientResponse response;
    try {
      final request = await _httpClient.getUrl(uri);
      request.followRedirects = false;
      request.maxRedirects = 0;
      request.headers.set('accept', 'text/event-stream');
      request.headers.set('cache-control', 'no-cache');
      request.headers.set('authorization', 'Bearer $bearerToken');
      response = await request.close().timeout(config.requestTimeout);
    } on TimeoutException {
      throw KcApiException.timeout();
    } on IOException {
      throw KcApiException.network();
    }

    if (response.statusCode != 200) {
      await response.drain<void>();
      if (response.statusCode == 401) {
        throw const KcApiException(
          statusCode: 401,
          code: 'UNAUTHORIZED',
          message: 'Sesi telah berakhir.',
        );
      }
      throw KcApiException.invalidResponse(statusCode: response.statusCode);
    }

    final lineStream = response
        .cast<List<int>>()
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter());

    yield* parseRealtimeSseLines(lineStream);
  }

  @override
  void close() {
    _httpClient.close(force: true);
  }
}

final kcSseClientProvider = Provider<KcSseClient>((ref) {
  final client = IoKcSseClient(config: ref.watch(kcAppConfigProvider));
  ref.onDispose(client.close);
  return client;
});
