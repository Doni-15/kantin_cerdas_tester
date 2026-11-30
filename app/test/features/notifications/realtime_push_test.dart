import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:kantin_cerdas/app/kantin_cerdas_app.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/core/storage/kc_session_storage.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/features/ai/data/storage/kc_ai_chat_storage.dart';
import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';
import 'package:kantin_cerdas/features/notifications/application/push_notification_coordinator.dart';
import 'package:kantin_cerdas/features/notifications/application/realtime_order_sync_controller.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/push_installation_fence.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/kc_installation_identity.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/push_messaging_client.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/realtime_sse_client.dart';
import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';
import 'package:kantin_cerdas/features/notifications/data/repositories/notifications_repository.dart';

AuthSessionDto _session({
  required String userId,
  required KcAccountRole role,
  String token = 'access-token-1',
  bool profileComplete = true,
}) {
  return AuthSessionDto(
    accessToken: token,
    refreshToken: 'refresh-$userId',
    expiresAt: DateTime.utc(2026, 12, 1),
    account: AuthAccountDto(
      id: userId,
      email: '$userId@kampus.ac.id',
      displayName: 'User $userId',
      role: role,
      hasPhoto: false,
      canManageCredentials: true,
      profileComplete: profileComplete,
    ),
  );
}

class _FakeNotificationsRepository implements NotificationsRepository {
  _FakeNotificationsRepository({
    this.beforeRegister,
    this.bindingId,
    this.onRevoke,
    this.fcmEnabled = true,
  });

  final Future<void> Function(String bearerToken)? beforeRegister;
  final String? bindingId;
  final void Function()? onRevoke;
  final bool fcmEnabled;
  final List<Map<String, String>> registeredDevices = [];
  final List<Map<String, String>> revokedDevices = [];
  final List<(String, String, String)> operations = [];

  @override
  Future<PushDeviceRegistrationDto> registerDevice({
    required String bearerToken,
    required String deviceId,
    required String fcmToken,
    String platform = 'android',
  }) async {
    registeredDevices.add({
      'bearerToken': bearerToken,
      'deviceId': deviceId,
      'fcmToken': fcmToken,
      'platform': platform,
    });
    operations.add(('register', bearerToken, deviceId));
    await beforeRegister?.call(bearerToken);
    return PushDeviceRegistrationDto(
      id: 'reg-1',
      deviceId: deviceId,
      platform: platform,
      isActive: true,
      updatedAt: DateTime.utc(2026, 11, 27),
      bindingId: bindingId,
    );
  }

  @override
  Future<PushDeviceRevocationDto> revokeDevice({
    required String bearerToken,
    required String deviceId,
    String? bindingId,
  }) async {
    onRevoke?.call();
    revokedDevices.add({'bearerToken': bearerToken, 'deviceId': deviceId});
    operations.add(('revoke', bearerToken, deviceId));
    return PushDeviceRevocationDto(
      deviceId: deviceId,
      revoked: true,
      topicsRotated: true,
    );
  }

  @override
  Future<NotificationsStatusDto> getStatus({
    required String bearerToken,
  }) async => NotificationsStatusDto(
    fcmEnabled: fcmEnabled,
    fcmConfigured: fcmEnabled,
    supabaseBroadcastEnabled: false,
    realtimeStreamAvailable: true,
  );

  @override
  Future<RealtimeChannelGrantDto> getChannelGrant({
    required String bearerToken,
  }) => throw UnimplementedError();

  @override
  Future<RealtimeSignalsPageDto> pollSignals({
    required String bearerToken,
    int afterSeq = 0,
    int limit = 50,
  }) => throw UnimplementedError();
}

class _RecordingFence implements PushInstallationFence {
  final operations = <String>[];

  @override
  Future<bool> bind({required String bindingId, required String role}) async {
    operations.add('bind:$bindingId:$role');
    return true;
  }

  @override
  Future<bool> clear([String? expectedBindingId]) async {
    operations.add('clear:$expectedBindingId');
    return true;
  }

  @override
  Future<bool> claimForeground(IncomingPushMessage message) async => true;
}

class _FakeSseClient implements KcSseClient {
  int connectCount = 0;
  StreamController<RealtimeSseEvent>? currentController;

