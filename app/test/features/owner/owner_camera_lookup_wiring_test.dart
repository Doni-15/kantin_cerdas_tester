import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kantin_cerdas/app/kantin_cerdas_app.dart';
import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/core/storage/kc_session_storage.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/realtime_sse_client.dart';
import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_order_camera_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_order_scan_page.dart';

class _Transport implements KcHttpTransport {
  final requests = <({String method, Uri uri, String? bearer})>[];

  @override
  Future<KcHttpResponse> send({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    required Duration timeout,
    Uint8List? body,
  }) async {
    requests.add((method: method, uri: uri, bearer: headers['authorization']));
    final data = switch (uri.path) {
      '/v1/auth/login' => {
        'access_token': 'owner-session',
        'refresh_token': 'owner-refresh',
        'expires_at': '2100-01-01T00:00:00.000Z',
        'account': {
          'id': 'owner-qa',
          'email': 'owner@example.test',
          'display_name': 'Owner QA',
          'role': 'owner',
          'profile_complete': true,
        },
      },
      '/v1/owner/dashboard' => {},
      '/v1/owner/orders/lookup' => {
        'id': 'order-qa',
        'order_number': uri.queryParameters['code'],
        'stall_id': 'stall-qa',
        'customer_name': 'Pembeli QA',
        'status': 'siap_diambil',
        'payment_status': 'belum_lunas',
        'item_count': 1,
        'total_amount': 10000,
        'created_at': '2026-11-29T10:00:00.000Z',
      },
      _ => {'items': []},
    };
    return KcHttpResponse(
      statusCode: 200,
      headers: const {'content-type': 'application/json'},
      bodyBytes: Uint8List.fromList(
        utf8.encode(jsonEncode({'success': true, 'data': data})),
      ),
    );
  }

  @override
  void close() {}
}

class _IdleSse implements KcSseClient {
  final _events = StreamController<RealtimeSseEvent>.broadcast();

  @override
  Stream<RealtimeSseEvent> connect({
    required String bearerToken,
    int afterSeq = 0,
  }) => _events.stream;

  @override
  void close() => unawaited(_events.close());
}

void main() {
  testWidgets(
    'camera result reaches production Owner lookup as one unchanged GET',
    (tester) async {
      final transport = _Transport();
      final sse = _IdleSse();
      addTearDown(sse.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            kcHttpTransportProvider.overrideWithValue(transport),
            kcSessionStorageProvider.overrideWithValue(
              InMemoryKcSessionStorage(),
            ),
            kcSseClientProvider.overrideWithValue(sse),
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
          .login(email: 'owner@example.test', password: 'OwnerPassword#123');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pesanan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cari / Pindai'));
      await tester.pumpAndSettle();
      expect(find.byType(OwnerOrderScanPage), findsOneWidget);
      transport.requests.clear();

      await tester.tap(find.text('Buka Pemindai Code 128'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final camera = find.byType(OwnerOrderCameraPage);
      expect(camera, findsOneWidget);
      Navigator.of(tester.element(camera)).pop('00042');
      await tester.pumpAndSettle();

      expect(find.text('#00042'), findsOneWidget);
      expect(find.text('Siap Diambil'), findsOneWidget);
      expect(transport.requests, hasLength(1));
      final request = transport.requests.single;
      expect(request.method, 'GET');
      expect(request.uri.path, '/v1/owner/orders/lookup');
      expect(request.uri.queryParameters, {'code': '00042'});
      expect(request.bearer, 'Bearer owner-session');
    },
  );
}
