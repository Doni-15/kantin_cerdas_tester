import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/app/app_bootstrap_controller.dart';
import 'package:kantin_cerdas/app/app_loading_screen.dart';
import 'package:kantin_cerdas/app/kantin_cerdas_app.dart';
import 'package:kantin_cerdas/core/cache/kc_account_media_cache.dart';
import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/core/storage/kc_session_storage.dart';
import 'package:kantin_cerdas/features/admin/application/admin_controllers.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_shell_page.dart';
import 'package:kantin_cerdas/features/ai/application/ai_controller.dart';
import 'package:kantin_cerdas/features/ai/application/ai_state.dart';
import 'package:kantin_cerdas/features/ai/data/storage/kc_ai_chat_storage.dart';
import 'package:kantin_cerdas/features/ai/presentation/pages/food_assistant_page.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_photo_providers.dart';
import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';
import 'package:kantin_cerdas/features/auth/presentation/pages/login_page.dart';
import 'package:kantin_cerdas/features/customer/data/repositories/customer_repository.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/customer_shell_page.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/push_messaging_client.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/realtime_sse_client.dart';
import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';
import 'package:kantin_cerdas/features/notifications/data/repositories/notifications_repository.dart';
import 'package:kantin_cerdas/features/owner/application/owner_controllers.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_shell_page.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

class _ScriptedTransport implements KcHttpTransport {
  _ScriptedTransport(this._handler);

  final Future<KcHttpResponse> Function(
    String method,
    Uri uri,
    Map<String, String> headers,
    Uint8List? body,
  )
  _handler;

  @override
  Future<KcHttpResponse> send({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    Uint8List? body,
    required Duration timeout,
  }) => _handler(method, uri, headers, body);

  @override
  void close() {}
}

class _IdleSseClient implements KcSseClient {
  final List<StreamController<RealtimeSseEvent>> _controllers = [];

  @override
  Stream<RealtimeSseEvent> connect({
    required String bearerToken,
    int afterSeq = 0,
  }) {
    final c = StreamController<RealtimeSseEvent>();
    _controllers.add(c);
    return c.stream;
  }

  @override
  void close() {
    for (final c in _controllers) {
      if (!c.isClosed) c.close();
    }
  }
}

class _NoopNotificationsRepo implements NotificationsRepository {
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
  }) async => PushDeviceRegistrationDto(
    id: 'reg-1',
    deviceId: deviceId,
    platform: platform,
    isActive: true,
    updatedAt: DateTime.utc(2026, 11, 28),
  );

  @override
  Future<PushDeviceRevocationDto> revokeDevice({
    required String bearerToken,
    required String deviceId,
    String? bindingId,
  }) async => PushDeviceRevocationDto(
    deviceId: deviceId,
    revoked: true,
    topicsRotated: true,
  );
}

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

Map<String, Object?> _accountJson({
  required String id,
  required KcAccountRole role,
  bool hasPhoto = false,
  bool profileComplete = true,
}) => <String, Object?>{
  'id': id,
  'email': '$id@kampus.ac.id',
  'display_name': 'Pengguna $id',
  'role': role.name,
  'has_photo': hasPhoto,
  'can_manage_credentials': true,
  'profile_complete': profileComplete,
};

Map<String, Object?> _sessionJson({
  required String id,
  required KcAccountRole role,
  required String token,
  bool hasPhoto = false,
}) => <String, Object?>{
  'access_token': token,
  'refresh_token': 'refresh-$token',
  'expires_at': DateTime.now()
      .toUtc()
      .add(const Duration(hours: 1))
      .toIso8601String(),
  'account': _accountJson(id: id, role: role, hasPhoto: hasPhoto),
};

// Minimal valid 1x1 PNG bytes for MemoryImage tests.
final Uint8List _samplePngA = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