  @override
  Stream<RealtimeSseEvent> connect({
    required String bearerToken,
    int afterSeq = 0,
  }) {
    connectCount++;
    currentController = StreamController<RealtimeSseEvent>();
    return currentController!.stream;
  }

  @override
  void close() {
    currentController?.close();
  }
}

class _FakePushMessagingClient implements PushMessagingClient {
  _FakePushMessagingClient({this.initialToken});

  final String? initialToken;
  int permissionRequests = 0;
  final tokenRefreshController = StreamController<String>.broadcast();
  final foregroundController =
      StreamController<IncomingPushMessage>.broadcast();
  final openedController = StreamController<IncomingPushMessage>.broadcast();

  @override
  bool get isAvailable => true;

  @override
  Future<bool> initializeSafely() async => true;

  @override
  Future<PushPermissionStatus> requestPermission() async {
    permissionRequests++;
    return PushPermissionStatus.granted;
  }

  @override
  Future<String?> getToken() async => initialToken;

  @override
  Stream<String> get onTokenRefresh => tokenRefreshController.stream;

  @override
  Stream<IncomingPushMessage> get onForegroundMessage =>
      foregroundController.stream;

  @override
  Stream<IncomingPushMessage> get onMessageOpenedApp => openedController.stream;

  @override
  Future<IncomingPushMessage?> getInitialMessage() async => null;

  @override
  Future<void> dispose() async {
    await tokenRefreshController.close();
    await foregroundController.close();
    await openedController.close();
  }
}

class _LoginTransport implements KcHttpTransport {
  @override
  Future<KcHttpResponse> send({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    required Duration timeout,
    Uint8List? body,
  }) async {
    final data = switch (uri.path) {
      '/v1/auth/login' => {
        'access_token': 'qa-access',
        'refresh_token': 'qa-refresh',
        'expires_at': '2100-01-01T00:00:00.000Z',
        'account': {
          'id': 'qc008-account',
          'email': 'qa@example.test',
          'display_name': 'Akun QA',
          'role': 'customer',
          'has_photo': false,
          'profile_complete': true,
          'can_manage_credentials': true,
        },
      },
      '/v1/catalog/stalls' => {'items': <Object>[]},
      '/v1/customer/cart' => {
        'items': <Object>[],
        'draft_version': 0,
        'can_checkout': false,
      },
      '/v1/auth/logout' => null,
      _ => throw StateError('Unexpected $method ${uri.path}'),
    };
    return KcHttpResponse(
      statusCode: 200,
      headers: const {},
      bodyBytes: Uint8List.fromList(
        utf8.encode(jsonEncode({'success': true, 'data': data})),
      ),
    );
  }

  @override
  void close() {}
}

const _identityChannel = MethodChannel(
  'id.kantincerdas.app/installation_identity',
);
const _qaInstallationA = 'android-aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _qaInstallationB = 'android-bbbbbbbb-bbbb-4bbb-9bbb-bbbbbbbbbbbb';

class _FixtureInstallationIdentity extends KcInstallationIdentity {
  int reads = 0;

  @override
  Future<String?> load() async {
    reads++;
    return _qaInstallationA;
  }
}

void _mockPlatformIdentity(Future<Object?> Function(MethodCall) handler) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(_identityChannel, handler);
  addTearDown(() => messenger.setMockMethodCallHandler(_identityChannel, null));
}

