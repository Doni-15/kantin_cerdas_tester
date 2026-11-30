import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/features/customer/application/customer_controllers.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/customer_home_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/stall_detail_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/widgets/compact_menu_card.dart';
import 'package:kantin_cerdas/features/customer/presentation/widgets/customer_bottom_nav.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

class _TestCartTransport implements KcHttpTransport {
  _TestCartTransport(this._handler);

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

Widget _app(Widget child, {ThemeData? theme}) {
  return MaterialApp(theme: theme ?? KcTheme.light, home: child);
}

void main() {
  testWidgets(
    'Shell Customer memiliki BottomAppBar notched, FAB robot centerDocked tanpa teks visual, dan 4 tab',
    (WidgetTester tester) async {
      var assistantTapped = 0;
      CustomerRootTab? selectedTab;

      await tester.pumpWidget(
        _app(
          CustomerRootScaffold(
            currentTab: CustomerRootTab.home,
            onSelectTab: (tab) => selectedTab = tab,
            onOpenAssistant: () => assistantTapped++,
            body: const SizedBox.shrink(),
          ),
        ),
      );

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(
        scaffold.floatingActionButtonLocation,
        FloatingActionButtonLocation.centerDocked,
      );

      final bottomAppBar = tester.widget<BottomAppBar>(
        find.byType(BottomAppBar),
      );
      expect(bottomAppBar.shape, isA<CircularNotchedRectangle>());

      final fabFinder = find.byType(FloatingActionButton);
      expect(fabFinder, findsOneWidget);
      expect(
        find.descendant(
          of: fabFinder,
          matching: find.byIcon(Icons.smart_toy_rounded),
        ),
        findsOneWidget,
      );
      // FAB robot tidak boleh punya label teks visual
      expect(
        find.descendant(of: fabFinder, matching: find.byType(Text)),
        findsNothing,
      );
      expect(find.bySemanticsLabel('Food Assistant'), findsWidgets);

      for (final label in ['Beranda', 'Cari', 'Pesanan', 'Profil']) {
        expect(find.text(label), findsOneWidget);
      }

      await tester.tap(fabFinder);
      await tester.tap(find.text('Pesanan'));
      await tester.pump();
      expect(assistantTapped, 1);
      expect(selectedTab, CustomerRootTab.orders);
    },
  );

  testWidgets(
    'UI-CUSTOMER-001 (LOCKED): header tunggal, tanpa judul Kantin Cerdas/ikon Profil/universitas, '
    'filter Semua/Buka/Tutup, dan Kantin Tutup tetap bisa dibuka',
    (WidgetTester tester) async {
      CatalogStallDto? openedStall;
      final stalls = [
        const CatalogStallDto(
          id: 's-1',
          name: 'Kantin Bu Sari',
          block: 'Blok A',
          isOpen: true,
        ),
        const CatalogStallDto(
          id: 's-2',
          name: 'Warung Pak Budi',
          block: 'Blok B',
          isOpen: false,
        ),
      ];

      for (final theme in [KcTheme.light, KcTheme.dark]) {
        await tester.pumpWidget(
          _app(
            Scaffold(
              body: CustomerHomePage(
                stalls: stalls,
                selectedFilter: CustomerStallFilter.all,
                cartItemCount: 2,
                onSelectFilter: (_) {},
                onOpenStall: (s) => openedStall = s,
                onOpenCart: () {},
                onOpenSearch: (_) {},
              ),
            ),
            theme: theme,
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Mau makan apa hari ini?'), findsOneWidget);
        expect(find.text('Kantin Cerdas'), findsNothing);
        expect(find.byIcon(Icons.person_outline_rounded), findsNothing);
        expect(find.textContaining('Universitas'), findsNothing);
        expect(find.text('Cari makanan atau kantin...'), findsOneWidget);
        expect(find.text('Jelajahi Kantin'), findsOneWidget);
        expect(find.text('Semua'), findsOneWidget);
        expect(find.text('Buka'), findsWidgets);
        expect(find.text('Tutup'), findsWidgets);
      }

      // Kantin Tutup tetap bisa diketuk untuk membuka Detail Kantin
      await tester.tap(find.text('Warung Pak Budi'));
      await tester.pump();
      expect(openedStall?.id, 's-2');
    },
  );

  testWidgets(
    'UI-CUSTOMER-002 (LOCKED): tanpa bottom nav, bedakan Owner nonaktif vs Tutup, '
    'menu Habis tombol Tambah disabled, menu arsip tidak tampil, pencarian lokal',
    (WidgetTester tester) async {
      final detail = CustomerStallDetailDto(
        stall: const CatalogStallDto(
          id: 's-1',
          name: 'Kantin Bu Sari',
          block: 'Blok A',
          isOpen: true,
          ownerActive: false,
        ),
        schedules: const [
          StallScheduleDto(
            dayOfWeek: 1,
            isOpenDay: true,
            openTime: '08:00',
            closeTime: '16:00',
          ),
        ],
        categories: const [
          StallCategoryDto(id: 'c-1', name: 'Makanan Berat'),
          StallCategoryDto(id: 'c-2', name: 'Minuman'),
        ],
        menus: const [
          CatalogMenuItemDto(
            id: 'm-1',
            stallId: 's-1',
            name: 'Nasi Goreng',
            categoryName: 'Makanan Berat',
            price: 15000,
            isAvailable: true,
            isListed: true,
          ),
          CatalogMenuItemDto(
            id: 'm-2',
            stallId: 's-1',
            name: 'Es Teh Manis',
            categoryName: 'Minuman',
            price: 5000,
            isAvailable: false,
            isListed: true,
          ),
          CatalogMenuItemDto(
            id: 'm-3',
            stallId: 's-1',
            name: 'Menu Arsip Lama',
            categoryName: 'Makanan Berat',
            price: 12000,
            isAvailable: true,
            isListed: false,
          ),
        ],
      );

      await tester.pumpWidget(
        _app(
          StallDetailPage(
            detail: detail,
            onOpenCart: () {},
            onOpenMenu: (_) {},
            onAddMenu: (_) {},
          ),
        ),
      );

      expect(find.byType(BottomAppBar), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);

      // Owner nonaktif dibedakan jelas tanpa menimpa status Buka
      expect(find.text('Buka'), findsOneWidget);
      expect(
        find.text('Kantin sementara tidak menerima pesanan'),
        findsOneWidget,
      );

      // Menu arsip tidak tampil di katalog aktif
      expect(find.text('Menu Arsip Lama'), findsNothing);
      expect(find.text('Nasi Goreng'), findsOneWidget);
      expect(find.text('Es Teh Manis'), findsOneWidget);

      // Karena Owner nonaktif & Es Teh Habis, tombol Tambah disabled
      for (final btn in tester.widgetList<OutlinedButton>(
        find.byType(OutlinedButton),
      )) {
        expect(btn.onPressed, isNull);
      }

      // Pencarian lokal hanya di dalam kantin ini
      await tester.enterText(find.byType(TextField), 'Nasi');
      await tester.pump();
      expect(find.text('Nasi Goreng'), findsOneWidget);
      expect(find.text('Es Teh Manis'), findsNothing);
    },
  );

  testWidgets(
    'UI-CUSTOMER-002 inline stepper: Tambah -> - 1 + -> + jadi 2 -> - dari 1 kembali ke Tambah, menu Habis tetap disabled',
    (WidgetTester tester) async {
      const stall = CatalogStallDto(
        id: 's-1',
        name: 'Kantin Bu Sari',
        block: 'Blok A',
        description: 'Aneka masakan rumahan hangat setiap hari.',
        isOpen: true,
        ownerActive: true,
      );
      const detail = CustomerStallDetailDto(
        stall: stall,
        schedules: [
          StallScheduleDto(
            dayOfWeek: 1,
            isOpenDay: true,
            openTime: '08:00',
            closeTime: '16:00',
          ),
        ],
        categories: [
          StallCategoryDto(id: 'c-1', name: 'Makanan Berat'),
          StallCategoryDto(id: 'c-2', name: 'Minuman'),
        ],
        menus: [
          CatalogMenuItemDto(
            id: 'm-1',
            stallId: 's-1',
            name: 'Nasi Goreng',
            categoryName: 'Makanan Berat',
            price: 15000,
            isAvailable: true,
            isListed: true,
          ),
          CatalogMenuItemDto(
            id: 'm-2',
            stallId: 's-1',
            name: 'Es Teh Manis',
            categoryName: 'Minuman',
            price: 5000,
            isAvailable: false,
            isListed: true,
          ),
        ],
      );

      var cart = CustomerCartDto.empty();

      CustomerCartDto cartWithQty(int qty) {
        if (qty <= 0) return CustomerCartDto.empty();
        return CustomerCartDto(
          stall: stall,
          itemCount: qty,
          subtotal: 15000 * qty,
          canCheckout: true,
          items: [
            CustomerCartItemDto(
              id: 'ci-1',
              menuItemId: 'm-1',
              menuName: 'Nasi Goreng',
              categoryName: 'Makanan Berat',
              quantity: qty,
              seenUnitPrice: 15000,
              currentUnitPrice: 15000,
              lineTotal: 15000 * qty,
              isAvailable: true,
              isArchived: false,
              isListed: true,
              priceChanged: false,
            ),
          ],
        );
      }

      late StateSetter setHostState;
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) {
              setHostState = setState;
              return StallDetailPage(
                detail: detail,
                cart: cart,
                onOpenCart: () {},
                onOpenMenu: (_) {},
                onAddMenu: (menu) {
                  setState(() {
                    cart = cartWithQty(1);
                  });
                },
                onIncrementMenu: (menu) {
                  setState(() {
                    cart = cartWithQty(cart.quantityForMenu(menu.id) + 1);
                  });
                },
                onDecrementMenu: (menu) {
                  setState(() {
                    cart = cartWithQty(cart.quantityForMenu(menu.id) - 1);
                  });
                },
              );
            },
          ),
        ),
      );

      // Header tidak mengulang judul nama kantin dua kali (cukup di AppBar)
      expect(find.text('Kantin Bu Sari'), findsOneWidget);
      // Status Tersedia tidak lagi memenuhi kartu dengan badge ramai; Habis tetap jelas
      expect(find.text('Tersedia'), findsNothing);
      expect(find.text('Habis'), findsOneWidget);

      // Awalnya kedua menu menampilkan tombol Tambah (Es Teh Habis disabled)
      final initialButtons = tester
          .widgetList<OutlinedButton>(find.byType(OutlinedButton))
          .toList();
      expect(initialButtons.length, 2);
      expect(initialButtons[0].onPressed, isNotNull);
      expect(initialButtons[1].onPressed, isNull);

      // Tap Tambah pada Nasi Goreng -> berubah menjadi stepper - 1 +
      await tester.tap(find.byType(OutlinedButton).first);
      await tester.pump();
      expect(find.byIcon(Icons.remove_rounded), findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(CompactMenuCard).first,
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      // Tap + -> kuantitas menjadi 2
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(CompactMenuCard).first,
          matching: find.text('2'),
        ),
        findsOneWidget,
      );

