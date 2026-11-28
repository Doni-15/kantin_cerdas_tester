import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';

/// Parser SSE murni berbasis [StreamController] eksplisit (bukan `async*`)
/// agar pembatalan subscription (`cancel()`) selalu meneruskan pembatalan ke
/// stream [lines] secara instan tanpa menunggu event berikutnya dari server.
Stream<RealtimeSseEvent> parseRealtimeSseLines(Stream<String> lines) {
  late final StreamController<RealtimeSseEvent> controller;
  StreamSubscription<String>? subscription;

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

  controller = StreamController<RealtimeSseEvent>(
    onListen: () {
      subscription = lines.listen(
        (rawLine) {
          final line = rawLine.endsWith('\r')
              ? rawLine.substring(0, rawLine.length - 1)
              : rawLine;
          if (line.isEmpty) {
            final event = flushFrame();
            if (event != null && !controller.isClosed) {
              controller.add(event);
            }
            return;
          }
          // Abaikan komentar heartbeat SSE (`: ping`).
          if (line.startsWith(':')) return;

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
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!controller.isClosed) {
            controller.addError(error, stackTrace);
          }
        },
        onDone: () {
          final trailing = flushFrame();
          if (trailing != null && !controller.isClosed) {
            controller.add(trailing);
          }
          if (!controller.isClosed) {
            unawaited(controller.close());
          }
        },
      );
    },
    onPause: () => subscription?.pause(),
    onResume: () => subscription?.resume(),
    onCancel: () {
      final sub = subscription;
      subscription = null;
      if (sub != null) {
        return sub.cancel();
      }
      return null;
    },
  );

  return controller.stream;
}

/// Kontrak klien SSE untuk `GET /v1/notifications/realtime/stream`.
abstract interface class KcSseClient {
  Stream<RealtimeSseEvent> connect({
    required String bearerToken,
    int afterSeq = 0,
  });

  void close();
}

/// Implementasi SSE produksi berbasis `dart:io` [HttpClient] terisolasi per
/// koneksi dengan `followRedirects = false` (mencegah kebocoran Bearer token).
///
/// Tidak menggunakan nested `async*` generator agar pembatalan koneksi
/// (`StreamSubscription.cancel()`) langsung membatalkan request yang sedang
/// pending maupun soket terbuka secara idempotent tanpa memengaruhi client REST.
class IoKcSseClient implements KcSseClient {
  IoKcSseClient({
    required this.config,
    this.heartbeatTimeout = const Duration(minutes: 2),
    HttpClient Function()? httpClientFactory,
  }) : _httpClientFactory = httpClientFactory ?? HttpClient.new;

  final KcAppConfig config;
  // The Shelf heartbeat interval is configurable up to 60 seconds.
  final Duration heartbeatTimeout;
  final HttpClient Function() _httpClientFactory;
  final Set<void Function()> _activeAborters = <void Function()>{};
  bool _closed = false;

  @override
  Stream<RealtimeSseEvent> connect({
    required String bearerToken,
    int afterSeq = 0,
  }) {
    late final StreamController<RealtimeSseEvent> controller;
    HttpClient? connectionClient;
    HttpClientRequest? activeRequest;
    StreamSubscription<RealtimeSseEvent>? parserSub;
    var cancelled = false;

    void abortConnection() {
      if (cancelled) return;
      cancelled = true;
      _activeAborters.remove(abortConnection);

      final sub = parserSub;
      parserSub = null;
      if (sub != null) {
        unawaited(sub.cancel().catchError((Object _) {}));
      }

      final req = activeRequest;
      activeRequest = null;
      try {
        req?.abort();
      } catch (_) {
        // Idempotent teardown.
      }

      final client = connectionClient;
      connectionClient = null;
      try {
        client?.close(force: true);
      } catch (_) {
        // Idempotent teardown.
      }

      if (!controller.isClosed) {
        unawaited(controller.close());
      }
    }

    Future<void> startConnection() async {
      if (_closed || cancelled) {
        abortConnection();
        return;
      }

      final HttpClientResponse response;
      try {
        final uri = config.resolveApiUri(
          '/notifications/realtime/stream',
          queryParameters: <String, String>{
            if (afterSeq > 0) 'after_seq': '$afterSeq',
          },
        );

        final client = _httpClientFactory();
        connectionClient = client;

        client.connectionTimeout = config.requestTimeout;
        final request = await client.getUrl(uri).timeout(config.requestTimeout);
        if (cancelled || _closed) {
          request.abort();
          abortConnection();
          return;
        }
        activeRequest = request;
        request.followRedirects = false;
        request.maxRedirects = 0;
        request.headers.set('accept', 'text/event-stream');
        request.headers.set('cache-control', 'no-cache');
        request.headers.set('authorization', 'Bearer $bearerToken');
        response = await request.close().timeout(config.requestTimeout);
        activeRequest = null;
      } on TimeoutException {
        if (!cancelled && !controller.isClosed) {
          controller.addError(KcApiException.timeout());
        }
        abortConnection();
        return;
      } on IOException {
        if (!cancelled && !controller.isClosed) {
          controller.addError(KcApiException.network());
        }
        abortConnection();
        return;
      } catch (_) {
        if (!cancelled && !controller.isClosed) {
          controller.addError(KcApiException.network());
        }
        abortConnection();
        return;
      }

      if (cancelled || _closed) {
        abortConnection();
        return;
      }

      if (response.statusCode != 200) {
        if (!cancelled && !controller.isClosed) {
          if (response.statusCode == 401) {
            controller.addError(
              const KcApiException(
                statusCode: 401,
                code: 'UNAUTHORIZED',
                message: 'Sesi telah berakhir.',
              ),
            );
          } else {
            controller.addError(
              KcApiException.invalidResponse(statusCode: response.statusCode),
            );
          }
        }
        abortConnection();
        return;
      }

      final lineStream = response
          .cast<List<int>>()
          .timeout(
            heartbeatTimeout,
            onTimeout: (sink) {
              sink.addError(KcApiException.timeout());
              sink.close();
            },
          )
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter());

      parserSub = parseRealtimeSseLines(lineStream).listen(
        (event) {
          if (!cancelled && !controller.isClosed) {
            controller.add(event);
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!cancelled && !controller.isClosed) {
            controller.addError(
              error is KcApiException ? error : KcApiException.network(),
              stackTrace,
            );
          }
          abortConnection();
        },
        onDone: () {
          abortConnection();
        },
        cancelOnError: true,
      );
    }

    controller = StreamController<RealtimeSseEvent>(
      onListen: () {
        _activeAborters.add(abortConnection);
        unawaited(startConnection());
      },
      onCancel: () {
        abortConnection();
      },
    );

    return controller.stream;
  }

  @override
  void close() {
    _closed = true;
    final aborters = List<void Function()>.from(_activeAborters);
    _activeAborters.clear();
    for (final abort in aborters) {
      abort();
    }
  }
}

final kcSseClientProvider = Provider<KcSseClient>((ref) {
  final client = IoKcSseClient(config: ref.watch(kcAppConfigProvider));
  ref.onDispose(client.close);
  return client;
});
