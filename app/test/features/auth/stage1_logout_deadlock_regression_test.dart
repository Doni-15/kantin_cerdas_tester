import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/app/kantin_cerdas_app.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/features/auth/data/auth_platform.dart';
import 'package:kantin_cerdas/features/notifications/application/realtime_order_sync_controller.dart';
import 'package:kantin_cerdas/core/storage/kc_session_storage.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_shell_page.dart';
import 'package:kantin_cerdas/features/ai/application/ai_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';
import 'package:kantin_cerdas/features/auth/presentation/pages/forgot_password_page.dart';
import 'package:kantin_cerdas/features/auth/presentation/pages/login_page.dart';
import 'package:kantin_cerdas/features/customer/application/customer_controllers.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/customer_shell_page.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/push_messaging_client.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/realtime_sse_client.dart';
import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';
import 'package:kantin_cerdas/features/notifications/data/repositories/notifications_repository.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_shell_page.dart';

// -----------------------------------------------------------------------------
// Fakes & Fixtures
// -----------------------------------------------------------------------------

AuthSessionDto _makeSession({
  required String userId,
  required KcAccountRole role,
  String token = 'token-1',
  String refreshToken = 'refresh-1',
}) {
  return AuthSessionDto(
    accessToken: token,
    refreshToken: refreshToken,
    expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
    account: AuthAccountDto(
      id: userId,
      email: '$userId@kampus.ac.id',
      displayName: 'Nama $userId',
      role: role,
      hasPhoto: false,
      canManageCredentials: true,
      profileComplete: true,
    ),
  );
}

Map<String, Object?> _sessionJson(AuthSessionDto s) => <String, Object?>{
  'access_token': s.accessToken,
  'refresh_token': s.refreshToken,
  'expires_at': s.expiresAt.toUtc().toIso8601String(),
  'account': <String, Object?>{
    'id': s.account.id,
    'email': s.account.email,
    'display_name': s.account.displayName,
    'role': s.account.role.name,
    'has_photo': s.account.hasPhoto,
    'can_manage_credentials': s.account.canManageCredentials,
    'profile_complete': s.account.profileComplete,
  },
};

KcHttpResponse _okJson(Object? data, {int statusCode = 200}) => KcHttpResponse(
  statusCode: statusCode,
  headers: const {'content-type': 'application/json'},
  bodyBytes: Uint8List.fromList(
    utf8.encode(jsonEncode({'success': true, 'data': data})),
  ),
);

KcHttpResponse _errJson(int status, String code, String msg) => KcHttpResponse(
  statusCode: status,
  headers: const {'content-type': 'application/json'},
  bodyBytes: Uint8List.fromList(
    utf8.encode(
      jsonEncode({
        'success': false,
        'error': {'code': code, 'message': msg},
      }),
    ),
  ),
);

class _ScriptedHttpTransport implements KcHttpTransport {
  _ScriptedHttpTransport(this.handler);

  final Future<KcHttpResponse> Function(
    String method,
    Uri uri,
    Map<String, String> headers,
    Uint8List? body,
  )
  handler;

  @override
  Future<KcHttpResponse> send({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    Uint8List? body,
    required Duration timeout,
  }) => handler(method, uri, headers, body);

  @override
  void close() {}
}

class _NoopNotificationsRepository implements NotificationsRepository {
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
    String? bindingId,
  }) async {
    return PushDeviceRevocationDto(
      deviceId: deviceId,
      revoked: true,
      topicsRotated: true,
    );
  }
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

class _FaultySecureStorage extends FlutterSecureStorage {
  _FaultySecureStorage() : super();