final Uint8List _samplePngB = Uint8List.fromList(<int>[..._samplePngA, 0x00]);

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  // ===========================================================================
  // 1. In-Flight Request Deduplication (Temuan 01)
  // ===========================================================================
  group('Tahap 2 — In-Flight Request Deduplication', () {
    test(
      '2 pemanggilan paralel GET /v1/customer/orders?scope=active hanya mengirim 1 HTTP request',
      () async {
        var orderCalls = 0;
        final gate = Completer<KcHttpResponse>();

        final transport = _ScriptedTransport((method, uri, headers, _) async {
          if (method == 'GET' &&
              uri.path == '/v1/customer/orders' &&
              uri.queryParameters['scope'] == 'active') {
            orderCalls++;
            return gate.future;
          }
          return _errJson(404, 'NOT_FOUND', 'not found');
        });

        final container = ProviderContainer(
          overrides: [kcHttpTransportProvider.overrideWithValue(transport)],
        );
        addTearDown(container.dispose);

        container.read(kcSessionEpochProvider).beginSession('user-a');
        final repo = container.read(customerRepositoryProvider);

        // Dua panggilan hampir bersamaan (simulasi 1-9ms di produksi).
        final f1 = repo.listOrders(bearerToken: 'tok-a', scope: 'active');
        final f2 = repo.listOrders(bearerToken: 'tok-a', scope: 'active');

        await Future<void>.delayed(const Duration(milliseconds: 5));
        expect(orderCalls, 1);

        gate.complete(
          _okJson({
            'items': [
              {
                'id': 'ord-1',
                'order_number': 'KC-001',
                'stall_id': 'stall-1',
                'stall_name': 'Kantin Bu Sari',
                'status': 'diproses',
                'payment_status': 'belum_lunas',
                'total_amount': 15000,
                'item_count': 1,
                'item_summary': 'Nasi Goreng x1',
                'created_at': '2026-11-28T01:00:00Z',
              },
            ],
            'total': 1,
          }),
        );

        final results = await Future.wait([f1, f2]);
        expect(orderCalls, 1);
        expect(results[0].items.single.id, 'ord-1');
        expect(results[1].items.single.id, 'ord-1');
      },
    );
  });

  // ===========================================================================
  // 2. Per-Account Media Cache & AI Chat History Isolation (Temuan 01 & 03)
  // ===========================================================================
  group('Tahap 2 — Isolasi Cache Foto Profil & Riwayat Chat AI Per Akun', () {
    test(
      'foto profil di-cache per userId, tidak diunduh ulang saat refresh token, dan dibersihkan total saat logout -> login akun berbeda',
      () async {
        var photoCallsA = 0;
        var photoCallsB = 0;

        final transport = _ScriptedTransport((
          method,
          uri,
          headers,
          body,
        ) async {
          final auth = headers['authorization'];
          if (uri.path == '/v1/auth/login') {
            final email = jsonDecode(utf8.decode(body!))['email'] as String;
            if (email.startsWith('user-b')) {
              return _okJson(
                _sessionJson(
                  id: 'user-b',
                  role: KcAccountRole.customer,
                  token: 'tok-b',
                  hasPhoto: true,
                ),
              );
            }
            return _okJson(
              _sessionJson(
                id: 'user-a',
                role: KcAccountRole.customer,
                token: 'tok-a-1',
                hasPhoto: true,
              ),
            );
          }
          if (uri.path == '/v1/auth/refresh') {
            return _okJson(
              _sessionJson(
                id: 'user-a',
                role: KcAccountRole.customer,
                token: 'tok-a-2',
                hasPhoto: true,
              ),
            );
          }
          if (uri.path == '/v1/auth/logout') {
            return _okJson(null);
          }
          if (uri.path == '/v1/auth/profile/photo') {
            if (auth == 'Bearer tok-b') {
              photoCallsB++;
              return KcHttpResponse(
                statusCode: 200,
                headers: const {'content-type': 'image/png'},
                bodyBytes: _samplePngB,
              );
            }
            photoCallsA++;
            return KcHttpResponse(
              statusCode: 200,
              headers: const {'content-type': 'image/png'},
              bodyBytes: _samplePngA,
            );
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
          email: 'user-a@kampus.ac.id',
          password: 'Password123!',
        );

        // Unduh foto profil pertama kali untuk Akun A.
        final imgA1 = await container.read(savedProfilePhotoProvider.future);
        expect(imgA1, isA<MemoryImage>());
        expect((imgA1! as MemoryImage).bytes, _samplePngA);
        expect(photoCallsA, 1);
        expect(container.read(kcAccountMediaCacheProvider).entryCount, 1);

        // Token refresh TIDAK boleh mengunduh ulang foto profil Akun A.
        await auth.refreshSessionIfNeeded(failedBearerToken: 'tok-a-1');
        expect(
          container.read(authControllerProvider).session?.accessToken,
          'tok-a-2',
        );
        final imgA2 = await container.read(savedProfilePhotoProvider.future);
        expect((imgA2! as MemoryImage).bytes, _samplePngA);
        expect(photoCallsA, 1);

        // Logout -> cache media wajib kosong total.
        await auth.logout();
        expect(container.read(kcAccountMediaCacheProvider).entryCount, 0);
        expect(container.read(kcAccountMediaCacheProvider).totalBytes, 0);

        // Login Akun B -> foto milik Akun B terpisah total dari Akun A.
        await auth.login(
          email: 'user-b@kampus.ac.id',
          password: 'Password123!',
        );
        final imgB = await container.read(savedProfilePhotoProvider.future);
        expect(imgB, isA<MemoryImage>());
        expect((imgB! as MemoryImage).bytes, _samplePngB);
        expect(photoCallsB, 1);
        expect(photoCallsA, 1);
      },
    );

    testWidgets(
      'riwayat chat AI bertahan saat keluar & kembali ke FoodAssistantPage tanpa reload/resend, pulih di cold restart akun sama, dan terhapus/terisolasi saat logout -> login akun lain',
      (tester) async {
        var statusCalls = 0;
        var chatCalls = 0;
        final chatStorage = InMemoryKcAiChatStorage();
        final sessionStorage = InMemoryKcSessionStorage();

        final transport = _ScriptedTransport((
          method,
          uri,
          headers,
          body,
        ) async {
          if (uri.path == '/v1/auth/login') {
            final email = jsonDecode(utf8.decode(body!))['email'] as String;
            final id = email.startsWith('cust-b') ? 'cust-b' : 'cust-a';
            return _okJson(
              _sessionJson(
                id: id,
                role: KcAccountRole.customer,
                token: 'tok-$id',
              ),
            );
          }
          if (uri.path == '/v1/auth/logout') return _okJson(null);
          if (uri.path == '/v1/catalog/stalls') {
            return _okJson({'items': <Object?>[], 'total': 0});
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
          if (uri.path == '/v1/ai/status') {
            statusCalls++;
            return _okJson({
              'provider_enabled': false,
              'provider_ready': false,
              'model': 'gemini',
              'fallback_active': true,
              'reason_code': 'AI_PROVIDER_DISABLED',
              'reason_message': 'Mode Catalog Fallback aktif.',
              'quota': {
                'jakarta_date': '2026-11-28',
                'daily_limit': 10,
                'used_today': 2,
                'remaining_today': 8,
                'reset_schedule': '00:00 WIB (Asia/Jakarta)',
                'project_cap_configured': false,
                'project_quota_known': false,
              },
            });
          }
          if (uri.path == '/v1/ai/chat') {
            chatCalls++;
            return _okJson({
              'status': 'catalog_fallback',
              'reply': 'Rekomendasi khusus Akun A',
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

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              kcHttpTransportProvider.overrideWithValue(transport),
              kcSessionStorageProvider.overrideWithValue(sessionStorage),
              kcAiChatStorageProvider.overrideWithValue(chatStorage),
              kcSseClientProvider.overrideWithValue(_IdleSseClient()),
              notificationsRepositoryProvider.overrideWithValue(
                _NoopNotificationsRepo(),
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
            .login(email: 'cust-a@kampus.ac.id', password: 'Password123!');
        await tester.pumpAndSettle();

        // Buka Food Assistant -> kirim 1 pesan -> kembali ke Beranda -> buka lagi.
        await tester.tap(find.byIcon(Icons.smart_toy_rounded));
        await tester.pumpAndSettle();
        expect(find.byType(FoodAssistantPage), findsOneWidget);
        expect(statusCalls, 1);

        await tester.enterText(
          find.byType(TextField),
          'Cari makanan murah Akun A',
        );
        await tester.tap(find.byTooltip('Kirim pertanyaan'));
        await tester.pumpAndSettle();
        expect(chatCalls, 1);
        expect(find.text('Cari makanan murah Akun A'), findsOneWidget);
        expect(find.text('Rekomendasi khusus Akun A'), findsOneWidget);

        // Keluar dari FoodAssistantPage lalu masuk kembali.
        Navigator.of(tester.element(find.byType(FoodAssistantPage))).pop();
        await tester.pumpAndSettle();
        expect(find.byType(FoodAssistantPage), findsNothing);

        await tester.tap(find.byIcon(Icons.smart_toy_rounded));
        await tester.pumpAndSettle();
        expect(find.byType(FoodAssistantPage), findsOneWidget);
        // Percakapan tetap utuh, 0 resend chat, 0 reload /ai/status karena masih segar!
        expect(find.text('Cari makanan murah Akun A'), findsOneWidget);
        expect(find.text('Rekomendasi khusus Akun A'), findsOneWidget);
        expect(chatCalls, 1);
        expect(statusCalls, 1);

        // Simulasi cold restart akun A (storage masih berisi pesan, verifiedQuota tetap null).
        final restartContainer = ProviderContainer(
          overrides: [
            kcAiChatStorageProvider.overrideWithValue(chatStorage),
            kcHttpTransportProvider.overrideWithValue(transport),
          ],
        );
        addTearDown(restartContainer.dispose);
        await restartContainer
            .read(aiAssistantControllerProvider.notifier)
            .restoreHistoryForAccount('cust-a');
        final restoredAi = restartContainer.read(aiAssistantControllerProvider);
        expect(restoredAi.messages, hasLength(2));
        expect(restoredAi.verifiedQuota, isNull);

        // Logout Akun A -> login Akun B -> riwayat chat Akun A wajib terhapus/terisolasi.
        Navigator.of(tester.element(find.byType(FoodAssistantPage))).pop();
        await tester.pumpAndSettle();
        await container.read(authControllerProvider.notifier).logout();
        await tester.pumpAndSettle();

        expect(container.read(aiAssistantControllerProvider).messages, isEmpty);
        await container
            .read(authControllerProvider.notifier)
            .login(email: 'cust-b@kampus.ac.id', password: 'Password123!');
        await tester.pumpAndSettle();
        expect(container.read(aiAssistantControllerProvider).messages, isEmpty);
        expect(find.text('Rekomendasi khusus Akun A'), findsNothing);
      },
    );
  });

  // ===========================================================================
  // 3. Initial Loading Screen (`AppLoadingScreen`) & Two-Phase Bootstrap (Temuan 04)
  // ===========================================================================
  group('Tahap 2 — AppLoadingScreen & Two-Phase Bootstrap', () {
    testWidgets(
      'unauthenticated: tahan AppLoadingScreen minimal 1 detik, 0 panggilan endpoint terproteksi, lalu redirect ke Login',
      (tester) async {
        final calledPaths = <String>[];
        final transport = _ScriptedTransport((method, uri, headers, _) async {
          calledPaths.add(uri.path);
          return _okJson(<String, Object?>{});
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              kcHttpTransportProvider.overrideWithValue(transport),
              kcSessionStorageProvider.overrideWithValue(
                InMemoryKcSessionStorage(),
              ),
              kcAiChatStorageProvider.overrideWithValue(
                InMemoryKcAiChatStorage(),
              ),
              kcSseClientProvider.overrideWithValue(_IdleSseClient()),
              notificationsRepositoryProvider.overrideWithValue(
                _NoopNotificationsRepo(),
              ),
              pushMessagingClientProvider.overrideWithValue(
                const SafeFallbackPushMessagingClient(),
              ),
            ],
            child: const KantinCerdasApp(autoRestoreSession: true),
          ),
        );

        // Setelah 500ms (< 1 detik), AppLoadingScreen wajib masih tampil.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(AppLoadingScreen), findsOneWidget);
        expect(find.byType(LoginPage), findsNothing);
        expect(calledPaths, isEmpty);

        // Setelah durasi minimal 1 detik terpenuhi -> pindah ke LoginPage tanpa preload data terproteksi.
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();

        expect(find.byType(LoginPage), findsOneWidget);
        expect(calledPaths, isEmpty);
      },
    );

    testWidgets(
      'sesi tersimpan tidak valid (401): tidak memanggil preload terproteksi dan masuk Login setelah durasi minimal 1 detik',
      (tester) async {
        final calledPaths = <String>[];
        final storage = InMemoryKcSessionStorage();
        await storage.write(
          KcStoredSession(
            accessToken: 'expired-tok',
            refreshToken: 'invalid-ref',
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
          ),
        );

        final transport = _ScriptedTransport((method, uri, headers, _) async {
          calledPaths.add(uri.path);
          if (uri.path == '/v1/auth/me' || uri.path == '/v1/auth/refresh') {
            return _errJson(401, 'INVALID_SESSION', 'Sesi tidak valid.');
          }
          return _errJson(500, 'UNEXPECTED', 'Harusnya tidak dipanggil');
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              kcHttpTransportProvider.overrideWithValue(transport),
              kcSessionStorageProvider.overrideWithValue(storage),
              kcAiChatStorageProvider.overrideWithValue(
                InMemoryKcAiChatStorage(),
              ),
              kcSseClientProvider.overrideWithValue(_IdleSseClient()),
              notificationsRepositoryProvider.overrideWithValue(
                _NoopNotificationsRepo(),
              ),
              pushMessagingClientProvider.overrideWithValue(
                const SafeFallbackPushMessagingClient(),
              ),
            ],
            child: const KantinCerdasApp(autoRestoreSession: true),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(AppLoadingScreen), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();

        expect(find.byType(LoginPage), findsOneWidget);
        expect(
          calledPaths.where(
            (p) =>
                p.startsWith('/v1/catalog') ||
                p.startsWith('/v1/customer') ||
                p.startsWith('/v1/ai') ||
                p.startsWith('/v1/owner') ||
                p.startsWith('/v1/admin') ||
                p == '/v1/auth/profile/photo',
          ),
          isEmpty,
        );
      },
    );

    testWidgets(
      'authenticated Customer: preload paralel foto profil ke cache + katalog + keranjang + hidrasi AI history, bertahan minimal 1 detik sebelum masuk CustomerShellPage tanpa blink',
      (tester) async {
        var stallsCalls = 0;
        var cartCalls = 0;
        var photoCalls = 0;
        final storage = InMemoryKcSessionStorage();
        final chatStorage = InMemoryKcAiChatStorage();
        await storage.write(
          KcStoredSession(
            accessToken: 'tok-cust',
            refreshToken: 'ref-cust',
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
          ),
        );
        await chatStorage.writeMessages(
          envOrigin: KcAppConfig.defaultApiBaseUrl,
          accountId: 'cust-1',
          messages: [
            AiChatMessage(
              id: 'hist-1',
              sender: AiMessageSender.user,
              text: 'Riwayat lama Customer 1',
              createdAt: DateTime.now().toUtc(),
            ),
          ],
        );

        final transport = _ScriptedTransport((method, uri, headers, _) async {
          if (uri.path == '/v1/auth/me') {
            return _okJson(
              _accountJson(
                id: 'cust-1',
                role: KcAccountRole.customer,
                hasPhoto: true,
              ),
            );
          }
          if (uri.path == '/v1/auth/profile/photo') {
            photoCalls++;
            return KcHttpResponse(
              statusCode: 200,
              headers: const {'content-type': 'image/png'},
              bodyBytes: _samplePngA,
            );
          }
          if (uri.path == '/v1/catalog/stalls') {
            stallsCalls++;
            return _okJson({
              'items': [
                {
                  'id': 'stall-1',
                  'name': 'Kantin Preload Sukses',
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
          if (uri.path == '/v1/customer/cart') {
            cartCalls++;
            return _okJson({
              'draft_version': 2,
              'items': <Object?>[],
              'subtotal': 0,
              'item_count': 0,
              'can_checkout': false,
              'has_price_changes': false,
            });
          }
          return _okJson(<String, Object?>{});
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              kcHttpTransportProvider.overrideWithValue(transport),
              kcSessionStorageProvider.overrideWithValue(storage),
              kcAiChatStorageProvider.overrideWithValue(chatStorage),
              kcSseClientProvider.overrideWithValue(_IdleSseClient()),
              notificationsRepositoryProvider.overrideWithValue(
                _NoopNotificationsRepo(),
              ),
              pushMessagingClientProvider.overrideWithValue(
                const SafeFallbackPushMessagingClient(),
              ),
            ],
            child: const KantinCerdasApp(autoRestoreSession: true),
          ),
        );

        // Pada 500ms, AppLoadingScreen masih tampil menjaga durasi minimal 1 detik.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(AppLoadingScreen), findsOneWidget);
        expect(find.byType(CustomerShellPage), findsNothing);

        // Setelah >= 1 detik -> langsung masuk CustomerShellPage dengan foto, katalog, keranjang, dan AI history siap!
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();

        expect(find.byType(CustomerShellPage), findsOneWidget);
        expect(find.text('Kantin Preload Sukses'), findsOneWidget);
        expect(stallsCalls, 1);
        expect(cartCalls, 1);
        expect(photoCalls, 1);

        final container = ProviderScope.containerOf(
          tester.element(find.byType(KantinCerdasApp)),
        );
        expect(container.read(kcAccountMediaCacheProvider).entryCount, 1);
        expect(
          container.read(aiAssistantControllerProvider).messages.single.text,
          'Riwayat lama Customer 1',
        );

        // Buka tab Profil -> foto profil langsung memakai cache tanpa request tambahan (anti-blink).
        await tester.tap(find.text('Profil'));
        await tester.pumpAndSettle();
        expect(photoCalls, 1);
      },
    );

    testWidgets(
      'foto profil lambat/timeout tidak menahan AppLoadingScreen selamanya saat data inti sudah siap',
      (tester) async {
        final photoGate = Completer<KcHttpResponse>();
        final storage = InMemoryKcSessionStorage();
        await storage.write(
          KcStoredSession(
            accessToken: 'tok-cust-slow-photo',
            refreshToken: 'ref-cust-slow-photo',
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
          ),
        );

        final transport = _ScriptedTransport((method, uri, headers, _) async {
          if (uri.path == '/v1/auth/me') {
            return _okJson(
              _accountJson(
                id: 'cust-slow',
                role: KcAccountRole.customer,
                hasPhoto: true,
              ),
            );
          }
          if (uri.path == '/v1/auth/profile/photo') {
            return photoGate.future;
          }
          if (uri.path == '/v1/catalog/stalls') {
            return _okJson({'items': <Object?>[], 'total': 0});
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
          return _okJson(<String, Object?>{});
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              kcHttpTransportProvider.overrideWithValue(transport),
              kcSessionStorageProvider.overrideWithValue(storage),
              kcAiChatStorageProvider.overrideWithValue(
                InMemoryKcAiChatStorage(),
              ),
              kcBootstrapConfigProvider.overrideWithValue(
                const KcBootstrapConfig(
                  sessionTimeout: Duration(seconds: 2),
                  preloadTimeout: Duration(seconds: 2),
                  photoPreloadTimeout: Duration(milliseconds: 100),
                  minimumDisplayDuration: Duration(milliseconds: 50),
                ),
              ),
              kcSseClientProvider.overrideWithValue(_IdleSseClient()),
              notificationsRepositoryProvider.overrideWithValue(
                _NoopNotificationsRepo(),
              ),
              pushMessagingClientProvider.overrideWithValue(
                const SafeFallbackPushMessagingClient(),
              ),
            ],
            child: const KantinCerdasApp(autoRestoreSession: true),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();

        expect(find.byType(CustomerShellPage), findsOneWidget);
        photoGate.complete(
          KcHttpResponse(
            statusCode: 204,
            headers: const {},
            bodyBytes: Uint8List(0),
          ),
        );
      },
    );

    testWidgets(
      'preload timeout/error menampilkan AppLoadingScreen dengan tombol Coba Lagi dan berhasil masuk shell setelah retry',
      (tester) async {
        var failFirstAttempt = true;
        final storage = InMemoryKcSessionStorage();
        await storage.write(
          KcStoredSession(
            accessToken: 'tok-admin',
            refreshToken: 'ref-admin',
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
          ),
        );

        final transport = _ScriptedTransport((method, uri, headers, _) async {
          if (uri.path == '/v1/auth/me') {
            return _okJson(
              _accountJson(id: 'admin-1', role: KcAccountRole.admin),
            );
          }
          if (uri.path == '/v1/admin/dashboard') {
            if (failFirstAttempt) {
              throw KcApiException.timeout();
            }
            return _okJson({
              'pending_owner_applications': 2,
              'active_users': 15,
              'inactive_users': 1,
              'total_stalls': 4,
              'published_stalls': 3,
              'recent_pending_applications': <Object?>[],
            });
          }
          if (uri.path == '/v1/admin/applications') {
            return _okJson({'items': <Object?>[], 'total': 0});
          }
          return _okJson(<String, Object?>{});
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              kcHttpTransportProvider.overrideWithValue(transport),
              kcSessionStorageProvider.overrideWithValue(storage),
              kcAiChatStorageProvider.overrideWithValue(
                InMemoryKcAiChatStorage(),
              ),
              kcBootstrapConfigProvider.overrideWithValue(
                const KcBootstrapConfig(
                  sessionTimeout: Duration(seconds: 2),
                  preloadTimeout: Duration(seconds: 2),
                ),
              ),
              kcSseClientProvider.overrideWithValue(_IdleSseClient()),
              notificationsRepositoryProvider.overrideWithValue(
                _NoopNotificationsRepo(),
              ),
              pushMessagingClientProvider.overrideWithValue(
                const SafeFallbackPushMessagingClient(),
              ),
            ],
            child: const KantinCerdasApp(autoRestoreSession: true),
          ),
        );
        await tester.pumpAndSettle();

        // Gagal preload -> tetap di AppLoadingScreen (tidak masuk AdminShellPage dengan angka 0 palsu).
        expect(find.byType(AppLoadingScreen), findsOneWidget);
        expect(find.byType(AdminShellPage), findsNothing);
        expect(find.text('Coba Lagi'), findsOneWidget);
        final retryBtn = find.ancestor(
          of: find.text('Coba Lagi'),
          matching: find.byType(FilledButton),
        );
        expect(
          tester.getSize(retryBtn).height,
          greaterThanOrEqualTo(KcSizes.minimumTouchTarget),
        );

        // Tekan Coba Lagi -> preload berhasil dan masuk AdminShellPage dengan data asli.
        failFirstAttempt = false;
        await tester.tap(find.text('Coba Lagi'));
        await tester.pumpAndSettle();

        expect(find.byType(AdminShellPage), findsOneWidget);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(KantinCerdasApp)),
        );
        expect(
          container
              .read(adminDashboardControllerProvider)
              .dashboard
              ?.activeUsers,
          15,
        );
        expect(
          container.read(adminApplicationsControllerProvider).hasLoaded,
          isTrue,
        );
      },
    );

    testWidgets(
      'authenticated Owner preload paralel data kantin + pesanan sukses dan pindah tab menjaga state tanpa reload ulang',
      (tester) async {
        var dashboardCalls = 0;
        var ordersCalls = 0;
        final storage = InMemoryKcSessionStorage();
        await storage.write(
          KcStoredSession(
            accessToken: 'tok-owner',
            refreshToken: 'ref-owner',
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
          ),
        );

        final transport = _ScriptedTransport((method, uri, headers, _) async {
          if (uri.path == '/v1/auth/me') {
            return _okJson(
              _accountJson(id: 'owner-1', role: KcAccountRole.owner),
            );
          }
          if (uri.path == '/v1/owner/dashboard') {
            dashboardCalls++;
            return _okJson({
              'stall': null,
              'schedules': <Object?>[],
              'publish_eligibility': {
                'can_publish': false,
                'missing_requirements': <Object?>[],
              },
              'active_counts': {
                'waiting_confirmation': 1,
                'processing': 2,
                'ready_for_pickup': 0,
              },
              'attention_orders': <Object?>[],
            });
          }
          if (uri.path == '/v1/owner/orders') {
            ordersCalls++;
            return _okJson({'items': <Object?>[], 'total': 0});
          }
          return _okJson(<String, Object?>{});
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              kcHttpTransportProvider.overrideWithValue(transport),
              kcSessionStorageProvider.overrideWithValue(storage),
              kcAiChatStorageProvider.overrideWithValue(
                InMemoryKcAiChatStorage(),
              ),
              kcSseClientProvider.overrideWithValue(_IdleSseClient()),
              notificationsRepositoryProvider.overrideWithValue(
                _NoopNotificationsRepo(),
              ),
              pushMessagingClientProvider.overrideWithValue(
                const SafeFallbackPushMessagingClient(),
              ),
            ],
            child: const KantinCerdasApp(autoRestoreSession: true),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(OwnerShellPage), findsOneWidget);
        expect(dashboardCalls, 1);
        expect(ordersCalls, 2); // active + history dari 1 loadOrders()

        final container = ProviderScope.containerOf(
          tester.element(find.byType(KantinCerdasApp)),
        );
        expect(container.read(ownerOrdersControllerProvider).hasLoaded, isTrue);

        // Pindah tab Pesanan -> Beranda saat data masih segar -> 0 request tambahan!
        await tester.tap(find.text('Pesanan'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Beranda'));
        await tester.pumpAndSettle();

        expect(dashboardCalls, 1);
        expect(ordersCalls, 2);
      },
    );

    testWidgets(
      'AppLoadingScreen merender minimalis dengan logo resmi di Light & Dark mode serta layar sempit 320dp text scale 1.5x',
      (tester) async {
        final scenarios =
            <({String name, ThemeData theme, Size size, double scale})>[
              (
                name: 'Light 320dp loading',
                theme: KcTheme.light,
                size: const Size(320, 568),
                scale: 1.0,
              ),
              (
                name: 'Dark 320dp 1.5x error',
                theme: KcTheme.dark,
                size: const Size(320, 640),
                scale: 1.5,
              ),
            ];
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final s in scenarios) {
          tester.view.physicalSize = s.size;
          tester.view.devicePixelRatio = 1.0;

          final isError = s.name.contains('error');
          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey(s.name),
              theme: s.theme,
              home: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(s.scale)),
                child: AppLoadingScreen(
                  statusMessage: 'Menyiapkan data akun...',
                  errorMessage: isError
                      ? 'Koneksi bermasalah. Coba lagi.'
                      : null,
                  onRetry: isError ? () {} : null,
                  onFallbackToLogin: isError ? () {} : null,
                ),
              ),
            ),
          );
          await tester.pump();

          expect(tester.takeException(), isNull, reason: s.name);
          final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
          expect(scaffold.backgroundColor, s.theme.colorScheme.surface);
          expect(find.byType(Image), findsOneWidget);
        }
      },
    );
  });
}