      // Tap - -> kuantitas kembali ke 1
      await tester.tap(find.byIcon(Icons.remove_rounded));
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(CompactMenuCard).first,
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      // Tap - dari 1 -> item terhapus dan kembali ke tombol Tambah
      await tester.tap(find.byIcon(Icons.remove_rounded));
      await tester.pump();
      expect(find.byIcon(Icons.remove_rounded), findsNothing);
      expect(find.byIcon(Icons.add_rounded), findsNothing);
      expect(find.text('Tambah'), findsNWidgets(2));

      // Jika keranjang berisi kantin lain (ORDER-009), tetap tampil tombol Tambah
      setHostState(() {
        cart = const CustomerCartDto(
          stall: CatalogStallDto(
            id: 's-lain',
            name: 'Kantin Lain',
            block: 'Blok C',
            isOpen: true,
          ),
          itemCount: 3,
          items: [
            CustomerCartItemDto(
              id: 'ci-other',
              menuItemId: 'm-1',
              menuName: 'Nasi Goreng',
              categoryName: 'Makanan Berat',
              quantity: 3,
              seenUnitPrice: 15000,
              currentUnitPrice: 15000,
              lineTotal: 45000,
              isAvailable: true,
              isArchived: false,
              isListed: true,
              priceChanged: false,
            ),
          ],
        );
      });
      await tester.pump();
      expect(find.byIcon(Icons.remove_rounded), findsNothing);
      expect(find.text('Tambah'), findsNWidgets(2));
    },
  );

  testWidgets(
    'UI-CUSTOMER-002: multi-baris catatan sama menjumlahkan qty, in-flight mengunci kontrol, aman 320dp 1.5x Light/Dark',
    (WidgetTester tester) async {
      const stall = CatalogStallDto(
        id: 's-1',
        name: 'Kantin Bu Sari',
        block: 'Blok A',
        isOpen: true,
      );
      const detail = CustomerStallDetailDto(
        stall: stall,
        schedules: [],
        categories: [StallCategoryDto(id: 'c-1', name: 'Makanan')],
        menus: [
          CatalogMenuItemDto(
            id: 'm-1',
            stallId: 's-1',
            name: 'Ayam Geprek Sambal Ijo Spesial',
            categoryName: 'Makanan',
            description: 'Nasi hangat dengan ayam geprek renyah.',
            price: 18000,
            isAvailable: true,
          ),
        ],
      );
      const multiLineCart = CustomerCartDto(
        stall: stall,
        itemCount: 3,
        items: [
          CustomerCartItemDto(
            id: 'ci-note',
            menuItemId: 'm-1',
            menuName: 'Ayam Geprek Sambal Ijo Spesial',
            categoryName: 'Makanan',
            quantity: 2,
            seenUnitPrice: 18000,
            currentUnitPrice: 18000,
            lineTotal: 36000,
            itemNote: 'Sambal dipisah',
            isAvailable: true,
            isArchived: false,
            isListed: true,
            priceChanged: false,
          ),
          CustomerCartItemDto(
            id: 'ci-plain',
            menuItemId: 'm-1',
            menuName: 'Ayam Geprek Sambal Ijo Spesial',
            categoryName: 'Makanan',
            quantity: 1,
            seenUnitPrice: 18000,
            currentUnitPrice: 18000,
            lineTotal: 18000,
            isAvailable: true,
            isArchived: false,
            isListed: true,
            priceChanged: false,
          ),
        ],
      );

      // Verifikasi helper target pengurangan memprioritaskan baris tanpa catatan
      expect(multiLineCart.quantityForMenu('m-1'), 3);
      expect(multiLineCart.decrementTargetForMenu('m-1')?.id, 'ci-plain');

      var tapCount = 0;
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      for (final theme in [KcTheme.light, KcTheme.dark]) {
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(1.5),
            ),
            child: _app(
              StallDetailPage(
                detail: detail,
                cart: multiLineCart,
                mutatingMenuIds: const {'m-1'},
                onOpenCart: () {},
                onOpenMenu: (_) {},
                onAddMenu: (_) => tapCount++,
                onIncrementMenu: (_) => tapCount++,
                onDecrementMenu: (_) => tapCount++,
              ),
              theme: theme,
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        // Saat mutasi in-flight, kontrol disabled dan menampilkan spinner mikro
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        await tester.tap(find.byIcon(Icons.add_rounded));
        await tester.tap(find.byIcon(Icons.remove_rounded));
        await tester.pump();
        expect(tapCount, 0);
      }
    },
  );

  testWidgets(
    'UI-CUSTOMER-002 optimistic stepper widget: ketukan cepat + tanpa spinner, coalesce 1 request, rollback saat gagal, dan deskripsi header full-width',
    (WidgetTester tester) async {
      const stall = CatalogStallDto(
        id: 's-1',
        name: 'Kantin Bu Sari',
        block: 'Blok A · Lantai 1',
        description:
            'Aneka masakan rumahan hangat dan minuman segar setiap hari kuliah.',
        isOpen: true,
      );
      const detail = CustomerStallDetailDto(
        stall: stall,
        schedules: [
          StallScheduleDto(
            dayOfWeek: 1,
            isOpenDay: true,
            openTime: '08:00',
            closeTime: '16:00',
          ),
        ],
        categories: [StallCategoryDto(id: 'c-1', name: 'Makanan Berat')],
        menus: [
          CatalogMenuItemDto(
            id: 'm-1',
            stallId: 's-1',
            name: 'Nasi Goreng',
            categoryName: 'Makanan Berat',
            price: 15000,
            isAvailable: true,
          ),
        ],
      );

      var postCalls = 0;
      var failSync = false;
      final transport = _TestCartTransport((method, uri, body) async {
        if (method == 'POST' && uri.path.endsWith('/customer/cart/items')) {
          postCalls++;
          if (failSync) {
            return KcHttpResponse(
              statusCode: 500,
              headers: const {'content-type': 'application/json'},
              bodyBytes: Uint8List.fromList(
                utf8.encode(
                  jsonEncode({
                    'success': false,
                    'error': {
                      'code': 'INTERNAL_ERROR',
                      'message': 'Koneksi bermasalah.',
                    },
                  }),
                ),
              ),
            );
          }
          final map = Map<String, Object?>.from(
            jsonDecode(utf8.decode(body!)) as Map<dynamic, dynamic>,
          );
          final qty = (map['quantity'] as num).toInt();
          return KcHttpResponse(
            statusCode: 200,
            headers: const {'content-type': 'application/json'},
            bodyBytes: Uint8List.fromList(
              utf8.encode(
                jsonEncode({
                  'success': true,
                  'data': {
                    'stall': {
                      'id': 's-1',
                      'name': 'Kantin Bu Sari',
                      'block': 'Blok A · Lantai 1',
                      'is_open': true,
                      'is_listed': true,
                      'owner_active': true,
                    },
                    'draft_version': 2,
                    'item_count': qty,
                    'seen_subtotal': 15000 * qty,
                    'subtotal': 15000 * qty,
                    'blockers': const <String>[],
                    'can_checkout': true,
                    'items': [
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
                  },
                }),
              ),
            ),
          );
        }
        throw StateError('Unexpected $method $uri');
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            kcHttpTransportProvider.overrideWithValue(transport),
            customerCartSyncDebounceProvider.overrideWithValue(
              const Duration(milliseconds: 350),
            ),
          ],
          child: _app(
            Consumer(
              builder: (context, ref, _) {
                final cartState = ref.watch(customerCartControllerProvider);
                final cartCtrl = ref.read(
                  customerCartControllerProvider.notifier,
                );
                return StallDetailPage(
                  detail: detail,
                  cart: cartState.cart,
                  mutatingMenuIds: cartState.mutatingMenuIds,
                  isCartMutating: cartState.isMutating,
                  onOpenCart: () {},
                  onOpenMenu: (_) {},
                  onAddMenu: (menu) => cartCtrl.adjustMenuQuantityOptimistic(
                    stall: detail.stall,
                    menu: menu,
                    delta: 1,
                    bearerToken: 'tok',
                  ),
                  onIncrementMenu: (menu) =>
                      cartCtrl.adjustMenuQuantityOptimistic(
                        stall: detail.stall,
                        menu: menu,
                        delta: 1,
                        bearerToken: 'tok',
                      ),
                  onDecrementMenu: (menu) =>
                      cartCtrl.adjustMenuQuantityOptimistic(
                        stall: detail.stall,
                        menu: menu,
                        delta: -1,
                        bearerToken: 'tok',
                      ),
                );
              },
            ),
          ),
        ),
      );

      // Verifikasi deskripsi kantin full-width di bawah & rata kiri sejajar tepi foto toko
      final photoTopLeft = tester.getTopLeft(
        find.byIcon(Icons.storefront_outlined),
      );
      final photoBottomLeft = tester.getBottomLeft(
        find.byIcon(Icons.storefront_outlined),
      );
      final descTopLeft = tester.getTopLeft(find.text(stall.description));
      expect(descTopLeft.dx, photoTopLeft.dx);
      expect(descTopLeft.dy, greaterThan(photoBottomLeft.dy));

      // Ketuk Tambah -> + -> + cepat: angka langsung 1 -> 2 -> 3 tanpa spinner
      await tester.tap(find.text('Tambah'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        find.descendant(
          of: find.byType(CompactMenuCard).first,
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        find.descendant(
          of: find.byType(CompactMenuCard).first,
          matching: find.text('2'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        find.descendant(
          of: find.byType(CompactMenuCard).first,
          matching: find.text('3'),
        ),
        findsOneWidget,
      );
      expect(postCalls, 0);

      // Lewati jeda debounce 350ms -> hanya 1 panggilan POST tersinkronisasi
      await tester.pump(const Duration(milliseconds: 360));
      expect(postCalls, 1);
      expect(
        find.descendant(
          of: find.byType(CompactMenuCard).first,
          matching: find.text('3'),
        ),
        findsOneWidget,
      );

      // Uji rollback ke Tambah (0) saat server menolak
      failSync = true;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            kcHttpTransportProvider.overrideWithValue(transport),
            customerCartSyncDebounceProvider.overrideWithValue(
              const Duration(milliseconds: 350),
            ),
          ],
          child: _app(
            Consumer(
              builder: (context, ref, _) {
                final cartState = ref.watch(customerCartControllerProvider);
                final cartCtrl = ref.read(
                  customerCartControllerProvider.notifier,
                );
                return StallDetailPage(
                  detail: detail,
                  cart: cartState.cart,
                  mutatingMenuIds: cartState.mutatingMenuIds,
                  isCartMutating: cartState.isMutating,
                  onOpenCart: () {},
                  onOpenMenu: (_) {},
                  onAddMenu: (menu) => cartCtrl.adjustMenuQuantityOptimistic(
                    stall: detail.stall,
                    menu: menu,
                    delta: 1,
                    bearerToken: 'tok',
                  ),
                  onIncrementMenu: (menu) =>
                      cartCtrl.adjustMenuQuantityOptimistic(
                        stall: detail.stall,
                        menu: menu,
                        delta: 1,
                        bearerToken: 'tok',
                      ),
                  onDecrementMenu: (menu) =>
                      cartCtrl.adjustMenuQuantityOptimistic(
                        stall: detail.stall,
                        menu: menu,
                        delta: -1,
                        bearerToken: 'tok',
                      ),
                );
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('Tambah'));
      await tester.pump();
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 360));
      await tester.pump();
      // Rollback otomatis mengembalikan tombol ke Tambah
      expect(find.text('Tambah'), findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsNothing);
    },
  );
}
