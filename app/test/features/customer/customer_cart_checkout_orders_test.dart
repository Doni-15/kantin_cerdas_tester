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
      const cart = CustomerCartDto(
        stall: CatalogStallDto(
          id: 's-1',
          name: 'Kantin Bu Sari',
          block: 'Blok A',
          isOpen: true,
        ),
        draftVersion: 3,
        items: [
          CustomerCartItemDto(
            id: 'ci-1',
            menuItemId: 'm-1',
            menuName: 'Nasi Goreng',
            categoryName: 'Makanan',
            quantity: 1,
            seenUnitPrice: 15000,
            currentUnitPrice: 15000,
            lineTotal: 15000,
            isAvailable: true,
            isArchived: false,
            isListed: true,
            priceChanged: false,
          ),
        ],
        itemCount: 1,
        subtotal: 15000,
        canCheckout: true,
      );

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
}
