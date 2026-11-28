import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';
import 'package:kantin_cerdas/features/notifications/application/push_notification_coordinator.dart';
import 'package:kantin_cerdas/features/notifications/application/realtime_order_sync_controller.dart';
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
  final List<Map<String, String>> registeredDevices = [];
  final List<Map<String, String>> revokedDevices = [];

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
    revokedDevices.add({'bearerToken': bearerToken, 'deviceId': deviceId});
    return PushDeviceRevocationDto(
      deviceId: deviceId,
      revoked: true,
      topicsRotated: true,
    );
  }

  @override
  Future<NotificationsStatusDto> getStatus({required String bearerToken}) =>
      throw UnimplementedError();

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
  final tokenRefreshController = StreamController<String>.broadcast();
  final foregroundController =
      StreamController<IncomingPushMessage>.broadcast();
  final openedController = StreamController<IncomingPushMessage>.broadcast();

  @override
  bool get isAvailable => true;

  @override
  Future<bool> initializeSafely() async => true;

  @override
  Future<PushPermissionStatus> requestPermission() async =>
      PushPermissionStatus.granted;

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

void main() {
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
                deviceId: 'android-dev-1',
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
            deviceId: 'dev-1',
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

          // Logout cleanup -> DELETE /v1/notifications/devices/dev-1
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
          expect(fakeRepo.revokedDevices.first['deviceId'], 'dev-1');
          expect(
            container.read(realtimeOrderSyncControllerProvider).activeUserId,
            isNull,
          );

          // Admin tidak pernah membuka SSE atau mendaftar perangkat (ADMIN-005)
          final connectsBefore = fakeSse.connectCount;
          final regsBefore = fakeRepo.registeredDevices.length;
          await ctrl.startForSession(
            session: _session(userId: 'admin-1', role: KcAccountRole.admin),
            deviceId: 'dev-1',
            onAuthoritativeRefresh: (_) async {},
          );
          expect(fakeSse.connectCount, connectsBefore);
          expect(fakeRepo.registeredDevices.length, regsBefore);
        },
      );
    },
  );
}
