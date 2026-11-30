import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';

/// Status izin notifikasi Android 13+ (`POST_NOTIFICATIONS`) atau ketidaktersediaan runtime.
enum PushPermissionStatus { granted, denied, deniedPermanently, unavailable }

/// Boundary FCM Android non-secret (`REALTIME_PUSH_FINALIZATION.md`).
///
/// Aplikasi berinteraksi eksklusif melalui kontrak ini sehingga ketika
/// `google-services.json` atau runtime Firebase belum tersedia, sistem
/// melakukan degradasi aman (tanpa crash dan tanpa mengganggu alur pesanan/SSE).
abstract interface class PushMessagingClient {
  bool get isAvailable;

  /// Inisialisasi aman; mengembalikan `false` tanpa throw saat `google-services.json` belum ada.
  Future<bool> initializeSafely();

  Future<PushPermissionStatus> requestPermission();

  /// Mengambil token FCM registrasi (minimal 16 karakter) atau `null` jika tidak tersedia.
  Future<String?> getToken();

  Stream<String> get onTokenRefresh;

  Stream<IncomingPushMessage> get onForegroundMessage;

  Stream<IncomingPushMessage> get onMessageOpenedApp;

  Future<IncomingPushMessage?> getInitialMessage();

  Future<void> dispose();
}

/// Dipakai pada build tanpa opt-in Firebase dan pada platform selain Android.
class SafeFallbackPushMessagingClient implements PushMessagingClient {
  const SafeFallbackPushMessagingClient();

  @override
  bool get isAvailable => false;

  @override
  Future<bool> initializeSafely() async => false;

  @override
  Future<PushPermissionStatus> requestPermission() async =>
      PushPermissionStatus.unavailable;

  @override
  Future<String?> getToken() async => null;

  @override
  Stream<String> get onTokenRefresh => const Stream<String>.empty();

  @override
  Stream<IncomingPushMessage> get onForegroundMessage =>
      const Stream<IncomingPushMessage>.empty();

  @override
  Stream<IncomingPushMessage> get onMessageOpenedApp =>
      const Stream<IncomingPushMessage>.empty();

  @override
  Future<IncomingPushMessage?> getInitialMessage() async => null;

  @override
  Future<void> dispose() async {}
}

/// Firebase SDK boundary; Android owns background display and local tap events.
abstract interface class FirebasePushSdk {
  Future<bool> initialize();
  Future<AuthorizationStatus> notificationPermission();
  Future<AuthorizationStatus> requestNotificationPermission();
  Future<String?> getToken();
  Stream<String> get onTokenRefresh;
  Stream<RemoteMessage> get onForegroundMessage;
}

class _FlutterFirePushSdk implements FirebasePushSdk {
  FirebaseMessaging? _messaging;

  @override
  Future<bool> initialize() async {
    final app = await Firebase.initializeApp();
    final options = app.options;
    if (options.apiKey.trim().isEmpty ||
        options.projectId.trim().isEmpty ||
        options.messagingSenderId.trim().isEmpty ||
        !options.appId.startsWith('1:${options.messagingSenderId}:android:')) {
      return false;
    }
    final messaging = FirebaseMessaging.instance;
    if (!await messaging.isSupported()) return false;
    _messaging = messaging;
    return true;
  }

  @override
  Future<AuthorizationStatus> notificationPermission() async =>
      (await _messaging!.getNotificationSettings()).authorizationStatus;

  @override
  Future<AuthorizationStatus> requestNotificationPermission() async =>
      (await _messaging!.requestPermission()).authorizationStatus;

  @override
  Future<String?> getToken() {
    // Shelf FCM HTTP v1 targets registration tokens. FIDs use a different API.
    // ignore: deprecated_member_use
    return _messaging!.getToken();
  }

  @override
  Stream<String> get onTokenRefresh {
    // Keep rotations for the same registration token API used above.
    // ignore: deprecated_member_use
    return _messaging!.onTokenRefresh;
  }

  @override
  Stream<RemoteMessage> get onForegroundMessage => FirebaseMessaging.onMessage;
}

class FlutterFirePushMessagingClient implements PushMessagingClient {
  FlutterFirePushMessagingClient({FirebasePushSdk? sdk, this._nativeTaps})
    : _sdk = sdk ?? _FlutterFirePushSdk();

