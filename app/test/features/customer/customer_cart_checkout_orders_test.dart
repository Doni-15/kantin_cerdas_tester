import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/customer/application/customer_controllers.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/cart_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/checkout_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/customer_order_detail_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/edit_profile_settings_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/menu_detail_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/owner_application_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/widgets/kc_code128_barcode.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

class _ScriptedTransport implements KcHttpTransport {
  _ScriptedTransport(this._handler);

  final Future<KcHttpResponse> Function(String method, Uri uri, Uint8List? body)
  _handler;

  @override
  Future<KcHttpResponse> send({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    Uint8List? body,
    required Duration timeout,
  }) => _handler(method, uri, body);

  @override
  void close() {}
}

KcHttpResponse _ok(Object? data, {int statusCode = 200}) => KcHttpResponse(
  statusCode: statusCode,
  headers: const {'content-type': 'application/json'},
  bodyBytes: Uint8List.fromList(
    utf8.encode(jsonEncode({'success': true, 'data': data})),
  ),
);

CustomerOrderDetailDto _sampleOrder(
  KcOrderStatus status, {
  KcPaymentStatus paymentStatus = KcPaymentStatus.belumLunas,
  String? reason,
}) {
  return CustomerOrderDetailDto(
    summary: CustomerOrderSummaryDto(
      id: 'ord-1',
      orderNumber: 'KC-00042',
      stallId: 's-1',
      stallName: 'Kantin Bu Sari',
      stallBlock: 'Blok A',
      customerName: 'Budi',
      status: status,
      paymentStatus: paymentStatus,
      statusReason: reason,
      itemCount: 1,
      itemSummary: '1x Nasi Goreng',
      totalAmount: 15000,
      createdAt: DateTime.utc(2026, 11, 27, 5, 0),
    ),
    items: const [
      OrderItemSnapshotDto(
        menuItemId: 'm-1',
        menuName: 'Nasi Goreng',
        quantity: 1,
        unitPrice: 15000,
        lineTotal: 15000,
      ),
    ],
    events: [
      OrderStatusEventDto(
        id: 'ev-1',
        toStatus: status,
        actorRole: 'owner',
        reason: reason,
        createdAt: DateTime.utc(2026, 11, 27, 5, 10),
      ),
    ],
  );
}

