import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';
import 'package:kantin_cerdas/features/notifications/application/realtime_order_sync_controller.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/push_messaging_client.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/realtime_sse_client.dart';
import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';
import 'package:kantin_cerdas/features/notifications/data/repositories/notifications_repository.dart';

class _NoopNotificationsRepository implements NotificationsRepository {
  int revokeCalls = 0;
  @override
  Future<RealtimeChannelGrantDto> getChannelGrant({
    required String bearerToken,
  }) => throw UnimplementedError();

  @override
  Future<NotificationsStatusDto> getStatus({required String bearerToken}) =>
      throw UnimplementedError();

  @override
  Future<RealtimeSignalsPageDto> pollSignals({
    required String bearerToken,
    int afterSeq = 0,
    int limit = 50,
  }) => throw UnimplementedError();

  @override
  Future<PushDeviceRegistrationDto> registerDevice({
    required String bearerToken,
    required String deviceId,
    required String fcmToken,
    String platform = 'android',
  }) async {
    return PushDeviceRegistrationDto(
      id: 'reg-1',
      deviceId: deviceId,
      platform: platform,
      isActive: true,
      updatedAt: DateTime.utc(2026, 11, 27),
    );
  }

  @override
  Future<PushDeviceRevocationDto> revokeDevice({
    required String bearerToken,
    required String deviceId,
  }) async {
    revokeCalls++;
    return PushDeviceRevocationDto(
      deviceId: deviceId,
      revoked: true,
      topicsRotated: true,
    );
  }
}

class _DelayedPushClient implements PushMessagingClient {
  _DelayedPushClient(this.initCompleter);

  final Completer<bool> initCompleter;

  @override
  bool get isAvailable => true;

  @override
  Future<bool> initializeSafely() => initCompleter.future;

  @override
  Future<PushPermissionStatus> requestPermission() async =>
      PushPermissionStatus.denied;

  @override
  Future<String?> getToken() async => null;

  @override
  Stream<String> get onTokenRefresh => const Stream.empty();

  @override
  Stream<IncomingPushMessage> get onForegroundMessage => const Stream.empty();

  @override
  Stream<IncomingPushMessage> get onMessageOpenedApp => const Stream.empty();

  @override
  Future<IncomingPushMessage?> getInitialMessage() async => null;

  @override
  Future<void> dispose() async {}
}

class _ControlledSseClient implements KcSseClient {
  int connectCount = 0;
  StreamController<RealtimeSseEvent>? current;

  @override
  Stream<RealtimeSseEvent> connect({
    required String bearerToken,
    int afterSeq = 0,
  }) {
    connectCount++;
    current = StreamController<RealtimeSseEvent>();
    return current!.stream;
  }

  @override
  void close() {
    current?.close();
  }
}

AuthSessionDto _customerSession(String userId, String token) {
  return AuthSessionDto(
    accessToken: token,
    refreshToken: 'refresh-$userId',
    expiresAt: DateTime.utc(2026, 12, 31),
    account: AuthAccountDto(
      id: userId,
      email: '$userId@kampus.ac.id',
      displayName: 'User $userId',
      role: KcAccountRole.customer,
      hasPhoto: false,
      canManageCredentials: true,
      profileComplete: true,
    ),
  );
}