  static const _notificationMethods = MethodChannel(
    'id.kantincerdas.app/order_notifications',
  );
  static const _tapChannel = EventChannel(
    'id.kantincerdas.app/order_notification_taps',
  );
  static const _operationTimeout = Duration(seconds: 4);
  static const _permissionPromptTimeout = Duration(minutes: 2);
  static const _dataKeys = {
    'binding_id',
    'event_id',
    'event_type',
    'order_id',
    'recipient_role',
    'expires_at',
  };
  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );
  static final _utcStamp = RegExp(
    r'^(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2})(?:\.\d{1,6})?Z$',
  );

  final FirebasePushSdk _sdk;
  final Stream<Object?>? _nativeTaps;
  final _foreground = StreamController<IncomingPushMessage>.broadcast();
  final _opened = StreamController<IncomingPushMessage>.broadcast();
  StreamSubscription<RemoteMessage>? _foregroundSubscription;
  StreamSubscription<Object?>? _tapSubscription;
  Future<bool>? _initializing;
  Future<PushPermissionStatus>? _requestingPermission;
  bool _available = false;
  bool _disposed = false;

  @override
  bool get isAvailable => _available && !_disposed;

  @override
  Future<bool> initializeSafely() {
    if (_disposed || isAvailable) return Future.value(isAvailable);
    return _initializing ??= _initialize();
  }

  Future<bool> _initialize() async {
    try {
      final initialized = await _safely(_sdk.initialize, false);
      if (!initialized || _disposed) return false;
      _available = true;
      _foregroundSubscription = _sdk.onForegroundMessage.listen((message) {
        if (message.notification != null) return;
        unawaited(
          _publish(message.data, PushMessageOrigin.foreground, _foreground),
        );
      }, onError: (Object _) {});
      final taps = _nativeTaps ?? _tapChannel.receiveBroadcastStream();
      _tapSubscription = taps.listen(
        (tap) =>
            unawaited(_publish(tap, PushMessageOrigin.backgroundTap, _opened)),
        onError: (Object _) {},
      );
      return true;
    } catch (_) {
      _available = false;
      await _foregroundSubscription?.cancel();
      _foregroundSubscription = null;
      return false;
    } finally {
      _initializing = null;
    }
  }

  @override
  Future<PushPermissionStatus> requestPermission() {
    if (!isAvailable) return Future.value(PushPermissionStatus.unavailable);
    return _requestingPermission ??= _requestPermission();
  }

  Future<PushPermissionStatus> _requestPermission() async {
    try {
      var status = await _safely(_sdk.notificationPermission, null);
      if (!isAvailable) return PushPermissionStatus.unavailable;
      if (status == AuthorizationStatus.notDetermined) {
        status = await _safely(
          _sdk.requestNotificationPermission,
          null,
          timeout: _permissionPromptTimeout,
        );
      }
      if (!isAvailable) return PushPermissionStatus.unavailable;
      return switch (status) {
        AuthorizationStatus.authorized => PushPermissionStatus.granted,
        AuthorizationStatus.deniedPermanently =>
          PushPermissionStatus.deniedPermanently,
        null => PushPermissionStatus.unavailable,
        _ => PushPermissionStatus.denied,
      };
    } finally {
      _requestingPermission = null;
    }
  }

  Future<bool> _canUsePush() async =>
      isAvailable &&
      await _safely(_sdk.notificationPermission, null) ==
          AuthorizationStatus.authorized &&
      isAvailable;

  @override
  Future<String?> getToken() async {
    if (!await _canUsePush()) return null;
    final token = await _safely(_sdk.getToken, null);
    return isAvailable ? _validToken(token) : null;
  }

  @override
  Stream<String> get onTokenRefresh {
    if (!isAvailable) return const Stream.empty();
    return _sdk.onTokenRefresh
        .asyncMap(
          (token) async => await _canUsePush() ? _validToken(token) : null,
        )
        .where((token) => token != null)
        .cast<String>();
  }

  @override
  Stream<IncomingPushMessage> get onForegroundMessage => _foreground.stream;

  @override
  Stream<IncomingPushMessage> get onMessageOpenedApp => _opened.stream;

  @override
  Future<IncomingPushMessage?> getInitialMessage() async {
    if (!await _canUsePush()) return null;
    final tap = await _safely(
      () => _notificationMethods.invokeMethod<Object?>('getInitialTap'),
      null,
    );
    return isAvailable ? _decode(tap, PushMessageOrigin.coldStartTap) : null;
  }

  Future<void> _publish(
    Object? payload,
    PushMessageOrigin origin,
    StreamController<IncomingPushMessage> stream,
  ) async {
    final message = _decode(payload, origin);
    if (message == null || !await _canUsePush()) return;
    stream.add(message);
  }

  IncomingPushMessage? _decode(Object? payload, PushMessageOrigin origin) {
    if (payload is! Map || payload.length != _dataKeys.length) return null;
    final fields = <String, String>{};
    for (final key in _dataKeys) {
      final value = payload[key];
      if (value is! String ||
          value.length > 128 ||
          value.isEmpty ||
          value.trim() != value) {
        return null;
      }
      fields[key] = value;
    }
    if (!_uuid.hasMatch(fields['binding_id']!) ||
        !_uuid.hasMatch(fields['event_id']!) ||
        !_uuid.hasMatch(fields['order_id']!)) {
      return null;
    }
    final type = KcPushEventType.tryParse(fields['event_type']!);
    final role = KcPushRecipientRole.tryParse(fields['recipient_role']!);
    final encodedExpiry = fields['expires_at']!;
    final wholeSeconds = _utcStamp.firstMatch(encodedExpiry)?.group(1);
    final expiresAt = DateTime.tryParse(encodedExpiry);
    if (type == null ||
        type.wireValue != fields['event_type'] ||
        role != type.expectedRecipientRole ||
        role?.wireValue != fields['recipient_role'] ||
        wholeSeconds == null ||
        expiresAt == null ||
        !expiresAt.toIso8601String().startsWith(wholeSeconds) ||
        !expiresAt.isAfter(DateTime.now().toUtc())) {
      return null;
    }
    return IncomingPushMessage.fromDataMap(fields, origin: origin);
  }

  static String? _validToken(String? value) {
    final token = value?.trim();
    return token != null && token.length >= 16 && token.length <= 512
        ? token
        : null;
  }

  Future<T> _safely<T>(
    Future<T> Function() action,
    T fallback, {
    Duration timeout = _operationTimeout,
  }) async {
    try {
      return await action().timeout(timeout);
    } catch (_) {
      // A platform or SDK failure leaves push unavailable for this operation.
      return fallback;
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await _foregroundSubscription?.cancel();
    await _tapSubscription?.cancel();
    await _foreground.close();
    await _opened.close();
  }
}

final pushMessagingClientProvider = Provider<PushMessagingClient>((ref) {
  const enabled = bool.fromEnvironment('KC_FCM_ENABLED');
  final client =
      enabled && !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? FlutterFirePushMessagingClient()
      : const SafeFallbackPushMessagingClient();
  ref.onDispose(() {
    unawaited(client.dispose());
  });
  return client;
});
