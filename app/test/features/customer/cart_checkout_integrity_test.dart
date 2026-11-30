import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kantin_cerdas/app/kantin_cerdas_app.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/customer/application/customer_controllers.dart';
import 'package:kantin_cerdas/features/customer/data/models/customer_models.dart'
    show CheckoutAttemptDto;
import 'package:kantin_cerdas/features/customer/application/checkout_attempt_store_provider.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/cart_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/checkout_page.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/realtime_sse_client.dart';
import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';

class _CartTransport implements KcHttpTransport {
  _CartTransport(this.handle);

  final Future<KcHttpResponse> Function(String method, String path) handle;

  @override
  Future<KcHttpResponse> send({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    Uint8List? body,
    required Duration timeout,
  }) => handle(method, uri.path);

  @override
  void close() {}
}

class _IdleSse implements KcSseClient {
  final _stream = StreamController<RealtimeSseEvent>.broadcast();

  @override
  Stream<RealtimeSseEvent> connect({
    required String bearerToken,
    int afterSeq = 0,
  }) => _stream.stream;

  @override
  void close() => unawaited(_stream.close());
}

KcHttpResponse _success(Object? data) => KcHttpResponse(
  statusCode: 200,
  headers: const {},
  bodyBytes: Uint8List.fromList(
    utf8.encode(jsonEncode({'success': true, 'data': data})),
  ),
);

KcHttpResponse _denied() => KcHttpResponse(
  statusCode: 409,
  headers: const {},
  bodyBytes: Uint8List.fromList(
    utf8.encode(
      jsonEncode({
        'success': false,
        'error': {
          'code': 'CART_VERSION_CONFLICT',
          'message': 'Keranjang berubah.',
        },
      }),
    ),
  ),
);

Map<String, Object?> _snapshot(int version, {int a = 1, int b = 1}) => {
  'stall': {
    'id': 'stall',
    'name': 'Kantin QA',
    'is_open': true,
    'is_listed': true,
    'owner_active': true,
  },
  'items': [
    for (final (id, qty) in [('a', a), ('b', b)])
      if (qty > 0)
        {
          'id': id,
          'menu_item_id': 'menu-$id',
          'menu_name': 'Menu $id',
          'category_name': 'Makanan',
          'quantity': qty,
          'seen_unit_price': 15000,
          'current_unit_price': 15000,
          'line_total': qty * 15000,
          'is_available': true,
          'is_listed': true,
          'is_archived': false,
        },
  ],
  'subtotal': (a + b) * 15000,
  'item_count': a + b,
  'can_checkout': a + b > 0,
  'draft_version': version,
};

Map<String, Object?> _session() => {
  'access_token': 'qa',
  'refresh_token': 'qa-refresh',
  'expires_at': DateTime.now().add(const Duration(hours: 1)).toIso8601String(),
  'account': {
    'id': 'customer-qa',
    'email': 'qa@example.test',
    'display_name': 'Customer QA',
    'role': 'customer',
    'has_photo': false,
    'profile_complete': true,
    'can_manage_credentials': true,
  },
};

Map<String, Object?> _order() => {
  'id': 'order-qa',
  'order_number': '00000001',
  'stall_id': 'stall',
  'stall_name': 'Kantin QA',
  'customer_name': 'Customer QA',
  'status': 'menunggu_konfirmasi',
  'payment_status': 'belum_lunas',
  'item_count': 2,
  'item_summary': 'Menu a, Menu b',
  'total_amount': 30000,
  'created_at': '2026-11-28T00:00:00Z',
  'items': [],
  'events': [],
};

Future<void> _login(ProviderContainer container) => container
    .read(authControllerProvider.notifier)
    .login(email: 'qa@example.test', password: 'ValidPassword#123');

Future<ProviderContainer> _mountCart(
  WidgetTester tester,
  KcHttpTransport transport,
) async {
  final sse = _IdleSse();
  addTearDown(sse.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        kcHttpTransportProvider.overrideWithValue(transport),
        kcSseClientProvider.overrideWithValue(sse),
        customerCartSyncDebounceProvider.overrideWithValue(
          const Duration(hours: 1),
        ),
      ],
      child: const KantinCerdasApp(autoRestoreSession: false),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(KantinCerdasApp)),
  );
  await _login(container);
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Keranjang'));
  await tester.pumpAndSettle();
  expect(find.byType(CartPage), findsOneWidget);
  return container;
}