void main() {
  group('B3 — Real-Socket SSE Teardown, Deadlock Regression & Concurrency', () {
    test(
      'REGRESSION: cleanupOnLogout menyelesaikan cancel SSE tanpa deadlock saat stream tetap terbuka hanya mengirim : ping & REST HttpClient tetap aktif',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final openResponses = <HttpResponse>[];
        final connectedSent = Completer<void>();

        server.listen((request) async {
          if (request.uri.path == '/v1/notifications/realtime/stream') {
            final res = request.response;
            res.statusCode = HttpStatus.ok;
            res.headers.contentType = ContentType('text', 'event-stream');
            res.headers.set('cache-control', 'no-cache');
            res.bufferOutput = false;
            openResponses.add(res);

            res.write(
              'event: connected\n'
              'data: {"role":"customer","customer_epoch":1,"last_seq":1}\n\n',
            );
            await res.flush();
            if (!connectedSent.isCompleted) connectedSent.complete();

            // Hanya mengirim komentar heartbeat (tidak menghasilkan event yield).
            res.write(': ping\n\n');
            await res.flush();
            return;
          }
          if (request.uri.path == '/v1/health') {
            request.response.statusCode = HttpStatus.ok;
            request.response.write('{"success":true,"data":{"ok":true}}');
            await request.response.close();
            return;
          }
          request.response.statusCode = HttpStatus.notFound;
          await request.response.close();
        });

        addTearDown(() async {
          for (final res in openResponses) {
            try {
              await res.close();
            } catch (_) {}
          }
          await server.close(force: true);
        });

        final config = KcAppConfig(
          apiBaseUrl: 'http://${server.address.address}:${server.port}',
          supabaseUrl: '',
          authGoogleEnabled: false,
          requestTimeout: const Duration(seconds: 5),
        );
        final sseClient = IoKcSseClient(config: config);
        final restTransport = IoKcHttpTransport();
        final restClient = KcHttpClient(
          config: config,
          transport: restTransport,
        );
        addTearDown(restClient.close);

        final container = ProviderContainer(
          overrides: [
            kcAppConfigProvider.overrideWithValue(config),
            kcSseClientProvider.overrideWithValue(sseClient),
            notificationsRepositoryProvider.overrideWithValue(
              _NoopNotificationsRepository(),
            ),
            pushMessagingClientProvider.overrideWithValue(
              const SafeFallbackPushMessagingClient(),
            ),
          ],
        );
        addTearDown(container.dispose);

        final ctrl = container.read(
          realtimeOrderSyncControllerProvider.notifier,
        );
        await ctrl.startForSession(
          session: _customerSession('cust-1', 'bearer-live-1'),
          deviceId: 'dev-1',
          onAuthoritativeRefresh: (_) async {},
        );

        await connectedSent.future.timeout(const Duration(seconds: 2));
        for (var i = 0; i < 40; i++) {
          if (container.read(realtimeOrderSyncControllerProvider).isConnected) {
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
        expect(
          container.read(realtimeOrderSyncControllerProvider).isConnected,
          isTrue,
        );

        // Sebelum perbaikan: HANG selamanya (TimeoutException).
        // Sesudah perbaikan: selesai instan (< 500ms) & idempotent.
        await ctrl
            .cleanupOnLogout(bearerToken: 'bearer-live-1')
            .timeout(const Duration(milliseconds: 500));
        await ctrl
            .cleanupOnLogout(bearerToken: 'bearer-live-1')
            .timeout(const Duration(milliseconds: 500));

        expect(
          container.read(realtimeOrderSyncControllerProvider).isConnected,
          isFalse,
        );
        expect(
          container.read(realtimeOrderSyncControllerProvider).activeUserId,
          isNull,
        );

        // Pastikan penutupan SSE client TIDAK mematikan REST HttpClient.
        final health = await restClient.getJson('/health');
        expect(health, {'ok': true});
      },
    );

    test(
      'stream tersambung yang kehilangan heartbeat ditutup dengan timeout',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        server.listen((request) async {
          request.response.headers.contentType = ContentType(
            'text',
            'event-stream',
          );
          request.response.bufferOutput = false;
          request.response.write('event: connected\ndata: {"last_seq":0}\n\n');
          await request.response.flush();
        });
        final client = IoKcSseClient(
          config: KcAppConfig(
            apiBaseUrl: 'http://${server.address.address}:${server.port}',
            supabaseUrl: '',
            authGoogleEnabled: false,
            requestTimeout: const Duration(seconds: 2),
          ),
          heartbeatTimeout: const Duration(milliseconds: 150),
        );
        addTearDown(client.close);
        await expectLater(
          client.connect(bearerToken: 'session'),
          emitsInOrder([
            isA<RealtimeSseEvent>().having(
              (e) => e.type,
              'type',
              RealtimeSseEventType.connected,
            ),
            emitsError(
              isA<KcApiException>().having(
                (e) => e.code,
                'code',
                'REQUEST_TIMEOUT',
              ),
            ),
            emitsDone,
          ]),
        );
      },
    );

    test(
      'socket SSE yang tidak mengirim header berakhir dengan REQUEST_TIMEOUT',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        var calls = 0;
        server.listen((request) {
          calls++;
        });
        final client = IoKcSseClient(
          config: KcAppConfig(
            apiBaseUrl: 'http://${server.address.address}:${server.port}',
            supabaseUrl: '',
            authGoogleEnabled: false,
            requestTimeout: const Duration(milliseconds: 150),
          ),
        );
        addTearDown(client.close);
        await expectLater(
          client.connect(bearerToken: 'session'),
          emitsInOrder([
            emitsError(
              isA<KcApiException>().having(
                (e) => e.code,
                'code',
                'REQUEST_TIMEOUT',
              ),
            ),
            emitsDone,
          ]),
        );
        expect(calls, 1);
      },
    );

    test(
      'pending connect SSE dibatalkan instan tanpa unhandled error & late startForSession tidak membuka zombie stream',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final requestReceived = Completer<void>();
        final heldResponses = <HttpResponse>[];

        server.listen((request) {
          if (!requestReceived.isCompleted) requestReceived.complete();
          heldResponses.add(request.response);
        });

        addTearDown(() async {
          for (final res in heldResponses) {
            try {
              await res.close();
            } catch (_) {}
          }
          await server.close(force: true);
        });

        final config = KcAppConfig(
          apiBaseUrl: 'http://${server.address.address}:${server.port}',
          supabaseUrl: '',
          authGoogleEnabled: false,
          requestTimeout: const Duration(seconds: 10),
        );
        final sseClient = IoKcSseClient(config: config);
        addTearDown(sseClient.close);

        final sub = sseClient
            .connect(bearerToken: 'tok-pending')
            .listen((_) {}, onError: (_) {});

        await requestReceived.future.timeout(const Duration(seconds: 2));
        await sub.cancel().timeout(const Duration(milliseconds: 500));

        // Uji race: logout berjalan saat startForSession masih menunggu push init.
        final initCompleter = Completer<bool>();
        final controlledSse = _ControlledSseClient();
        final repo = _NoopNotificationsRepository();
        final container = ProviderContainer(
          overrides: [
            kcSseClientProvider.overrideWithValue(controlledSse),
            notificationsRepositoryProvider.overrideWithValue(repo),
            pushMessagingClientProvider.overrideWithValue(
              _DelayedPushClient(initCompleter),
            ),
          ],
        );
        addTearDown(container.dispose);

        final ctrl = container.read(
          realtimeOrderSyncControllerProvider.notifier,
        );
        final startFuture = ctrl.startForSession(
          session: _customerSession('cust-race', 'tok-race'),
          deviceId: 'dev-race',
          onAuthoritativeRefresh: (_) async {},
        );
        await Future<void>.delayed(Duration.zero);

        await ctrl.cleanupOnLogout(bearerToken: 'tok-race');
        initCompleter.complete(false);
        await startFuture;

        expect(repo.revokeCalls, 0);
        expect(controlledSse.connectCount, 1);
        expect(controlledSse.current!.hasListener, isFalse);
        expect(
          container.read(realtimeOrderSyncControllerProvider).activeUserId,
          isNull,
        );
      },
    );

    test(
      'event SSE session_revoked menghentikan SSE dan memicu callback onSessionRevoked',
      () async {
        final controlledSse = _ControlledSseClient();
        final container = ProviderContainer(
          overrides: [
            kcSseClientProvider.overrideWithValue(controlledSse),
            notificationsRepositoryProvider.overrideWithValue(
              _NoopNotificationsRepository(),
            ),
            pushMessagingClientProvider.overrideWithValue(
              const SafeFallbackPushMessagingClient(),
            ),
          ],
        );
        addTearDown(container.dispose);

        var revokedCalled = 0;
        await container
            .read(realtimeOrderSyncControllerProvider.notifier)
            .startForSession(
              session: _customerSession('u-rev', 'tok-rev'),
              deviceId: 'dev-rev',
              onAuthoritativeRefresh: (_) async {},
              onSessionRevoked: (_) => revokedCalled++,
            );

        controlledSse.current!.add(
          const RealtimeSseEvent(
            type: RealtimeSseEventType.sessionRevoked,
            data: {},
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(revokedCalled, 1);
        expect(
          container.read(realtimeOrderSyncControllerProvider).isConnected,
          isFalse,
        );
        expect(
          container.read(realtimeOrderSyncControllerProvider).activeUserId,
          isNull,
        );
      },
    );
  });
}