ProviderContainer _notifyContainer(
  _FakeNotificationsRepository repo, {
  _FakeSseClient? sse,
  _FakePushMessagingClient? push,
  PushInstallationFence? fence,
}) {
  final client =
      push ?? _FakePushMessagingClient(initialToken: 'token-fcm-sintetis-0001');
  addTearDown(client.dispose);
  final container = ProviderContainer(
    overrides: [
      notificationsRepositoryProvider.overrideWithValue(repo),
      kcSseClientProvider.overrideWithValue(sse ?? _FakeSseClient()),
      pushMessagingClientProvider.overrideWithValue(client),
      if (fence != null) pushInstallationFenceProvider.overrideWithValue(fence),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Future<void> _startSession(
  RealtimeOrderSyncController controller, {
  String user = 'c1',
  String bearer = 'access-c1',
}) => controller.startForSession(
  session: _session(userId: user, role: KcAccountRole.customer, token: bearer),
  onAuthoritativeRefresh: (_) async {},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'role rebind clears an uncertain registration locally without an unscoped DELETE',
    () async {
      _mockPlatformIdentity((_) async => _qaInstallationA);
      final fence = _RecordingFence();
      final repo = _FakeNotificationsRepository(
        beforeRegister: (_) async => throw KcApiException.timeout(),
      );
      final container = _notifyContainer(repo, fence: fence);
      final controller = container.read(
        realtimeOrderSyncControllerProvider.notifier,
      );
      await _startSession(controller);
      expect(repo.registeredDevices, hasLength(1));
      expect(
        await controller.cleanupOnLogout(revokeUnconfirmed: false),
        isTrue,
      );
      expect(fence.operations, ['clear:null']);
      expect(repo.revokedDevices, isEmpty);
    },
  );

  test(
    'disabled server push clears native scope without asking permission',
    () async {
      final repo = _FakeNotificationsRepository(fcmEnabled: false);
      final fence = _RecordingFence();
      final sse = _FakeSseClient();
      final push = _FakePushMessagingClient(
        initialToken: 'token-fcm-sintetis-0001',
      );
      final container = _notifyContainer(
        repo,
        fence: fence,
        push: push,
        sse: sse,
      );
      await _startSession(
        container.read(realtimeOrderSyncControllerProvider.notifier),
      );
      expect(push.permissionRequests, 0);
      expect(sse.connectCount, 1);
      expect(repo.registeredDevices, isEmpty);
      expect(fence.operations, ['clear:null']);
      expect(
        container.read(realtimeOrderSyncControllerProvider).pushAvailable,
        isFalse,
      );
    },
  );

  test(
    'FCM installs only an acknowledged binding and clears before revoke',
    () async {
      _mockPlatformIdentity((_) async => _qaInstallationA);
      final fence = _RecordingFence();
      final repo = _FakeNotificationsRepository(
        bindingId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        onRevoke: () => fence.operations.add('revoke'),
      );
      final container = _notifyContainer(repo, fence: fence);
      final controller = container.read(
        realtimeOrderSyncControllerProvider.notifier,
      );
      await _startSession(controller);
      expect(
        container.read(realtimeOrderSyncControllerProvider).registeredBindingId,
        repo.bindingId,
      );
      expect(await controller.cleanupOnLogout(), isTrue);
      expect(fence.operations, [
        'bind:${repo.bindingId}:customer',
        'clear:${repo.bindingId}',
        'revoke',
      ]);
      expect(
        container.read(realtimeOrderSyncControllerProvider).registeredBindingId,
        isNull,
      );
    },
  );

  test(
    'FCM opt-in rejects a legacy registration without an acknowledged binding',
    () async {
      _mockPlatformIdentity((_) async => _qaInstallationA);
      final fence = _RecordingFence();
      final repo = _FakeNotificationsRepository();
      final container = _notifyContainer(repo, fence: fence);
      final controller = container.read(
        realtimeOrderSyncControllerProvider.notifier,
      );
      await _startSession(controller);
      final state = container.read(realtimeOrderSyncControllerProvider);
      expect(state.registeredDeviceId, isNull);
      expect(state.registeredBindingId, isNull);
      expect(state.errorMessage, isNotNull);
      expect(fence.operations, isEmpty);
      expect(await controller.cleanupOnLogout(), isTrue);
      expect(repo.revokedDevices, hasLength(1));
    },
  );

  testWidgets('QC-008 produksi meneruskan identitas instalasi dari platform', (
    tester,
  ) async {
    final identity = _FixtureInstallationIdentity();
    final repo = _FakeNotificationsRepository();
    final sse = _FakeSseClient();
    final push = _FakePushMessagingClient(
      initialToken: 'token-fcm-sintetis-0001',
    );
    addTearDown(push.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          kcHttpTransportProvider.overrideWithValue(_LoginTransport()),
          kcSessionStorageProvider.overrideWithValue(
            InMemoryKcSessionStorage(),
          ),
          kcAiChatStorageProvider.overrideWithValue(InMemoryKcAiChatStorage()),
          kcInstallationIdentityProvider.overrideWithValue(identity),
          notificationsRepositoryProvider.overrideWithValue(repo),
          kcSseClientProvider.overrideWithValue(sse),
          pushMessagingClientProvider.overrideWithValue(push),
        ],
        child: const KantinCerdasApp(autoRestoreSession: false),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(KantinCerdasApp)),
    );
    await container
        .read(authControllerProvider.notifier)
        .login(email: 'qa@example.test', password: 'PasswordSyntetis1!');
    await tester.pumpAndSettle();
    final auth = container.read(authControllerProvider);
    final realtime = container.read(realtimeOrderSyncControllerProvider);
    expect(auth.isAuthenticated, isTrue, reason: auth.errorMessage);
    expect(realtime.activeUserId, 'qc008-account');
    expect(identity.reads, 1, reason: realtime.errorMessage);
    expect(
      repo.registeredDevices.map((e) => e['deviceId']),
      [_qaInstallationA],
      reason: realtime.errorMessage,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test(
    'QC-008 sesi baru memuat ID lokal yang sama, logout hanya mencabut instalasi tersebut',
    () async {
      var storedIdentity = _qaInstallationA;
      _mockPlatformIdentity((call) async {
        expect(call.method, 'readOrCreate');
        return storedIdentity;
      });
      final repo = _FakeNotificationsRepository();
      final a = _notifyContainer(
        repo,
        push: _FakePushMessagingClient(initialToken: 'token-fcm-sintetis-000a'),
      );
      await _startSession(a.read(realtimeOrderSyncControllerProvider.notifier));

      final reopenedA = _notifyContainer(
        repo,
        push: _FakePushMessagingClient(initialToken: 'token-fcm-sintetis-000a'),
      );
      final controllerA = reopenedA.read(
        realtimeOrderSyncControllerProvider.notifier,
      );
      await _startSession(controllerA);

      storedIdentity = _qaInstallationB;
      final b = _notifyContainer(
        repo,
        push: _FakePushMessagingClient(initialToken: 'token-fcm-sintetis-000b'),
      );
      await _startSession(b.read(realtimeOrderSyncControllerProvider.notifier));
      expect(repo.registeredDevices.map((e) => e['deviceId']), [
        _qaInstallationA,
        _qaInstallationA,
        _qaInstallationB,
      ]);
      expect(await controllerA.cleanupOnLogout(), isTrue);
      expect(repo.revokedDevices.single['deviceId'], _qaInstallationA);
      expect(
        b.read(realtimeOrderSyncControllerProvider).registeredDeviceId,
        _qaInstallationB,
      );
    },
  );

  test(
    'QC-008 ID lama atau galat penyimpanan tidak mendaftarkan push; SSE tetap berjalan',
    () async {
      var throwPlatformError = false;
      _mockPlatformIdentity((_) async {
        if (throwPlatformError) {
          throw PlatformException(code: 'INSTALLATION_ID_UNAVAILABLE');
        }
        return 'kantin-cerdas-legacy-global';
      });
      final repo = _FakeNotificationsRepository();
      final sse = _FakeSseClient();
      final push = _FakePushMessagingClient(
        initialToken: 'token-fcm-sintetis-0001',
      );
      final container = _notifyContainer(repo, sse: sse, push: push);
      final controller = container.read(
        realtimeOrderSyncControllerProvider.notifier,
      );
      await _startSession(controller);
      expect(sse.connectCount, 1);
      expect(
        container.read(realtimeOrderSyncControllerProvider).pushAvailable,
        isFalse,
      );
      expect(await controller.cleanupOnLogout(), isTrue);
      throwPlatformError = true;
      await _startSession(controller);
      expect(sse.connectCount, 2);
      expect(push.permissionRequests, 0);
      expect(repo.operations, isEmpty);
    },
  );

  test(
    'QC-008 logout saat baca identitas tidak membuka registrasi sesi lama',
    () async {
      final platformEntered = Completer<void>();
      final platformResult = Completer<String>();
      _mockPlatformIdentity((_) async {
        platformEntered.complete();
        return platformResult.future;
      });
      final repo = _FakeNotificationsRepository();
      final sse = _FakeSseClient();
      final push = _FakePushMessagingClient(
        initialToken: 'token-fcm-sintetis-0001',
      );
      final container = _notifyContainer(repo, sse: sse, push: push);
      final controller = container.read(
        realtimeOrderSyncControllerProvider.notifier,
      );
      final start = _startSession(controller);
      await platformEntered.future;
      expect(await controller.cleanupOnLogout(), isTrue);
      platformResult.complete(_qaInstallationA);
      await start;
      expect(push.permissionRequests, 0);
      expect(repo.operations, isEmpty);
      expect(sse.currentController?.hasListener, isFalse);
      expect(
        container.read(realtimeOrderSyncControllerProvider).activeUserId,
        isNull,
      );
    },
  );

  test(
    'QC-008 pergantian akun mengurutkan register A, revoke A, register B',
    () async {
      _mockPlatformIdentity((_) async => _qaInstallationA);
      final firstRegister = Completer<void>();
      final releaseRegister = Completer<void>();
      final repo = _FakeNotificationsRepository(
        beforeRegister: (bearer) async {
          if (bearer == 'access-c1') {
            firstRegister.complete();
            await releaseRegister.future;
          }
        },
      );
      final container = _notifyContainer(repo);
      final controller = container.read(
        realtimeOrderSyncControllerProvider.notifier,
      );
      final startA = _startSession(controller);
      await firstRegister.future;
      final startB = _startSession(controller, user: 'c2', bearer: 'access-c2');
      expect(repo.operations, [('register', 'access-c1', _qaInstallationA)]);
      releaseRegister.complete();
      await Future.wait([startA, startB]);
      expect(repo.operations, [
        ('register', 'access-c1', _qaInstallationA),
        ('revoke', 'access-c1', _qaInstallationA),
        ('register', 'access-c2', _qaInstallationA),
      ]);
      final state = container.read(realtimeOrderSyncControllerProvider);
      expect(state.activeUserId, 'c2');
      expect(state.registeredDeviceId, _qaInstallationA);
    },
  );

  test(
    'QC-008 hanya hasil registrasi yang tidak pasti memicu pencabutan',
    () async {
      _mockPlatformIdentity((_) async => _qaInstallationA);
      for (final error in [
        KcApiException.timeout(),
        const KcApiException(
          statusCode: 400,
          code: 'VALIDATION_ERROR',
          message: 'Input tidak valid.',
        ),
      ]) {
        final repo = _FakeNotificationsRepository(
          beforeRegister: (_) async => throw error,
        );
        final container = _notifyContainer(repo);
        final controller = container.read(
          realtimeOrderSyncControllerProvider.notifier,
        );
        await _startSession(controller);
        expect(repo.registeredDevices.single['deviceId'], _qaInstallationA);
        expect(
          container
              .read(realtimeOrderSyncControllerProvider)
              .registeredDeviceId,
          isNull,
        );
        expect(await controller.cleanupOnLogout(), isTrue);
        expect(
          repo.revokedDevices.map((e) => e['deviceId']),
          error.isTimeout ? [_qaInstallationA] : isEmpty,
        );
      }
    },
  );

  group('SSE Parser (Realtime Order Signals & Heartbeat)', () {
    test('mem-parse connected, order_signal, dan mengabaikan : ping', () async {
      final rawLines = Stream<String>.fromIterable([
        ': ping',
        '',
        'event: connected',
        'data: {"role":"customer","customer_epoch":1,"last_seq":4}',
        '',
        'id: 5',
        'event: order_signal',
        'data: {"seq":5,"event_id":"evt-5","order_id":"ord-1","stall_id":"st-1","to_status":"siap_diambil","audience_scope":"customer","created_at":"2026-11-27T10:00:00Z"}',
        '',
      ]);

      final events = await parseRealtimeSseLines(rawLines).toList();
      expect(events, hasLength(2));
      expect(events[0].type, RealtimeSseEventType.connected);
      expect(events[1].type, RealtimeSseEventType.orderSignal);
      expect(events[1].id, 5);
      expect(events[1].signal?.orderId, 'ord-1');
    });
  });

  group('Push Authorization Gate & Coordinator (ORDER-017A, ADMIN-005)', () {
    const ownerEvent = IncomingPushMessage(
      eventId: 'evt-owner-1',
      eventTypeRaw: 'order_created',
      orderId: 'order-1',
      recipientRoleRaw: 'owner',
      origin: PushMessageOrigin.backgroundTap,
    );

    const customerEvent = IncomingPushMessage(
      eventId: 'evt-cust-1',
      eventTypeRaw: 'order_ready',
      orderId: 'order-2',
      recipientRoleRaw: 'customer',
      origin: PushMessageOrigin.coldStartTap,
    );

    test(
      'menolak unauthenticated, profil belum lengkap, Admin, dan eskalasi Customer -> Owner',
      () {
        // 1. Unauthenticated
        expect(
          resolveAuthorizedPushDestination(
            message: customerEvent,
            account: null,
          ).rejectionReason,
          PushRejectionReason.unauthenticated,
        );

        // 2. Profil belum lengkap
        final incomplete = _session(
          userId: 'u1',
          role: KcAccountRole.customer,
          profileComplete: false,
        ).account;
        expect(
          resolveAuthorizedPushDestination(
            message: customerEvent,
            account: incomplete,
          ).rejectionReason,
          PushRejectionReason.profileIncomplete,
        );

        // 3. Admin (ADMIN-005)
        final admin = _session(userId: 'a1', role: KcAccountRole.admin).account;
        expect(
          resolveAuthorizedPushDestination(
            message: customerEvent,
            account: admin,
          ).rejectionReason,
          PushRejectionReason.adminForbidden,
        );

        // 4. Eskalasi Customer -> Owner
        final customer = _session(
          userId: 'c1',
          role: KcAccountRole.customer,
        ).account;
        expect(
          resolveAuthorizedPushDestination(
            message: ownerEvent,
            account: customer,
          ).rejectionReason,
          PushRejectionReason.roleEscalationDenied,
        );

        // 5. Event di luar 7 ORDER-017A (selesai / gagal_diambil) ditolak
        const nonPushEvent = IncomingPushMessage(
          eventId: 'evt-term',
          eventTypeRaw: 'gagal_diambil',
          orderId: 'order-9',
          recipientRoleRaw: 'customer',
          origin: PushMessageOrigin.backgroundTap,
        );
        expect(
          resolveAuthorizedPushDestination(
            message: nonPushEvent,
            account: customer,
          ).rejectionReason,
          PushRejectionReason.unsupportedEvent,
        );
      },
    );

    test(
      'deduplikasi event_id dan selalu memicu refresh REST otoritatif sebelum navigasi',
      () async {
        final refreshedReasons = <String>[];
        final navigatedOrders = <String>[];
        final coordinator = PushNotificationCoordinator(
          onAuthoritativeRefresh: (reason) async =>
              refreshedReasons.add(reason),
          onNavigateToDestination: (dest) => navigatedOrders.add(dest.orderId),
        );

        final customer = _session(
          userId: 'c1',
          role: KcAccountRole.customer,
        ).account;

        final first = await coordinator.handleIncoming(
          message: customerEvent,
          account: customer,
        );
        final duplicate = await coordinator.handleIncoming(
          message: customerEvent,
          account: customer,
        );

        expect(first.isAuthorized, isTrue);
        expect(
          first.destination?.route,
          PushDestinationRoute.customerOrderDetail,
        );
        expect(duplicate.isAuthorized, isFalse);
        expect(duplicate.rejectionReason, PushRejectionReason.duplicateEvent);
        expect(refreshedReasons, ['push:order_ready']);
        expect(navigatedOrders, ['order-2']);
      },
    );
  });

  group(
    'RealtimeOrderSyncController (SSE Refresh, FCM R2 Lifecycle & Safe Fallback)',
    () {
      test(
        'degradasi aman tanpa crash saat google-services.json belum ada (SafeFallbackPushMessagingClient)',
        () async {
          final fakeRepo = _FakeNotificationsRepository();
          final fakeSse = _FakeSseClient();
          final container = ProviderContainer(
            overrides: [
              notificationsRepositoryProvider.overrideWithValue(fakeRepo),
              kcSseClientProvider.overrideWithValue(fakeSse),
              pushMessagingClientProvider.overrideWithValue(
                const SafeFallbackPushMessagingClient(),
              ),
            ],
          );
          addTearDown(container.dispose);

          final refreshes = <String>[];
          await container
              .read(realtimeOrderSyncControllerProvider.notifier)
              .startForSession(
                session: _session(userId: 'c1', role: KcAccountRole.customer),
                onAuthoritativeRefresh: (r) async => refreshes.add(r),
              );

          expect(fakeRepo.registeredDevices, isEmpty);
          expect(fakeSse.connectCount, 1);

          // Sinyal SSE masuk -> picu REST refresh otoritatif
          fakeSse.currentController!.add(
            RealtimeSseEvent(
              type: RealtimeSseEventType.orderSignal,
              data: const {},
              signal: RealtimeOrderSignalDto(
                seq: 11,
                eventId: 'evt-11',
                orderId: 'ord-1',
                stallId: 'st-1',
                toStatus: 'diproses',
                audienceScope: 'customer',
                createdAt: DateTime.utc(2026, 11, 27),
              ),
            ),
          );
          await Future<void>.delayed(Duration.zero);

          expect(refreshes, ['order_signal']);
          expect(
            container.read(realtimeOrderSyncControllerProvider).lastSeq,
            11,
          );
        },
      );

      test(
        'registrasi token awal, token refresh dedup, ganti akun & logout cleanup mencabut perangkat (R2)',
        () async {
          _mockPlatformIdentity((_) async => _qaInstallationA);
          final fakeRepo = _FakeNotificationsRepository();
          final fakeSse = _FakeSseClient();
          final fakePush = _FakePushMessagingClient(
            initialToken: 'fcm-token-initial-0123456789',
          );
          final container = ProviderContainer(
            overrides: [
              notificationsRepositoryProvider.overrideWithValue(fakeRepo),
              kcSseClientProvider.overrideWithValue(fakeSse),
              pushMessagingClientProvider.overrideWithValue(fakePush),
            ],
          );
          addTearDown(container.dispose);

          final ctrl = container.read(
            realtimeOrderSyncControllerProvider.notifier,
          );

          await ctrl.startForSession(
            session: _session(
              userId: 'user-a',
              role: KcAccountRole.customer,
              token: 'token-a',
            ),
            onAuthoritativeRefresh: (_) async {},
          );
          expect(fakeRepo.registeredDevices, hasLength(1));

          final oldStream = fakeSse.currentController!;
          ctrl.updateBearerToken('rotated-bearer');
          await Future<void>.delayed(Duration.zero);
          expect(fakeSse.connectCount, 2);
          expect(oldStream.hasListener, isFalse);
          // Token refresh identik dideduplikasi; token baru didaftarkan ulang
          fakePush.tokenRefreshController.add('fcm-token-initial-0123456789');
          fakePush.tokenRefreshController.add('fcm-token-rotated-9876543210');
          await Future<void>.delayed(Duration.zero);
          expect(fakeRepo.registeredDevices, hasLength(2));
          expect(
            fakeRepo.registeredDevices.last['fcmToken'],
            'fcm-token-rotated-9876543210',
          );

          // Logout cleanup -> DELETE /v1/notifications/devices/<id instalasi>
          expect(
            fakeRepo.registeredDevices.last['bearerToken'],
            'rotated-bearer',
          );
          await ctrl.cleanupOnLogout();
          expect(
            fakeRepo.revokedDevices.single['bearerToken'],
            'rotated-bearer',
          );
          expect(fakeRepo.revokedDevices, hasLength(1));
          expect(fakeRepo.revokedDevices.first['deviceId'], _qaInstallationA);
          expect(
            container.read(realtimeOrderSyncControllerProvider).activeUserId,
            isNull,
          );

          // Admin tidak pernah membuka SSE atau mendaftar perangkat (ADMIN-005)
          final connectsBefore = fakeSse.connectCount;
          final regsBefore = fakeRepo.registeredDevices.length;
          await ctrl.startForSession(
            session: _session(userId: 'admin-1', role: KcAccountRole.admin),
            onAuthoritativeRefresh: (_) async {},
          );
          expect(fakeSse.connectCount, connectsBefore);
          expect(fakeRepo.registeredDevices.length, regsBefore);
        },
      );
    },
  );
}