  final Map<String, String> backing = <String, String>{};
  bool failDelete = false;
  bool failAllWrites = false;
  Completer<void>? nextSessionWrite;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    return backing[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (key == MethodChannelKcSessionStorage.storageKey &&
        nextSessionWrite != null) {
      final gate = nextSessionWrite!;
      nextSessionWrite = null;
      await gate.future;
    }
    if (failAllWrites) {
      throw PlatformException(code: 'KEYSTORE_WRITE_FAIL');
    }
    if (value == null) {
      backing.remove(key);
    } else {
      backing[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (failDelete) {
      throw PlatformException(code: 'KEYSTORE_DELETE_FAIL');
    }
    backing.remove(key);
  }
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  // ===========================================================================
  // 1. B2 — Secure Storage Failure & Crash-Mid-Logout Protection
  // ===========================================================================
  group('B2 — Secure Storage Failure & Tombstone Recovery', () {
    test(
      'write Keystore terlambat tetap di belakang tombstone, logout dan login B berurutan',
      () async {
        final plugin = _FaultySecureStorage();
        final storage = MethodChannelKcSessionStorage(storage: plugin);
        final gate = Completer<void>();
        plugin.nextSessionWrite = gate;
        final a = _makeSession(
          userId: 'A',
          role: KcAccountRole.customer,
        ).toStoredSession();
        final b = _makeSession(
          userId: 'B',
          role: KcAccountRole.customer,
          token: 'B',
        ).toStoredSession();
        final timedOut = expectLater(
          storage.write(a),
          throwsA(isA<TimeoutException>()),
        );
        await Future<void>.delayed(Duration.zero);
        expect(
          plugin.backing[MethodChannelKcSessionStorage.logoutTombstoneKey],
          '1',
        );
        await timedOut;
        final clear = storage.clearSafely();
        final writeB = storage.write(b);
        gate.complete();
        await clear;
        await writeB;
        expect(
          (await MethodChannelKcSessionStorage(
            storage: plugin,
          ).read())?.accessToken,
          'B',
        );
      },
    );

    test(
      'kegagalan browser lama tidak dapat menghapus PKCE login berikutnya',
      () async {
        final firstBrowser = Completer<bool>();
        final firstOpened = Completer<void>();
        final first = AuthPlatform(
          openBrowser: (_) {
            firstOpened.complete();
            return firstBrowser.future;
          },
        );
        late Uri callback;
        final second = AuthPlatform(
          openBrowser: (url) async {
            callback = Uri.parse(url.queryParameters['redirect_to']!);
            return true;
          },
        );
        final origin = Uri.parse('https://auth.example.test');
        final rejected = expectLater(
          first.launchGoogle(origin),
          throwsStateError,
        );
        await firstOpened.future;
        await first.clearPendingGooglePkce();
        await second.launchGoogle(origin);
        firstBrowser.complete(false);
        await rejected;
        callback = callback.replace(
          queryParameters: {...callback.queryParameters, 'code': 'second'},
        );
        final attempts = await Future.wait([
          second.consumeGoogleCallback(callback),
          second.consumeGoogleCallback(callback),
        ]);
        expect(attempts.map((a) => a?.code), ['second', null]);
      },
    );

    test(
      'gagal delete Keystore memblokir sesi lokal, menimpa sentinel + tombstone, dan cold restart tidak memulihkan sesi',
      () async {
        final fakePlugin = _FaultySecureStorage();
        final storage1 = MethodChannelKcSessionStorage(storage: fakePlugin);
        await storage1.write(
          KcStoredSession(
            accessToken: 'tok-secret',
            refreshToken: 'ref-secret',
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
          ),
        );
        expect(await storage1.read(), isNotNull);

        fakePlugin.failDelete = true;
        final result = await storage1.clearSafely();

        expect(result.clearedPersistedStorage, isFalse);
        expect(result.pendingCleanupRecorded, isTrue);
        expect(result.errorMessage, isNotNull);
        expect(await storage1.read(), isNull);

        // Cold restart: instance baru melihat tombstone/sentinel dan menolak pemulihan.
        fakePlugin.failDelete = false;
        final storageAfterRestart = MethodChannelKcSessionStorage(
          storage: fakePlugin,
        );
        expect(await storageAfterRestart.read(), isNull);
        expect(
          fakePlugin.backing[MethodChannelKcSessionStorage.storageKey],
          isNull,
        );
        expect(
          fakePlugin.backing[MethodChannelKcSessionStorage.logoutTombstoneKey],
          isNull,
        );
      },
    );

    test(
      'crash/kill di tengah logout setelah markLogoutPending tidak memulihkan sesi lama saat cold restart',
      () async {
        final fakePlugin = _FaultySecureStorage();
        final storageBeforeKill = MethodChannelKcSessionStorage(
          storage: fakePlugin,
        );
        await storageBeforeKill.write(
          KcStoredSession(
            accessToken: 'tok-before-kill',
            refreshToken: 'ref-before-kill',
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
          ),
        );

        final marked = await storageBeforeKill.markLogoutPending();
        expect(marked, isTrue);
        expect(
          fakePlugin.backing[MethodChannelKcSessionStorage.storageKey],
          isNotNull,
        );

        final storageAfterRestart = MethodChannelKcSessionStorage(
          storage: fakePlugin,
        );
        expect(await storageAfterRestart.read(), isNull);
        expect(
          fakePlugin.backing[MethodChannelKcSessionStorage.storageKey],
          isNull,
        );
      },
    );

    test(
      'total failure Keystore (delete & write gagal) tidak ditelan dan AuthController menampilkan error eksplisit',
      () async {
        final fakePlugin = _FaultySecureStorage();
        final storage = MethodChannelKcSessionStorage(storage: fakePlugin);
        final session = _makeSession(
          userId: 'u-store-fail',
          role: KcAccountRole.customer,
          token: 'tok-store',
        );
        final transport = _ScriptedHttpTransport((
          method,
          uri,
          headers,
          _,
        ) async {
          if (uri.path == '/v1/auth/login') {
            return _okJson(_sessionJson(session));
          }
          if (uri.path == '/v1/auth/logout') {
            return _okJson(null);
          }
          return _errJson(404, 'NOT_FOUND', 'not found');
        });

        final container = ProviderContainer(
          overrides: [
            kcHttpTransportProvider.overrideWithValue(transport),
            kcSessionStorageProvider.overrideWithValue(storage),
          ],
        );
        addTearDown(container.dispose);

        final auth = container.read(authControllerProvider.notifier);
        await auth.login(email: 'u@kampus.ac.id', password: 'Password123!');
        expect(container.read(authControllerProvider).isAuthenticated, isTrue);

        fakePlugin.failDelete = true;
        fakePlugin.failAllWrites = true;
        final logoutResult = await auth.logout();

        expect(logoutResult.localSessionTerminated, isTrue);
        expect(logoutResult.clearResult.clearedPersistedStorage, isFalse);
        expect(logoutResult.clearResult.pendingCleanupRecorded, isFalse);
        expect(container.read(authControllerProvider).isAuthenticated, isFalse);
        expect(
          container.read(authControllerProvider).errorMessage,
          contains('penyimpanan aman gagal dibersihkan'),
        );
        expect(await storage.read(), isNull);
      },
    );
  });

  // ===========================================================================
  // 2. B6 — Runtime Single-Flight Access-Token Refresh
  // ===========================================================================
  group('B6 — Single-Flight Runtime Refresh', () {
    test(
      '3 GET paralel menerima 401 -> hanya 1 POST /auth/refresh (0 storm) & GET diulang 1x sukses; POST mutasi tidak diulang otomatis',
      () async {
        var refreshCount = 0;
        var stallsCount = 0;
        var postMutationCount = 0;
        final initialSession = _makeSession(
          userId: 'u-ref',
          role: KcAccountRole.customer,
          token: 'expired-tok',
          refreshToken: 'ref-1',
        );
        final refreshedSession = _makeSession(
          userId: 'u-ref',
          role: KcAccountRole.customer,
          token: 'fresh-tok',
          refreshToken: 'ref-2',
        );

        final transport = _ScriptedHttpTransport((
          method,
          uri,
          headers,
          _,
        ) async {
          final auth = headers['authorization'];
          if (uri.path == '/v1/auth/login') {
            return _okJson(_sessionJson(initialSession));
          }
          if (uri.path == '/v1/auth/refresh') {
            refreshCount++;
            await Future<void>.delayed(const Duration(milliseconds: 30));
            return _okJson(_sessionJson(refreshedSession));
          }
          if (uri.path == '/v1/catalog/stalls' && method == 'GET') {
            stallsCount++;
            if (auth == 'Bearer expired-tok') {
              return _errJson(401, 'INVALID_SESSION', 'expired');
            }
            return _okJson({'items': <Object?>[], 'total': 0});
          }
          if (uri.path == '/v1/customer/cart/items' && method == 'POST') {
            postMutationCount++;
            return _errJson(401, 'INVALID_SESSION', 'expired');
          }
          return _errJson(404, 'NOT_FOUND', 'not found');
        });

        final storage = InMemoryKcSessionStorage();
        final container = ProviderContainer(
          overrides: [
            kcHttpTransportProvider.overrideWithValue(transport),
            kcSessionStorageProvider.overrideWithValue(storage),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(authControllerProvider.notifier)
            .login(email: 'u-ref@kampus.ac.id', password: 'Password123!');

        final client = container.read(kcHttpClientProvider);
        final results = await Future.wait([
          client.getJson('/catalog/stalls', bearerToken: 'expired-tok'),
          client.getJson('/catalog/stalls', bearerToken: 'expired-tok'),
          client.getJson('/catalog/stalls', bearerToken: 'expired-tok'),
        ]);

        expect(results, hasLength(3));
        expect(refreshCount, 1);
        expect(stallsCount, 6);
        expect(
          container.read(authControllerProvider).session?.accessToken,
          'fresh-tok',
        );

        // Mutasi POST 401 TIDAK diulang otomatis (exact 1 call).
        await expectLater(
          client.postJson(
            '/customer/cart/items',
            bearerToken: 'fresh-tok',
            body: const {'menu_item_id': 'm1', 'quantity': 1},
          ),
          throwsA(
            isA<KcApiException>().having(
              (e) => e.code,
              'code',
              'AUTH_RETRY_REQUIRED',
            ),
          ),
        );
        expect(refreshCount, 2);
        expect(postMutationCount, 1);
      },
    );

    for (final rejectRefresh in [true, false]) {
      test(
        'GET /auth/me: sesi berakhir saat ${rejectRefresh ? "refresh ditolak" : "token baru ditolak"}',
        () async {
          final session = _makeSession(
            userId: 'expired',
            role: KcAccountRole.customer,
          );
          final paths = <String>[];
          final transport = _ScriptedHttpTransport((
            method,
            uri,
            headers,
            _,
          ) async {
            paths.add(uri.path);
            if (uri.path == '/v1/auth/login') {
              return _okJson(_sessionJson(session));
            }
            if (!rejectRefresh && uri.path == '/v1/auth/refresh') {
              return _okJson({
                ..._sessionJson(session),
                'access_token': 'fresh',
              });
            }
            return _errJson(401, 'INVALID_SESSION', 'expired');
          });
          final storage = InMemoryKcSessionStorage();
          final container = ProviderContainer(
            overrides: [
              kcHttpTransportProvider.overrideWithValue(transport),
              kcSessionStorageProvider.overrideWithValue(storage),
            ],
          );
          addTearDown(container.dispose);
          await container
              .read(authControllerProvider.notifier)
              .login(email: session.account.email, password: 'Password123!');
          await expectLater(
            container
                .read(kcHttpClientProvider)
                .getJson('/auth/me', bearerToken: session.accessToken),
            throwsA(
              isA<KcApiException>().having(
                (e) => e.code,
                'code',
                'INVALID_SESSION',
              ),
            ),
          );
          expect(paths, [
            '/v1/auth/login',
            '/v1/auth/me',
            '/v1/auth/refresh',
            if (!rejectRefresh) '/v1/auth/me',
          ]);
          expect(await storage.read(), isNull);
          expect(
            container.read(authControllerProvider).errorMessage,
            contains('Sesi kamu telah berakhir'),
          );
        },
      );
    }

    test(
      'refresh yang selesai terlambat setelah logout dibuang & network error saat refresh tidak melogout user',
      () async {
        final refreshGate = Completer<KcHttpResponse>();
        var failNetwork = true;
        final initialSession = _makeSession(
          userId: 'u-late',
          role: KcAccountRole.customer,
          token: 'tok-old',
          refreshToken: 'ref-old',
        );
        final refreshedSession = _makeSession(
          userId: 'u-late',
          role: KcAccountRole.customer,
          token: 'tok-late',
          refreshToken: 'ref-late',
        );

        final transport = _ScriptedHttpTransport((
          method,
          uri,
          headers,
          _,
        ) async {
          if (uri.path == '/v1/auth/login') {
            return _okJson(_sessionJson(initialSession));
          }
          if (uri.path == '/v1/auth/logout') {
            return _okJson(null);
          }
          if (uri.path == '/v1/auth/refresh') {
            if (failNetwork) {
              throw KcApiException.network();
            }
            return refreshGate.future;
          }
          return _errJson(404, 'NOT_FOUND', 'not found');
        });

        final storage = InMemoryKcSessionStorage();
        final container = ProviderContainer(
          overrides: [
            kcHttpTransportProvider.overrideWithValue(transport),
            kcSessionStorageProvider.overrideWithValue(storage),
          ],
        );
        addTearDown(container.dispose);

        final auth = container.read(authControllerProvider.notifier);
        await auth.login(
          email: 'u-late@kampus.ac.id',
          password: 'Password123!',
        );

        await expectLater(
          auth.refreshSessionIfNeeded(failedBearerToken: 'tok-old'),
          throwsA(
            isA<KcApiException>().having(
              (e) => e.code,
              'code',
              'NETWORK_ERROR',
            ),
          ),
        );
        expect(container.read(authControllerProvider).isAuthenticated, isTrue);

        failNetwork = false;
        final refreshFuture = auth.refreshSessionIfNeeded(
          failedBearerToken: 'tok-old',
        );
        await Future<void>.delayed(Duration.zero);

        await auth.logout();
        refreshGate.complete(_okJson(_sessionJson(refreshedSession)));
        final lateRes = await refreshFuture;

        expect(lateRes, isNull);
        expect(container.read(authControllerProvider).isAuthenticated, isFalse);
        expect(await storage.read(), isNull);
      },
    );

    test(
      'foto akun A selesai setelah logout dan login B tidak memulihkan A',
      () async {
        final photo = Completer<KcHttpResponse>();
        final requested = Completer<void>();
        final a = _makeSession(
          userId: 'A',
          role: KcAccountRole.customer,
          token: 'a',
        );
        final b = _makeSession(
          userId: 'B',
          role: KcAccountRole.customer,
          token: 'b',
        );
        var loginCalls = 0;
        final transport = _ScriptedHttpTransport((
          method,
          uri,
          headers,
          body,
        ) async {
          if (uri.path == '/v1/auth/login') {
            loginCalls++;
            if (loginCalls == 2) return _okJson(_sessionJson(b));
            final json = _sessionJson(a);
            json['account'] = {
              ...json['account'] as Map,
              'has_photo': true,
              'profile_complete': false,
            };
            return _okJson(json);
          }
          if (uri.path == '/v1/auth/profile/photo') {
            requested.complete();
            return photo.future;
          }
          return _errJson(404, 'NOT_FOUND', '');
        });
        final storage = InMemoryKcSessionStorage();
        final container = ProviderContainer(
          overrides: [
            kcHttpTransportProvider.overrideWithValue(transport),
            kcSessionStorageProvider.overrideWithValue(storage),
          ],
        );
        addTearDown(container.dispose);
        final auth = container.read(authControllerProvider.notifier);
        final first = auth.login(
          email: a.account.email,
          password: 'Password123!',
        );
        await requested.future;
        await auth.forceSessionExpired();
        await auth.login(email: b.account.email, password: 'Password123!');
        photo.complete(_okJson(null, statusCode: 204));
        await first;
        expect(loginCalls, 2);
        expect(container.read(authControllerProvider).account?.id, 'B');
        expect((await storage.read())?.accessToken, 'b');
      },
    );

    test(
      'logout offline + logout saat _mutationInFlight tetap menyelesaikan terminasi lokal & melaporkan remote revocation jujur',
      () async {
        var logoutCalls = 0;
        final editGate = Completer<KcHttpResponse>();
        final session = _makeSession(
          userId: 'u-offline',
          role: KcAccountRole.customer,
          token: 'tok-off',
        );

        final transport = _ScriptedHttpTransport((
          method,
          uri,
          headers,
          _,
        ) async {
          if (uri.path == '/v1/auth/login') {
            return _okJson(_sessionJson(session));
          }
          if (uri.path == '/v1/auth/profile') {
            return editGate.future;
          }
          if (uri.path == '/v1/auth/logout') {
            logoutCalls++;
            throw KcApiException.network();
          }
          return _errJson(404, 'NOT_FOUND', 'not found');
        });

        final storage = InMemoryKcSessionStorage();
        final container = ProviderContainer(
          overrides: [
            kcHttpTransportProvider.overrideWithValue(transport),
            kcSessionStorageProvider.overrideWithValue(storage),
          ],
        );
        addTearDown(container.dispose);

        final auth = container.read(authControllerProvider.notifier);
        await auth.login(
          email: 'u-offline@kampus.ac.id',
          password: 'Password123!',
        );

        final editFuture = auth.saveEditedProfile('Nama Baru');
        await Future<void>.delayed(Duration.zero);

        final logout = auth.logout();
        final expired = auth.forceSessionExpired();
        final results = await Future.wait([logout, auth.logout()]);
        await expired;
        expect(logoutCalls, 1);
        expect(results[0].localSessionTerminated, isTrue);
        expect(results[0].remoteRevocationConfirmed, isFalse);
        expect(
          results[0].statusMessage,
          contains('Pencabutan sesi pada server belum dapat dipastikan'),
        );
        expect(container.read(authControllerProvider).isAuthenticated, isFalse);
        expect(await storage.read(), isNull);

        await auth.login(
          email: session.account.email,
          password: 'Password123!',
        );
        expect(container.read(authControllerProvider).isAuthenticated, isTrue);
        editGate.complete(_okJson(_sessionJson(session)['account']));
        await editFuture;
        expect(container.read(authControllerProvider).isAuthenticated, isTrue);
      },
    );
  });

  // ===========================================================================
  // 3. B1 + B4 + K7 — End-to-End Widget Regression: Customer, Owner, Admin
  // ===========================================================================
  group('B1/B4/K7 — End-to-End Logout, Isolasi Akun & Password Reset', () {
    testWidgets(
      'Customer logout end-to-end: memanggil POST /auth/logout, redirect /login, blokir route privat, isolasi Akun A -> Akun B & tolak late response',
      (tester) async {
        var logoutCalls = 0;
        final accountA = _makeSession(
          userId: 'cust-A',
          role: KcAccountRole.customer,
          token: 'tok-A',
        );
        final accountB = _makeSession(
          userId: 'cust-B',
          role: KcAccountRole.customer,
          token: 'tok-B',
        );
        final lateStallsGate = Completer<KcHttpResponse>();
        var stallsReqCount = 0;
        final logins = <String>[];

        final transport = _ScriptedHttpTransport((
          method,
          uri,
          headers,
          body,
        ) async {
          final auth = headers['authorization'];
          if (uri.path == '/v1/auth/login') {
            final email = jsonDecode(utf8.decode(body!))['email'] as String;
            logins.add(email);
            return _okJson(
              _sessionJson(
                email == accountB.account.email ? accountB : accountA,
              ),
            );
          }
          if (uri.path == '/v1/auth/refresh') {
            return _okJson(
              _sessionJson(
                _makeSession(
                  userId: accountB.account.id,
                  role: KcAccountRole.admin,
                  token: 'admin-token',
                ),
              ),
            );
          }
          if (uri.path == '/v1/auth/logout') {
            logoutCalls++;
            return _okJson(null);
          }
          if (uri.path == '/v1/catalog/stalls') {
            stallsReqCount++;
            if (auth == 'Bearer tok-A' && stallsReqCount == 1) {
              return _okJson({
                'items': [
                  {
                    'id': 'stall-A',
                    'name': 'Kantin Rahasia A',
                    'campus': 'USU',
                    'block': 'A',
                    'is_open': true,
                    'has_photo': false,
                    'estimated_wait_minutes': 5,
                  },
                ],
                'total': 1,
              });
            }
            if (auth == 'Bearer tok-A') {
              return lateStallsGate.future;
            }
            expect(auth, 'Bearer tok-B');
            return _okJson({
              'items': [
                {
                  'id': 'stall-B',
                  'name': 'Kantin B',
                  'campus': 'USU',
                  'block': 'B',
                  'is_open': true,
                  'has_photo': false,
                  'estimated_wait_minutes': 5,
                },
              ],
              'total': 1,
            });
          }
          if (uri.path == '/v1/customer/cart') {
            return _okJson({
              'draft_version': 1,
              'items': <Object?>[],
              'subtotal': 0,
              'item_count': 0,
              'can_checkout': false,
              'has_price_changes': false,
            });
          }
          if (uri.path == '/v1/customer/owner-application') {
            return _okJson({
              'active_order_indicator': {'has_active_orders': false},
              'latest_application': null,
            });
          }
          if (uri.path == '/v1/ai/chat') {
            return _okJson({
              'status': 'catalog_fallback',
              'reply': 'Pesan Rahasia Akun A',
              'recommendations': <Object?>[],
              'is_general_culinary': false,
              'is_verified_catalog_data': true,
              'has_uncertainty_notice': false,
              'fallback_used': true,
              'provider_enabled': false,
            });
          }
          return _okJson(<String, Object?>{});
        });

        final sse = _ControlledSseClient();
        final storage = InMemoryKcSessionStorage();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              kcHttpTransportProvider.overrideWithValue(transport),
              kcSessionStorageProvider.overrideWithValue(storage),
              kcSseClientProvider.overrideWithValue(sse),
              notificationsRepositoryProvider.overrideWithValue(
                _NoopNotificationsRepository(),
              ),
              pushMessagingClientProvider.overrideWithValue(
                const SafeFallbackPushMessagingClient(),
              ),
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
            .login(email: 'cust-A@kampus.ac.id', password: 'Password123!');
        await tester.pumpAndSettle();
        expect(find.byType(CustomerShellPage), findsOneWidget);
        expect(
          container.read(customerHomeControllerProvider).stalls.first.name,
          'Kantin Rahasia A',
        );

        await container
            .read(aiAssistantControllerProvider.notifier)
            .sendMessage('Halo rahasia A');
        expect(
          container.read(aiAssistantControllerProvider).messages,
          hasLength(2),
        );

        final lateLoadFuture = container
            .read(customerHomeControllerProvider.notifier)
            .loadStalls(bearerToken: 'tok-A');

        await tester.tap(find.text('Profil'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Keluar'));
        await tester.tap(find.text('Keluar'));
        await tester.pumpAndSettle();
        expect(find.text('Keluar dari akun?'), findsOneWidget);
        await tester.tap(find.text('Keluar').last);
        await tester.pumpAndSettle();

        expect(logoutCalls, 1);
        expect(find.byType(LoginPage), findsOneWidget);
        expect(container.read(authControllerProvider).isAuthenticated, isFalse);
        expect(await storage.read(), isNull);

        // Proteksi route privat pasca-logout.
        final router = container.read(kcAppRouterProvider);
        router.go('/customer');
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/login');

        // Isolasi state domain pasca-logout.
        expect(container.read(customerHomeControllerProvider).stalls, isEmpty);
        expect(container.read(aiAssistantControllerProvider).messages, isEmpty);

        await tester.enterText(
          find.byType(TextField).first,
          accountB.account.email,
        );
        await tester.enterText(find.byType(TextField).last, 'Password123!');
        await tester.ensureVisible(find.text('Masuk').last);
        await tester.tap(find.text('Masuk').last);
        await tester.pumpAndSettle();
        expect(logins, [accountA.account.email, accountB.account.email]);
        expect(find.text('Kantin B'), findsOneWidget);
        expect(stallsReqCount, 3);

        // Late response Akun A setelah logout wajib dibuang oleh KcSessionEpoch.
        lateStallsGate.complete(
          _okJson({
            'items': [
              {
                'id': 'stall-LEAK',
                'name': 'LEAK DARI AKUN A',
                'campus': 'USU',
                'block': 'Z',
                'is_open': true,
                'has_photo': false,
                'estimated_wait_minutes': 1,
              },
            ],
            'total': 1,
          }),
        );
        await lateLoadFuture;
        await tester.pump();
        expect(find.text('Kantin B'), findsOneWidget);
        expect(find.text('LEAK DARI AKUN A'), findsNothing);
        expect(
          container.read(customerHomeControllerProvider).stalls.single.name,
          'Kantin B',
        );
        expect((await storage.read())?.accessToken, 'tok-B');
        expect(container.read(aiAssistantControllerProvider).messages, isEmpty);
        final oldStream = sse.current!;
        await container
            .read(authControllerProvider.notifier)
            .refreshSessionIfNeeded();
        await tester.pumpAndSettle();
        expect(find.byType(AdminShellPage), findsOneWidget);
        expect(oldStream.hasListener, isFalse);
        expect(sse.connectCount, 2);
        expect(
          container.read(realtimeOrderSyncControllerProvider).activeUserId,
          isNull,
        );
        expect(container.read(customerHomeControllerProvider).stalls, isEmpty);
      },
    );

    testWidgets(
      'Owner & Admin logout melalui AccountPage + K7 Atur Ulang Password mengakhiri sesi penuh',
      (tester) async {
        for (final role in [KcAccountRole.owner, KcAccountRole.admin]) {
          final resetGate = Completer<void>();
          var logoutCalls = 0;
          final session = _makeSession(
            userId: 'user-${role.name}',
            role: role,
            token: 'tok-${role.name}',
          );

          final transport = _ScriptedHttpTransport((
            method,
            uri,
            headers,
            _,
          ) async {
            if (uri.path == '/v1/auth/login') {
              return _okJson(_sessionJson(session));
            }
            if (uri.path == '/v1/auth/logout') {
              logoutCalls++;
              if (role == KcAccountRole.admin && logoutCalls == 1) {
                await resetGate.future;
              }
              return _okJson(null);
            }
            if (uri.path == '/v1/owner/dashboard') {
              return _okJson({
                'stall': null,
                'schedules': <Object?>[],
                'publish_eligibility': {
                  'can_publish': false,
                  'missing_requirements': <Object?>[],
                },
                'active_counts': {
                  'waiting_confirmation': 0,
                  'processing': 0,
                  'ready_for_pickup': 0,
                },
                'attention_orders': <Object?>[],
              });
            }
            if (uri.path == '/v1/admin/dashboard') {
              return _okJson({
                'pending_owner_applications': 0,
                'active_users': 1,
                'inactive_users': 0,
                'total_stalls': 0,
                'published_stalls': 0,
                'recent_pending_applications': <Object?>[],
              });
            }
            if (uri.path == '/v1/catalog/stalls') {
              return _okJson({'items': <Object?>[], 'total': 0});
            }
            return _okJson(<String, Object?>{});
          });

          final storage = InMemoryKcSessionStorage();
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                kcHttpTransportProvider.overrideWithValue(transport),
                kcSessionStorageProvider.overrideWithValue(storage),
                kcSseClientProvider.overrideWithValue(_ControlledSseClient()),
                notificationsRepositoryProvider.overrideWithValue(
                  _NoopNotificationsRepository(),
                ),
                pushMessagingClientProvider.overrideWithValue(
                  const SafeFallbackPushMessagingClient(),
                ),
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
              .login(
                email: '${role.name}@kampus.ac.id',
                password: 'Password123!',
              );
          await tester.pumpAndSettle();

          if (role == KcAccountRole.owner) {
            expect(find.byType(OwnerShellPage), findsOneWidget);
            await tester.tap(find.byTooltip('Akun Owner'));
            await tester.pumpAndSettle();
          } else {
            expect(find.byType(AdminShellPage), findsOneWidget);
            await tester.tap(find.byTooltip('Akun Admin'));
            await tester.pumpAndSettle();

            // K7: Atur Ulang Password mengakhiri sesi penuh -> ForgotPasswordPage.
            await tester.ensureVisible(find.text('Atur Ulang Password'));
            await tester.tap(find.text('Atur Ulang Password'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Batal'));
            await tester.pumpAndSettle();
            expect(logoutCalls, 0);
            await tester.tap(find.text('Atur Ulang Password'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Keluar dan lanjutkan'));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            expect(container.read(authControllerProvider).isLoggingOut, isTrue);
            expect(find.text('Keluar...'), findsWidgets);
            await tester.binding.handlePopRoute();
            await tester.pump();
            expect(find.text('Akun Admin'), findsWidgets);
            expect(logoutCalls, 1);
            resetGate.complete();
            await tester.pumpAndSettle();
            expect(find.byType(ForgotPasswordPage), findsOneWidget);
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            expect(find.byType(LoginPage), findsOneWidget);
            expect(
              container.read(authControllerProvider).isAuthenticated,
              isFalse,
            );
            expect(await storage.read(), isNull);
            expect(logoutCalls, 1);

            await container
                .read(authControllerProvider.notifier)
                .login(
                  email: '${role.name}@kampus.ac.id',
                  password: 'Password123!',
                );
            await tester.pumpAndSettle();
            await tester.tap(find.byTooltip('Akun Admin'));
            await tester.pumpAndSettle();
          }

          await tester.ensureVisible(find.text('Keluar'));
          await tester.tap(find.text('Keluar'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Keluar').last);
          await tester.pumpAndSettle();

          expect(find.byType(LoginPage), findsOneWidget);
          expect(
            container.read(authControllerProvider).isAuthenticated,
            isFalse,
          );
          expect(await storage.read(), isNull);
          expect(logoutCalls, role == KcAccountRole.admin ? 2 : 1);
        }
      },
    );
  });
}
