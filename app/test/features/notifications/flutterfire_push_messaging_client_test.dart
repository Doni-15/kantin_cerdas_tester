import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/push_messaging_client.dart';
import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';

class _FirebaseSdk implements FirebasePushSdk {
  final tokens = StreamController<String>.broadcast();
  final messages = StreamController<RemoteMessage>.broadcast();
  Future<bool> Function()? initializeCallback;
  AuthorizationStatus permission = AuthorizationStatus.authorized;
  AuthorizationStatus promptResult = AuthorizationStatus.authorized;
  Completer<AuthorizationStatus>? pendingPrompt;
  int initialized = 0;
  int prompts = 0;
  int tokenReads = 0;
  String? token = 'firebase_registration_token';

  @override
  Future<bool> initialize() async {
    initialized++;
    return await initializeCallback?.call() ?? true;
  }

  @override
  Future<AuthorizationStatus> notificationPermission() async => permission;

  @override
  Future<AuthorizationStatus> requestNotificationPermission() async {
    prompts++;
    permission = await pendingPrompt?.future ?? promptResult;
    return permission;
  }

  @override
  Future<String?> getToken() async {
    tokenReads++;
    return token;
  }

  @override
  Stream<String> get onTokenRefresh => tokens.stream;

  @override
  Stream<RemoteMessage> get onForegroundMessage => messages.stream;
}

const _nativeChannel = MethodChannel('id.kantincerdas.app/order_notifications');

final _payload = <String, Object?>{
  'binding_id': 'b6fc0993-ec0b-4f43-ac1e-f47c7a43a83d',
  'event_id': 'c68cfb37-a04b-4c8e-a8ff-9302e98128bd',
  'event_type': 'order_ready',
  'order_id': '5695cc23-469e-489d-a19e-33c78e993155',
  'recipient_role': 'customer',
  'expires_at': '2100-02-24T11:00:00.000Z',
};

