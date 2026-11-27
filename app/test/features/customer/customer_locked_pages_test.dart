import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/customer_home_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/stall_detail_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/widgets/customer_bottom_nav.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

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
}