void main() {
  test(
    'QC-001 mempertahankan versi dan kuantitas terbaru pada dua sukses yang tiba terbalik',
    () async {
      final aSent = Completer<void>();
      final aResponse = Completer<KcHttpResponse>();
      final bSent = Completer<void>();
      final calls = <String>[];

      final container = ProviderContainer(
        overrides: [
          customerCartSyncDebounceProvider.overrideWithValue(Duration.zero),
          kcHttpTransportProvider.overrideWithValue(
            _CartTransport((method, path) async {
              calls.add('$method $path');
              if (method == 'GET') return _success(_snapshot(1));
              if (path.endsWith('/a')) {
                aSent.complete();
                return aResponse.future;
              }
              bSent.complete();
              return _success(_snapshot(3, a: 2, b: 2));
            }),
          ),
        ],
      );
      addTearDown(container.dispose);
      final ctrl = container.read(customerCartControllerProvider.notifier);
      await ctrl.loadCart(bearerToken: 'qa');
      ctrl.adjustCartItemQuantityOptimistic(
        itemId: 'a',
        delta: 1,
        bearerToken: 'qa',
      );
      await aSent.future;
      ctrl.adjustCartItemQuantityOptimistic(
        itemId: 'b',
        delta: 1,
        bearerToken: 'qa',
      );
      await bSent.future;
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(customerCartControllerProvider).cart.draftVersion,
        3,
      );

      aResponse.complete(_success(_snapshot(2, a: 2)));
      await ctrl.flushPendingSyncs(bearerToken: 'qa');
      final current = container.read(customerCartControllerProvider);
      expect(current.cart.draftVersion, 3);
      expect(current.cart.items.map((item) => item.quantity), [2, 2]);
      expect(current.cart.subtotal, 60000);
      expect(current.hasPendingSync, isFalse);
      expect(calls, [
        'GET /v1/customer/cart',
        'PUT /v1/customer/cart/items/a',
        'PUT /v1/customer/cart/items/b',
      ]);
    },
  );

  for (final timing in ['saat flush', 'sebelum flush', 'timeout']) {
    testWidgets('QC-003 kegagalan $timing menahan checkout sampai muat ulang', (
      tester,
    ) async {
      FlutterSecureStorage.setMockInitialValues({});
      const attemptId = '11111111-1111-1111-1111-111111111111';
      var committed = false;
      var failRead = false;
      final timeoutGate = Completer<KcHttpResponse>();
      final calls = <String>[];
      final transport = _CartTransport((method, path) async {
        calls.add('$method $path');
        if (path == '/v1/auth/login') return _success(_session());
        if (path == '/v1/catalog/stalls') return _success({'items': []});
        if (path == '/v1/customer/orders/order-qa' && method == 'GET') {
          return _success(_order());
        }
        if (path == '/v1/customer/cart') {
          if (failRead) throw KcApiException.network();
          return _success(committed ? _snapshot(2, a: 0, b: 0) : _snapshot(1));
        }
        if (path == '/v1/customer/checkout/attempts') {
          return _success({
            'attempt_id': attemptId,
            'cart_version': 1,
            'payload_hash': 'qa',
          });
        }
        if (path == '/v1/customer/orders' && method == 'POST') {
          committed = true;
          return _success({'replayed': false, 'order': _order()});
        }

        if (path == '/v1/customer/cart/items/a') {
          if (timing == 'timeout') return timeoutGate.future;
          return _denied();
        }
        throw KcApiException.invalidResponse(statusCode: 404);
      });
      final container = await _mountCart(tester, transport);

      final ctrl = container.read(customerCartControllerProvider.notifier);
      ctrl.adjustCartItemQuantityOptimistic(itemId: 'a', delta: 1);
      final priorFailure = timing == 'sebelum flush';
      if (priorFailure) await ctrl.flushPendingSyncs();
      await tester.pumpAndSettle();
      final proceed = find.text('Lanjut ke Checkout');
      await tester.tap(proceed, warnIfMissed: !priorFailure);
      final timeout = timing == 'timeout';
      if (timeout) {
        await tester.pump();
        ctrl.adjustCartItemQuantityOptimistic(itemId: 'a', delta: 1);
        timeoutGate.completeError(KcApiException.timeout());
      }
      await tester.pumpAndSettle();
      expect(find.byType(CheckoutPage), findsNothing);
      final afterFailure = container.read(customerCartControllerProvider);
      expect(afterFailure.hasPendingSync, timeout);
      expect(afterFailure.cart.canCheckout, !timeout);
      expect(afterFailure.cart.items.first.quantity, timeout ? 3 : 1);
      expect(calls.where((call) => call.startsWith('PUT ')), hasLength(1));
      expect(
        calls.where((call) => call == 'POST /v1/customer/orders'),
        isEmpty,
      );

      final currentCart = container.read(customerCartControllerProvider).cart;
      await container
          .read(customerCheckoutControllerProvider.notifier)
          .submitCheckout(cart: currentCart);
      expect(
        calls.where((call) => call == 'POST /v1/customer/checkout/attempts'),
        isEmpty,
      );

      final reload = find.text('Muat Ulang Keranjang');
      if (timeout) {
        await ctrl.loadCart();
        expect(
          container
              .read(customerCartControllerProvider)
              .cart
              .items
              .first
              .quantity,
          3,
        );
        failRead = true;
        await tester.pumpAndSettle();
        await tester.ensureVisible(reload);
        await tester.tap(reload);
        await tester.pumpAndSettle();
        expect(
          container
              .read(customerCartControllerProvider)
              .cart
              .items
              .first
              .quantity,
          3,
        );
        expect(
          container.read(customerCartControllerProvider).hasPendingSync,
          isTrue,
        );
        expect(find.byType(CheckoutPage), findsNothing);
        failRead = false;
      }
      final reloadsBefore = calls
          .where((call) => call == 'GET /v1/customer/cart')
          .length;
      await tester.ensureVisible(reload);
      await tester.tap(reload);
      await tester.pumpAndSettle();
      expect(
        calls.where((call) => call == 'GET /v1/customer/cart'),
        hasLength(reloadsBefore + 1),
      );
      final reviewed = container.read(customerCartControllerProvider);
      expect(reviewed.cart.items.first.quantity, 1);
      expect(reviewed.hasPendingSync, isFalse);
      expect(reviewed.syncReviewMessage, isNull);
      expect(calls.where((call) => call.startsWith('PUT ')), hasLength(1));
      await tester.tap(proceed);
      await tester.tap(proceed, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(CheckoutPage), findsOneWidget);
      expect(
        calls.where((call) => call == 'POST /v1/customer/orders'),
        isEmpty,
      );
      final submit = find.text('Kirim Pesanan');
      await tester.tap(submit);
      await tester.tap(submit, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(CheckoutPage, skipOffstage: false), findsNothing);
      expect(find.text('Pesanan #00000001'), findsWidgets);
      expect(
        calls.where((call) => call == 'POST /v1/customer/orders'),
        hasLength(1),
      );
      expect(
        calls.where((call) => call == 'POST /v1/customer/checkout/attempts'),
        hasLength(1),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
  for (final logoutDuringFlush in [false, true]) {
    testWidgets(
      'QC-003 ${logoutDuringFlush ? 'logout' : 'intent baru'} selama flush menahan rute',
      (tester) async {
        FlutterSecureStorage.setMockInitialValues({});
        final mutation = Completer<KcHttpResponse>();
        final calls = <String>[];
        final transport = _CartTransport((method, path) async {
          calls.add('$method $path');
          if (path == '/v1/auth/login') return _success(_session());
          if (path == '/v1/catalog/stalls') return _success({'items': []});
          if (path == '/v1/customer/orders/order-qa' && method == 'GET') {
            return _success(_order());
          }
          if (path == '/v1/customer/cart') return _success(_snapshot(1));
          if (path == '/v1/customer/cart/items/a') return mutation.future;
          throw StateError('Unexpected $method $path');
        });
        final container = await _mountCart(tester, transport);
        final cart = container.read(customerCartControllerProvider.notifier);
        cart.adjustCartItemQuantityOptimistic(itemId: 'a', delta: 1);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lanjut ke Checkout'));
        await tester.pump();
        expect(calls.where((c) => c.startsWith('PUT ')), hasLength(1));
        if (logoutDuringFlush) {
          await container
              .read(authControllerProvider.notifier)
              .forceSessionExpired();
        } else {
          cart.adjustCartItemQuantityOptimistic(itemId: 'a', delta: 1);
        }
        mutation.complete(_success(_snapshot(2, a: 2)));
        await tester.pumpAndSettle();

        expect(find.byType(CheckoutPage, skipOffstage: false), findsNothing);
        expect(calls.where((c) => c.startsWith('POST /v1/customer/')), isEmpty);
        if (logoutDuringFlush) {
          expect(find.byType(CartPage), findsNothing);
        } else {
          expect(find.byType(CartPage), findsOneWidget);
          final state = container.read(customerCartControllerProvider);
          expect(state.hasPendingSync, isTrue);
          expect(state.cart.items.first.quantity, 3);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }

  testWidgets(
    'QC-003 hasil attempt tersimpan tetap dapat diperiksa dari CartPage yang terblokir',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      const attemptId = '11111111-1111-1111-1111-111111111111';
      final calls = <String>[];
      var confirmed = false;
      final transport = _CartTransport((method, path) async {
        calls.add('$method $path');
        if (path == '/v1/auth/login') return _success(_session());
        if (path == '/v1/catalog/stalls') return _success({'items': []});
        if (path == '/v1/customer/orders/order-qa' && method == 'GET') {
          return _success(_order());
        }
        if (path == '/v1/customer/cart') {
          return _success(confirmed ? _snapshot(2, a: 0, b: 0) : _snapshot(1));
        }
        if (path == '/v1/customer/cart/items/a') return _denied();
        if (path == '/v1/customer/orders/attempts/$attemptId') {
          confirmed = true;
          return _success({
            'attempt_id': attemptId,
            'status': 'committed',
            'order': _order(),
          });
        }
        throw StateError('Unexpected $method $path');
      });
      final container = await _mountCart(tester, transport);
      await container
          .read(checkoutAttemptStoreProvider)
          .write(
            const CheckoutAttemptDto(
              attemptId: attemptId,
              cartVersion: 1,
              payloadHash: 'qa',
            ),
          );
      await container
          .read(customerCheckoutControllerProvider.notifier)
          .restorePending();

      final ctrl = container.read(customerCartControllerProvider.notifier);
      ctrl.adjustCartItemQuantityOptimistic(itemId: 'a', delta: 1);
      await ctrl.flushPendingSyncs();
      await tester.pumpAndSettle();
      expect(find.text('Muat Ulang Keranjang'), findsOneWidget);

      final recover = find.text('Periksa Hasil Pesanan');
      await tester.tap(recover);
      await tester.pumpAndSettle();
      expect(find.byType(CheckoutPage), findsOneWidget);
      await tester.ensureVisible(recover);
      await tester.tap(recover);
      await tester.pumpAndSettle();

      expect(find.text('Pesanan #00000001'), findsOneWidget);
      expect(
        calls.where((c) => c == 'GET /v1/customer/orders/attempts/$attemptId'),
        hasLength(1),
      );
      expect(calls.where((c) => c.startsWith('POST /v1/customer/')), isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  test(
    'QC-003 memakai ulang ID dan mendeteksi commit setelah lookup pertama pending',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      const attemptId = '11111111-1111-1111-1111-111111111111';
      var lookupCount = 0;
      var submitCount = 0;
      final firstGet = Completer<KcHttpResponse>();
      final firstGetSent = Completer<void>();
      var holdNextCartRead = false;
      final transport = _CartTransport((method, path) async {
        if (path == '/v1/auth/login') return _success(_session());
        if (path == '/v1/customer/cart') {
          if (holdNextCartRead) {
            holdNextCartRead = false;
            firstGetSent.complete();
            return firstGet.future;
          }
          return _success(
            lookupCount == 0 ? _snapshot(4) : _snapshot(5, a: 0, b: 0),
          );
        }
        if (path == '/v1/customer/checkout/attempts') {
          return _success({
            'attempt_id': attemptId,
            'cart_version': 4,
            'payload_hash': 'qa',
          });
        }
        if (path == '/v1/customer/orders' && method == 'POST') {
          submitCount++;
          throw KcApiException.timeout();
        }
        if (path == '/v1/customer/orders/attempts/$attemptId') {
          lookupCount++;
          return _success({
            'attempt_id': attemptId,
            'status': lookupCount == 1 ? 'pending' : 'committed',
            'order': lookupCount == 1 ? null : _order(),
          });
        }
        throw StateError('Unexpected $method $path');
      });
      final container = ProviderContainer(
        overrides: [kcHttpTransportProvider.overrideWithValue(transport)],
      );
      addTearDown(container.dispose);
      await _login(container);
      final cart = container.read(customerCartControllerProvider.notifier);
      final checkout = container.read(
        customerCheckoutControllerProvider.notifier,
      );
      await cart.loadCart();
      final versionFour = container.read(customerCartControllerProvider).cart;
      expect(await checkout.submitCheckout(cart: versionFour), isNull);
      expect(
        container
            .read(customerCheckoutControllerProvider)
            .activeAttempt
            ?.attemptId,
        attemptId,
      );

      holdNextCartRead = true;
      final stale = cart.loadCart();
      await firstGetSent.future;
      final recovered = await checkout.checkUncertainAttempt();
      expect(recovered?.summary.id, 'order-qa');
      firstGet.complete(_success(_snapshot(4)));
      await stale;
      final currentCart = container.read(customerCartControllerProvider).cart;
      expect(currentCart.draftVersion, 5);
      expect(currentCart.isEmpty, isTrue);
      expect(lookupCount, 2);
      expect(submitCount, 1);
      expect(
        container.read(customerCheckoutControllerProvider).isUncertain,
        isFalse,
      );
    },
  );

  test(
    'QC-003 attempt yang sudah dibuat dipertahankan bila cart berubah sebelum POST order',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final created = Completer<KcHttpResponse>();
      final createStarted = Completer<void>();
      const attemptId = '11111111-1111-1111-1111-222222222222';
      var submitCount = 0;
      final transport = _CartTransport((method, path) async {
        if (path == '/v1/auth/login') return _success(_session());
        if (path == '/v1/customer/cart') return _success(_snapshot(4));
        if (path == '/v1/customer/checkout/attempts') {
          createStarted.complete();
          return created.future;
        }
        if (path == '/v1/customer/orders' && method == 'POST') submitCount++;
        throw StateError('Unexpected $method $path');
      });
      final container = ProviderContainer(
        overrides: [
          kcHttpTransportProvider.overrideWithValue(transport),
          customerCartSyncDebounceProvider.overrideWithValue(
            const Duration(hours: 1),
          ),
        ],
      );
      addTearDown(container.dispose);
      await _login(container);
      final cart = container.read(customerCartControllerProvider.notifier);
      final checkout = container.read(
        customerCheckoutControllerProvider.notifier,
      );
      await cart.loadCart();
      final submission = checkout.submitCheckout(
        cart: container.read(customerCartControllerProvider).cart,
      );
      await createStarted.future;
      cart.adjustCartItemQuantityOptimistic(itemId: 'a', delta: 1);
      created.complete(
        _success({
          'attempt_id': attemptId,
          'cart_version': 4,
          'payload_hash': 'qa',
        }),
      );
      expect(await submission, isNull);
      expect(submitCount, 0);
      final beforeRestore = container.read(customerCheckoutControllerProvider);
      expect(beforeRestore.isUncertain, isTrue);
      expect(beforeRestore.activeAttempt?.attemptId, attemptId);
      await checkout.restorePending();
      expect(
        container
            .read(customerCheckoutControllerProvider)
            .activeAttempt
            ?.attemptId,
        attemptId,
      );
      expect(submitCount, 0);
    },
  );
}