void main() {
  testWidgets(
    'UI-CUSTOMER-003: konfirmasi ganti keranjang via KcConfirmSheet; Batal menjaga keranjang lama',
    (WidgetTester tester) async {
      bool? capturedReplace;
      var addCalls = 0;

      const detail = CustomerMenuDetailDto(
        menu: CatalogMenuItemDto(
          id: 'm-2',
          stallId: 's-2',
          name: 'Soto Ayam',
          categoryName: 'Makanan Berat',
          price: 16000,
          isAvailable: true,
        ),
        stall: CatalogStallDto(
          id: 's-2',
          name: 'Warung Pak Budi',
          block: 'Blok B',
          isOpen: true,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: KcTheme.light,
          home: MenuDetailPage(
            detail: detail,
            currentCartStallId: 's-1',
            currentCartStallName: 'Kantin Bu Sari',
            onAddToCart: (qty, note, replace) async {
              addCalls++;
              capturedReplace = replace;
            },
          ),
        ),
      );

      expect(find.text('1'), findsOneWidget);

      // Tap Tambah ke Keranjang -> muncul KcConfirmSheet
      await tester.tap(find.text('Tambah ke Keranjang'));
      await tester.pumpAndSettle();
      expect(find.text('Ganti isi keranjang?'), findsOneWidget);

      // Batal menjaga keranjang lama (onAddToCart tidak dipanggil)
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(addCalls, 0);

      // Konfirmasi Ganti Keranjang -> memanggil onAddToCart dengan replaceStall=true
      await tester.tap(find.text('Tambah ke Keranjang'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ganti Keranjang'));
      await tester.pumpAndSettle();
      expect(addCalls, 1);
      expect(capturedReplace, isTrue);
    },
  );

  testWidgets(
    'UI-CUSTOMER-006: Barcode Code 128 HANYA tampil saat Siap Diambil; '
    'Gagal Diambil menampilkan alasan, Belum Lunas, tanpa barcode',
    (WidgetTester tester) async {
      // 1. Siap Diambil -> Barcode Code 128 WAJIB tampil
      await tester.pumpWidget(
        MaterialApp(
          theme: KcTheme.light,
          home: CustomerOrderDetailPage(
            order: _sampleOrder(KcOrderStatus.siapDiambil),
          ),
        ),
      );
      expect(find.byType(KcCode128Barcode), findsOneWidget);
      expect(find.text('Belum Lunas'), findsOneWidget);

      // 2. Gagal Diambil (ORDER-013B) -> alasan tampil, Belum Lunas, TANPA barcode
      await tester.pumpWidget(
        MaterialApp(
          theme: KcTheme.dark,
          home: CustomerOrderDetailPage(
            order: _sampleOrder(
              KcOrderStatus.gagalDiambil,
              reason: 'Kemasan tumpah saat penyerahan',
            ),
          ),
        ),
      );
      expect(find.byType(KcCode128Barcode), findsNothing);
      expect(find.text('Gagal Diambil'), findsWidgets);
      expect(find.text('Kemasan tumpah saat penyerahan'), findsWidgets);
      expect(find.text('Belum Lunas'), findsOneWidget);

      // 3. Selesai -> Lunas, TANPA barcode
      await tester.pumpWidget(
        MaterialApp(
          theme: KcTheme.light,
          home: CustomerOrderDetailPage(
            order: _sampleOrder(
              KcOrderStatus.selesai,
              paymentStatus: KcPaymentStatus.lunas,
            ),
          ),
        ),
      );
      expect(find.byType(KcCode128Barcode), findsNothing);
      expect(find.text('Lunas'), findsOneWidget);

      // 4. Status lain juga menyembunyikan barcode
      for (final status in [
        KcOrderStatus.menungguKonfirmasi,
        KcOrderStatus.diproses,
        KcOrderStatus.dibatalkan,
        KcOrderStatus.ditolak,
        KcOrderStatus.gagalDipenuhi,
        KcOrderStatus.tidakDiambil,
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: KcTheme.light,
            home: CustomerOrderDetailPage(order: _sampleOrder(status)),
          ),
        );
        expect(
          find.byType(KcCode128Barcode),
          findsNothing,
          reason: 'Status ${status.label} tidak boleh menampilkan barcode',
        );
      }
    },
  );

  test(
    'CustomerCheckoutController menjaga attempt_id idempotent saat timeout dan memulihkan order tanpa duplikasi',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      var createAttemptCalls = 0;
      var submitCalls = 0;
      String? checkedAttemptId;

      final transport = _ScriptedTransport((method, uri, body) async {
        if (uri.path == '/v1/auth/login') {
          return _ok({
            'access_token': 'token-1',
            'refresh_token': 'refresh-1',
            'expires_at': DateTime.now()
                .toUtc()
                .add(const Duration(hours: 1))
                .toIso8601String(),
            'account': {
              'id': 'customer-1',
              'email': 'budi@kampus.ac.id',
              'role': 'customer',
              'display_name': 'Budi',
              'profile_complete': true,
              'has_photo': false,
              'can_manage_credentials': true,
            },
          });
        }
        if (method == 'GET' && uri.path == '/v1/customer/cart') {
          if (checkedAttemptId != null) {
            return _ok({
              'draft_version': 4,
              'items': [],
              'can_checkout': false,
            });
          }
          return _ok({
            'stall': {
              'id': 's-1',
              'name': 'Kantin Bu Sari',
              'block': 'Blok A',
              'is_open': true,
            },
            'draft_version': 3,
            'items': [
              {
                'id': 'ci-1',
                'menu_item_id': 'm-1',
                'menu_name': 'Nasi Goreng',
                'category_name': 'Makanan',
                'quantity': 1,
                'seen_unit_price': 15000,
                'current_unit_price': 15000,
                'line_total': 15000,
                'is_available': true,
                'is_archived': false,
                'is_listed': true,
                'price_changed': false,
              },
            ],
            'item_count': 1,
            'subtotal': 15000,
            'can_checkout': true,
          });
        }
        if (method == 'POST' && uri.path == '/v1/customer/checkout/attempts') {
          createAttemptCalls++;
          return _ok({
            'attempt_id': '11111111-1111-1111-1111-111111111111',
            'cart_version': 3,
            'payload_hash': 'hash-v3',
          }, statusCode: 201);
        }
        if (method == 'POST' && uri.path == '/v1/customer/orders') {
          submitCalls++;
          throw KcApiException.timeout();
        }
        if (method == 'GET' &&
            uri.path.startsWith('/v1/customer/orders/attempts/')) {
          checkedAttemptId = uri.pathSegments.last;
          return _ok({
            'attempt_id': checkedAttemptId,
            'status': 'committed',
            'order': {
              'id': 'ord-99',
              'order_number': 'KC-00099',
              'stall_id': 's-1',
              'stall_name': 'Kantin Bu Sari',
              'stall_block': 'Blok A',
              'customer_name': 'Budi',
              'status': 'menunggu_konfirmasi',
              'payment_status': 'belum_lunas',
              'item_count': 1,
              'item_summary': '1x Nasi Goreng',
              'total_amount': 15000,
              'created_at': DateTime.utc(2026, 11, 27, 6, 0).toIso8601String(),
              'items': const [],
              'events': const [],
            },
          });
        }
        throw KcApiException.invalidResponse(statusCode: 404);
      });

      final container = ProviderContainer(
        overrides: [kcHttpTransportProvider.overrideWithValue(transport)],
      );
      addTearDown(container.dispose);

      await container
          .read(authControllerProvider.notifier)
          .login(email: 'budi@kampus.ac.id', password: 'Password123!');
      expect(container.read(authControllerProvider).isAuthenticated, isTrue);
      await container.read(customerCartControllerProvider.notifier).loadCart();
      final cart = container.read(customerCartControllerProvider).cart;

      final ctrl = container.read(customerCheckoutControllerProvider.notifier);
      final first = await ctrl.submitCheckout(cart: cart);
      expect(first, isNull);

      final uncertain = container.read(customerCheckoutControllerProvider);
      expect(uncertain.isUncertain, isTrue);
      expect(
        uncertain.activeAttempt?.attemptId,
        '11111111-1111-1111-1111-111111111111',
      );
      expect(createAttemptCalls, 1);

      // Recovery memeriksa hasil menggunakan ID upaya yang sama
      final recovered = await ctrl.checkUncertainAttempt();
      expect(submitCalls, 1);
      expect(recovered?.summary.id, 'ord-99');
      expect(checkedAttemptId, '11111111-1111-1111-1111-111111111111');
      expect(createAttemptCalls, 1);
      await Future<void>.delayed(Duration.zero);
      final resolvedCart = container.read(customerCartControllerProvider).cart;
      expect(resolvedCart.isEmpty, isTrue);
      expect(resolvedCart.draftVersion, 4);
    },
  );

  test(
    'CustomerSearchController mengabaikan respons query lama yang tiba terlambat',
    () async {
      final firstCompleter = Completer<KcHttpResponse>();

      final transport = _ScriptedTransport((method, uri, body) async {
        final q = uri.queryParameters['q'] ?? '';
        if (q == 'lama') {
          return firstCompleter.future;
        }
        if (uri.path == '/v1/catalog/stalls') {
          return _ok({
            'items': [
              {
                'id': 's-baru',
                'name': 'Kantin Baru',
                'block': 'Blok C',
                'is_open': true,
              },
            ],
            'next_cursor': null,
          });
        }
        return _ok({'items': const [], 'next_cursor': null});
      });

      final container = ProviderContainer(
        overrides: [kcHttpTransportProvider.overrideWithValue(transport)],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(customerSearchControllerProvider.notifier);
      final slowFuture = ctrl.search('lama', bearerToken: 'tok');
      await ctrl.search('baru', bearerToken: 'tok');

      // Selesaikan respons lama setelah query baru selesai
      firstCompleter.complete(
        _ok({
          'items': [
            {
              'id': 's-lama',
              'name': 'Kantin Lama',
              'block': 'Blok Z',
              'is_open': true,
            },
          ],
          'next_cursor': null,
        }),
      );
      await slowFuture;

      final state = container.read(customerSearchControllerProvider);
      expect(state.query, 'baru');
      expect(state.stalls.single.id, 's-baru');
    },
  );

  testWidgets(
    'UI-CUSTOMER-004, 005, 010, dan 011 merender blocker keranjang, tunai checkout, pengajuan Owner, dan tema',
    (WidgetTester tester) async {
      const blockedCart = CustomerCartDto(
        stall: CatalogStallDto(
          id: 's-1',
          name: 'Kantin Bu Sari',
          block: 'Blok A',
          isOpen: true,
        ),
        items: [
          CustomerCartItemDto(
            id: 'ci-1',
            menuItemId: 'm-1',
            menuName: 'Nasi Uduk',
            categoryName: 'Sarapan',
            quantity: 1,
            seenUnitPrice: 12000,
            currentUnitPrice: 14000,
            lineTotal: 14000,
            isAvailable: false,
            isArchived: false,
            isListed: true,
            priceChanged: true,
          ),
        ],
        itemCount: 1,
        subtotal: 14000,
        blockers: ['menu_unavailable', 'price_changed'],
        canCheckout: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: KcTheme.light,
          home: CartPage(
            cart: blockedCart,
            onUpdateQuantity: (_, _) {},
            onUpdateItemNote: (_, _) {},
            onUpdateGeneralNote: (_) {},
            onAcknowledgePrices: () {},
            onProceedCheckout: () {},
          ),
        ),
      );
      // Item Habis tidak di-auto-delete & tetap tampil dengan peringatan
      expect(find.text('Nasi Uduk'), findsOneWidget);
      expect(find.text('Habis'), findsOneWidget);
      expect(find.text('Harga berubah'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: KcTheme.light,
          home: CheckoutPage(
            cart: blockedCart,
            checkoutState: const CustomerCheckoutState(isOffline: true),
            onSubmitOrder: () {},
            onCheckUncertainAttempt: () {},
          ),
        ),
      );
      expect(find.text('Ambil langsung di kantin'), findsOneWidget);
      expect(find.text('Bayar tunai saat mengambil makanan'), findsOneWidget);
      expect(find.text('Kirim Pesanan'), findsOneWidget);

      const account = AuthAccountDto(
        id: 'u-1',
        email: 'budi@kampus.ac.id',
        role: KcAccountRole.customer,
        displayName: 'Budi',
        hasPhoto: true,
        canManageCredentials: false,
        profileComplete: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: KcTheme.light,
          home: OwnerApplicationPage(
            account: account,
            applicationState: CustomerOwnerApplicationState(
              data: OwnerApplicationStateDto(
                activeOrderIndicator: false,
                latestApplication: OwnerApplicationDto(
                  id: 'app-1',
                  plannedStallName: 'Kantin Budi',
                  plannedLocation: 'Blok C',
                  reason: 'Ingin jualan',
                  status: OwnerApplicationStatus.rejected,
                  rejectionReason: 'Masih ada pesanan aktif',
                  createdAt: DateTime.utc(2026, 11, 20),
                ),
              ),
            ),
            onSubmit:
                ({
                  required plannedStallName,
                  required plannedLocation,
                  required reason,
                }) async => true,
          ),
        ),
      );
      expect(find.text('Ditolak'), findsOneWidget);
      expect(
        find.text('Alasan penolakan: Masih ada pesanan aktif'),
        findsOneWidget,
      );

      ThemeMode selectedMode = ThemeMode.system;
      await tester.pumpWidget(
        MaterialApp(
          theme: KcTheme.dark,
          home: EditProfileSettingsPage(
            account: account,
            themeMode: selectedMode,
            initialSection: ProfileSettingsSection.settings,
            onThemeModeChanged: (m) => selectedMode = m,
          ),
        ),
      );
      await tester.tap(find.text('Mode Gelap'));
      await tester.pump();
      expect(selectedMode, ThemeMode.dark);
    },
  );

  test(
    'CustomerCartController optimistic stepper: ketukan + 3x instan, gabung 1 request debounced, flush instan, guard ORDER-009, dan rollback saat gagal',
    () async {
      const stallA = CatalogStallDto(
        id: 's-1',
        name: 'Kantin Bu Sari',
        block: 'Blok A',
        isOpen: true,
      );
      const stallB = CatalogStallDto(
        id: 's-2',
        name: 'Warung Pak Budi',
        block: 'Blok B',
        isOpen: true,
      );
      const menuA = CatalogMenuItemDto(
        id: 'm-1',
        stallId: 's-1',
        name: 'Nasi Goreng',
        categoryName: 'Makanan Berat',
        price: 15000,
        isAvailable: true,
      );
      const menuB = CatalogMenuItemDto(
        id: 'm-2',
        stallId: 's-2',
        name: 'Soto Ayam',
        categoryName: 'Makanan Berat',
        price: 16000,
        isAvailable: true,
      );

      var addCalls = 0;
      var lastAddQty = 0;
      var updateCalls = 0;
      var failNextUpdate = false;

      Map<String, Object?> cartJson(int qty) => {
        'stall': {
          'id': 's-1',
          'name': 'Kantin Bu Sari',
          'block': 'Blok A',
          'is_open': true,
          'is_listed': true,
          'owner_active': true,
        },
        'draft_version': 2,
        'item_count': qty,
        'seen_subtotal': 15000 * qty,
        'subtotal': 15000 * qty,
        'blockers': const <String>[],
        'can_checkout': qty > 0,
        'items': qty <= 0
            ? const <Object>[]
            : [
                {
                  'id': 'ci-1',
                  'menu_item_id': 'm-1',
                  'menu_name': 'Nasi Goreng',
                  'category_name': 'Makanan Berat',
                  'quantity': qty,
                  'seen_unit_price': 15000,
                  'current_unit_price': 15000,
                  'line_total': 15000 * qty,
                  'is_available': true,
                  'is_archived': false,
                  'is_listed': true,
                  'price_changed': false,
                },
              ],
      };

      final transport = _ScriptedTransport((method, uri, body) async {
        final payload = body == null || body.isEmpty
            ? const <String, Object?>{}
            : Map<String, Object?>.from(
                jsonDecode(utf8.decode(body)) as Map<dynamic, dynamic>,
              );
        if (method == 'POST' && uri.path.endsWith('/customer/cart/items')) {
          addCalls++;
          lastAddQty = (payload['quantity'] as num?)?.toInt() ?? 0;
          return _ok(cartJson(lastAddQty));
        }
        if (method == 'PUT' && uri.path.endsWith('/customer/cart/items/ci-1')) {
          updateCalls++;
          if (failNextUpdate) {
            return KcHttpResponse(
              statusCode: 409,
              headers: const {'content-type': 'application/json'},
              bodyBytes: Uint8List.fromList(
                utf8.encode(
                  jsonEncode({
                    'success': false,
                    'error': {
                      'code': 'MENU_UNAVAILABLE',
                      'message': 'Menu sedang habis.',
                    },
                  }),
                ),
              ),
            );
          }
          final nextQty = (payload['quantity'] as num?)?.toInt() ?? 1;
          return _ok(cartJson(nextQty));
        }
        throw StateError('Unexpected request: $method $uri');
      });

      final container = ProviderContainer(
        overrides: [
          kcHttpTransportProvider.overrideWithValue(transport),
          customerCartSyncDebounceProvider.overrideWithValue(
            const Duration(milliseconds: 60),
          ),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(customerCartControllerProvider.notifier);

      // 1. Tap + 3x cepat: state lokal langsung 1 -> 2 -> 3 tanpa blocking spinner
      ctrl.adjustMenuQuantityOptimistic(
        stall: stallA,
        menu: menuA,
        delta: 1,
        bearerToken: 'tok',
      );
      expect(
        container
            .read(customerCartControllerProvider)
            .cart
            .quantityForMenu('m-1'),
        1,
      );
      expect(
        container.read(customerCartControllerProvider).mutatingMenuIds,
        isEmpty,
      );

      ctrl.adjustMenuQuantityOptimistic(
        stall: stallA,
        menu: menuA,
        delta: 1,
        bearerToken: 'tok',
      );
      expect(
        container
            .read(customerCartControllerProvider)
            .cart
            .quantityForMenu('m-1'),
        2,
      );

      ctrl.adjustMenuQuantityOptimistic(
        stall: stallA,
        menu: menuA,
        delta: 1,
        bearerToken: 'tok',
      );
      expect(
        container
            .read(customerCartControllerProvider)
            .cart
            .quantityForMenu('m-1'),
        3,
      );
      // Belum ada request dikirim selama masa debounce
      expect(addCalls, 0);

      // Tunggu debounce selesai -> hanya 1 request dengan quantity: 3
      await Future<void>.delayed(const Duration(milliseconds: 110));
      expect(addCalls, 1);
      expect(lastAddQty, 3);
      expect(
        container
            .read(customerCartControllerProvider)
            .cart
            .quantityForMenu('m-1'),
        3,
      );
      expect(
        container.read(customerCartControllerProvider).hasPendingSync,
        isFalse,
      );

      // 2. Guard ORDER-009: kantin berbeda TIDAK mengubah state lokal
      final diffStallOutcome = ctrl.adjustMenuQuantityOptimistic(
        stall: stallB,
        menu: menuB,
        delta: 1,
        bearerToken: 'tok',
      );
      expect(
        diffStallOutcome.status,
        CartAddStatus.requiresReplaceConfirmation,
      );
      expect(
        container.read(customerCartControllerProvider).cart.stall?.id,
        's-1',
      );
      expect(
        container
            .read(customerCartControllerProvider)
            .cart
            .quantityForMenu('m-1'),
        3,
      );

      // 3. Rollback aman saat backend gagal (409 MENU_UNAVAILABLE)
      failNextUpdate = true;
      ctrl.adjustMenuQuantityOptimistic(
        stall: stallA,
        menu: menuA,
        delta: 1,
        bearerToken: 'tok',
      );
      ctrl.adjustMenuQuantityOptimistic(
        stall: stallA,
        menu: menuA,
        delta: 1,
        bearerToken: 'tok',
      );
      // Instan menjadi 5 secara optimistic
      expect(
        container
            .read(customerCartControllerProvider)
            .cart
            .quantityForMenu('m-1'),
        5,
      );
      // Flush segera (simulasi klik ikon Keranjang) -> gagal & rollback ke 3
      await ctrl.flushPendingSyncs(bearerToken: 'tok');
      expect(updateCalls, 1);
      final rolledBack = container.read(customerCartControllerProvider);
      expect(rolledBack.cart.quantityForMenu('m-1'), 3);
      expect(rolledBack.syncErrorId, 1);
      expect(rolledBack.syncErrorMessage, 'Menu sedang habis.');
      expect(rolledBack.hasPendingSync, isFalse);
    },
  );

  test(
    'CustomerSearchController: searchDebounced menggabungkan ketikan cepat dan mengabaikan respons lama (stale-response guard)',
    () async {
      final stallQueries = <String>[];
      final menuQueries = <String>[];
      final slowOldStalls = Completer<KcHttpResponse>();
      final slowOldMenus = Completer<KcHttpResponse>();

      final transport = _ScriptedTransport((method, uri, body) async {
        final q = uri.queryParameters['q'] ?? '';
        if (uri.path.endsWith('/catalog/stalls')) {
          stallQueries.add(q);
          if (q == 'lama') return slowOldStalls.future;
          return _ok({
            'items': [
              {
                'id': 's-$q',
                'name': 'Kantin $q',
                'block': 'Blok A',
                'is_open': true,
                'is_listed': true,
              },
            ],
          });
        }
        if (uri.path.endsWith('/catalog/menu')) {
          menuQueries.add(q);
          if (q == 'lama') return slowOldMenus.future;
          return _ok({
            'items': [
              {
                'id': 'm-$q',
                'stall_id': 's-$q',
                'name': 'Menu $q',
                'category_name': 'Makanan',
                'price': 15000,
                'is_available': true,
                'is_listed': true,
              },
            ],
          });
        }
        throw StateError('Unexpected $method $uri');
      });

      final container = ProviderContainer(
        overrides: [
          kcHttpTransportProvider.overrideWithValue(transport),
          customerSearchDebounceProvider.overrideWithValue(
            const Duration(milliseconds: 40),
          ),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(customerSearchControllerProvider.notifier);

      // 1. Ketikan cepat di-debounce menjadi 1 request saja.
      ctrl.searchDebounced('n', bearerToken: 'tok');
      ctrl.searchDebounced('na', bearerToken: 'tok');
      ctrl.searchDebounced('nas', bearerToken: 'tok');
      expect(stallQueries, isEmpty);
      expect(menuQueries, isEmpty);

      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(stallQueries, ['nas']);
      expect(menuQueries, ['nas']);
      expect(
        container.read(customerSearchControllerProvider).menus.single.name,
        'Menu nas',
      );

      // 2. Respons query lama yang selesai belakangan HARUS diabaikan.
      final oldFuture = ctrl.search('lama', bearerToken: 'tok');
      await ctrl.search('baru', bearerToken: 'tok');
      expect(
        container.read(customerSearchControllerProvider).menus.single.name,
        'Menu baru',
      );

      slowOldStalls.complete(
        _ok({
          'items': [
            {
              'id': 's-lama',
              'name': 'Kantin lama',
              'block': 'Blok Z',
              'is_open': true,
              'is_listed': true,
            },
          ],
        }),
      );
      slowOldMenus.complete(
        _ok({
          'items': [
            {
              'id': 'm-lama',
              'stall_id': 's-lama',
              'name': 'Menu lama',
              'category_name': 'Makanan',
              'price': 10000,
              'is_available': true,
              'is_listed': true,
            },
          ],
        }),
      );
      await oldFuture;

      final finalState = container.read(customerSearchControllerProvider);
      expect(finalState.query, 'baru');
      expect(finalState.stalls.single.name, 'Kantin baru');
      expect(finalState.menus.single.name, 'Menu baru');
    },
  );

  test(
    'CustomerCartController: adjustCartItemQuantityOptimistic menargetkan itemId spesifik, debounce, dan rollback aman pada error',
    () async {
      var plainQty = 1;
      var noteQty = 1;
      var updateCalls = 0;
      String? lastUpdatedItemId;
      int? lastUpdatedQty;
      var failNextUpdate = false;

      Map<String, Object?> cartPayload() => {
        'stall': {
          'id': 's-1',
          'name': 'Kantin Bu Sari',
          'block': 'Blok A',
          'is_open': true,
          'is_listed': true,
        },
        'items': [
          {
            'id': 'ci-plain',
            'menu_item_id': 'm-1',
            'menu_name': 'Nasi Goreng',
            'category_name': 'Makanan',
            'quantity': plainQty,
            'seen_unit_price': 15000,
            'current_unit_price': 15000,
            'line_total': 15000 * plainQty,
            'is_available': true,
            'is_archived': false,
            'is_listed': true,
            'price_changed': false,
          },
          {
            'id': 'ci-note',
            'menu_item_id': 'm-1',
            'menu_name': 'Nasi Goreng',
            'category_name': 'Makanan',
            'quantity': noteQty,
            'seen_unit_price': 15000,
            'current_unit_price': 15000,
            'line_total': 15000 * noteQty,
            'item_note': 'Pedas',
            'is_available': true,
            'is_archived': false,
            'is_listed': true,
            'price_changed': false,
          },
        ],
        'total_amount': 15000 * (plainQty + noteQty),
        'total_quantity': plainQty + noteQty,
        'can_checkout': true,
      };

      final transport = _ScriptedTransport((method, uri, body) async {
        if (method == 'GET' && uri.path.endsWith('/customer/cart')) {
          return _ok(cartPayload());
        }
        if (method == 'PUT' && uri.path.contains('/customer/cart/items/')) {
          updateCalls++;
          lastUpdatedItemId = uri.pathSegments.last;
          final decoded =
              jsonDecode(utf8.decode(body!)) as Map<String, dynamic>;
          lastUpdatedQty = decoded['quantity'] as int;
          if (failNextUpdate) {
            failNextUpdate = false;
            return KcHttpResponse(
              statusCode: 409,
              headers: const {'content-type': 'application/json'},
              bodyBytes: Uint8List.fromList(
                utf8.encode(
                  jsonEncode({
                    'success': false,
                    'error': {
                      'code': 'MENU_UNAVAILABLE',
                      'message': 'Menu tidak tersedia.',
                    },
                  }),
                ),
              ),
            );
          }
          if (lastUpdatedItemId == 'ci-note') {
            noteQty = lastUpdatedQty!;
          }
          return _ok(cartPayload());
        }
        throw StateError('Unexpected $method $uri');
      });

      final container = ProviderContainer(
        overrides: [
          kcHttpTransportProvider.overrideWithValue(transport),
          customerCartSyncDebounceProvider.overrideWithValue(
            const Duration(milliseconds: 40),
          ),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(customerCartControllerProvider.notifier);
      await ctrl.loadCart(bearerToken: 'tok');

      // 1. Tap + 2x cepat pada ci-note: hanya ci-note yang berubah 1 -> 2 -> 3
      ctrl.adjustCartItemQuantityOptimistic(
        itemId: 'ci-note',
        delta: 1,
        bearerToken: 'tok',
      );
      ctrl.adjustCartItemQuantityOptimistic(
        itemId: 'ci-note',
        delta: 1,
        bearerToken: 'tok',
      );

      final midItems = container
          .read(customerCartControllerProvider)
          .cart
          .items;
      expect(midItems.firstWhere((e) => e.id == 'ci-plain').quantity, 1);
      expect(midItems.firstWhere((e) => e.id == 'ci-note').quantity, 3);
      expect(updateCalls, 0);

      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(updateCalls, 1);
      expect(lastUpdatedItemId, 'ci-note');
      expect(lastUpdatedQty, 3);
      expect(
        container
            .read(customerCartControllerProvider)
            .cart
            .items
            .firstWhere((e) => e.id == 'ci-note')
            .quantity,
        3,
      );

      // 2. Error backend saat flush -> rollback hanya ci-note ke 3, ci-plain tetap 1
      failNextUpdate = true;
      ctrl.adjustCartItemQuantityOptimistic(
        itemId: 'ci-note',
        delta: 1,
        bearerToken: 'tok',
      );
      expect(
        container
            .read(customerCartControllerProvider)
            .cart
            .items
            .firstWhere((e) => e.id == 'ci-note')
            .quantity,
        4,
      );

      await ctrl.flushPendingSyncs(bearerToken: 'tok');
      final rolledBack = container.read(customerCartControllerProvider);
      expect(
        rolledBack.cart.items.firstWhere((e) => e.id == 'ci-plain').quantity,
        1,
      );
      expect(
        rolledBack.cart.items.firstWhere((e) => e.id == 'ci-note').quantity,
        3,
      );
      expect(rolledBack.syncErrorMessage, 'Menu tidak tersedia.');
      expect(rolledBack.hasPendingSync, isFalse);
    },
  );
}