(_FirebaseSdk, StreamController<Object?>, FlutterFirePushMessagingClient)
_createClient() {
  final sdk = _FirebaseSdk();
  final taps = StreamController<Object?>.broadcast();
  final client = FlutterFirePushMessagingClient(
    sdk: sdk,
    nativeTaps: taps.stream,
  );
  addTearDown(() async {
    await client.dispose();
    await sdk.tokens.close();
    await sdk.messages.close();
    await taps.close();
  });
  return (sdk, taps, client);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'build default memakai fallback tanpa menginisialisasi Firebase',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final client = container.read(pushMessagingClientProvider);
      expect(client, isA<SafeFallbackPushMessagingClient>());
      expect(await client.initializeSafely(), isFalse);
      expect(client.isAvailable, isFalse);
      expect(await client.getToken(), isNull);
    },
  );

  test(
    'init tanpa Firebase default gagal aman dan percobaan berikutnya single-flight',
    () async {
      final (sdk, taps, client) = _createClient();
      sdk.initializeCallback = () async =>
          throw FirebaseException(plugin: 'core', code: 'no-app');
      expect(await client.initializeSafely(), isFalse);
      expect(client.isAvailable, isFalse);
      expect(
        await client.requestPermission(),
        PushPermissionStatus.unavailable,
      );
      expect(sdk.tokenReads, 0);
      expect(taps.hasListener, isFalse);

      final initializing = Completer<bool>();
      sdk.initializeCallback = () => initializing.future;
      final first = client.initializeSafely();
      final second = client.initializeSafely();
      expect(identical(first, second), isTrue);
      initializing.complete(true);
      expect(await Future.wait([first, second]), [true, true]);
      expect(sdk.initialized, 2);
      expect(taps.hasListener, isTrue);
    },
  );

  test(
    'prompt permission single-flight, denial menahan token dan revokasi izin menahan rotasi',
    () async {
      final (sdk, _, client) = _createClient();
      sdk.permission = AuthorizationStatus.notDetermined;
      final prompt = sdk.pendingPrompt = Completer<AuthorizationStatus>();
      expect(await client.initializeSafely(), isTrue);

      final first = client.requestPermission();
      final second = client.requestPermission();
      expect(identical(first, second), isTrue);
      prompt.complete(AuthorizationStatus.denied);
      expect(await first, PushPermissionStatus.denied);
      expect(await client.requestPermission(), PushPermissionStatus.denied);
      expect(await client.getToken(), isNull);
      expect(sdk.prompts, 1);
      expect(sdk.tokenReads, 0);

      sdk.permission = AuthorizationStatus.authorized;
      expect(await client.requestPermission(), PushPermissionStatus.granted);
      expect(await client.getToken(), sdk.token);
      sdk.token = 'tiny';
      expect(await client.getToken(), isNull);

      final tokens = <String>[];
      final subscription = client.onTokenRefresh.listen(tokens.add);
      addTearDown(subscription.cancel);
      sdk.tokens.add('new_firebase_registration_token');
      await Future<void>.delayed(Duration.zero);
      sdk.permission = AuthorizationStatus.deniedPermanently;
      sdk.tokens.add('denied_firebase_registration_token');
      await Future<void>.delayed(Duration.zero);
      expect(
        await client.requestPermission(),
        PushPermissionStatus.deniedPermanently,
      );
      expect(tokens, ['new_firebase_registration_token']);
    },
  );

  test(
    'data-only memetakan foreground, tap background dan cold-start melalui channel native',
    () async {
      final (sdk, taps, client) = _createClient();
      final foreground = <IncomingPushMessage>[];
      final opened = <IncomingPushMessage>[];
      addTearDown(client.onForegroundMessage.listen(foreground.add).cancel);
      addTearDown(client.onMessageOpenedApp.listen(opened.add).cancel);

      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var initialReads = 0;
      messenger.setMockMethodCallHandler(_nativeChannel, (call) async {
        expect(call.method, 'getInitialTap');
        return initialReads++ == 0 ? _payload : null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(_nativeChannel, null),
      );
      expect(await client.initializeSafely(), isTrue);
      sdk.messages.add(RemoteMessage(data: _payload));
      sdk.messages.add(
        RemoteMessage(
          data: _payload,
          notification: const RemoteNotification(title: 'Discard'),
        ),
      );
      sdk.messages.add(
        RemoteMessage(data: {..._payload}..remove('binding_id')),
      );
      sdk.messages.add(
        RemoteMessage(data: {..._payload, 'event_type': 'selesai'}),
      );
      sdk.messages.add(
        RemoteMessage(data: {..._payload, 'recipient_role': 'owner'}),
      );
      sdk.messages.add(
        RemoteMessage(
          data: {..._payload, 'expires_at': '2020-01-01T00:00:00Z'},
        ),
      );
      sdk.messages.add(RemoteMessage(data: {..._payload, 'order_id': 42}));
      taps.add({..._payload, 'title': 'Discard'});
      taps.add(_payload);
      await Future<void>.delayed(Duration.zero);

      expect(foreground.single.origin, PushMessageOrigin.foreground);
      expect(foreground.single.orderId, _payload['order_id']);
      expect(foreground.single.bindingId, _payload['binding_id']);
      expect(foreground.single.expiresAt, DateTime.utc(2100, 2, 24, 11));
      expect(foreground.single.title, isEmpty);
      expect(opened.single.origin, PushMessageOrigin.backgroundTap);
      expect(
        (await client.getInitialMessage())?.origin,
        PushMessageOrigin.coldStartTap,
      );
      expect(await client.getInitialMessage(), isNull);
      expect(initialReads, 2);
      sdk.permission = AuthorizationStatus.denied;
      sdk.messages.add(RemoteMessage(data: _payload));
      taps.add(_payload);
      await Future<void>.delayed(Duration.zero);
      expect(foreground, hasLength(1));
      expect(opened, hasLength(1));
      expect(await client.getInitialMessage(), isNull);
      expect(initialReads, 2);
    },
  );

  test(
    'dispose sebelum init selesai tidak memasang listener platform',
    () async {
      final (sdk, taps, client) = _createClient();
      final initializing = Completer<bool>();
      sdk.initializeCallback = () => initializing.future;
      final start = client.initializeSafely();
      await client.dispose();
      initializing.complete(true);
      expect(await start, isFalse);
      expect(await client.initializeSafely(), isFalse);
      expect(sdk.messages.hasListener, isFalse);
      expect(taps.hasListener, isFalse);
    },
  );
}
