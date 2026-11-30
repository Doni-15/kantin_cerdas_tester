import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/features/owner/application/owner_controllers.dart';
import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_categories_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_home_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_menu_form_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_menu_list_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_stall_profile_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/widgets/owner_bottom_nav.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

class _OwnerScriptedTransport implements KcHttpTransport {
  _OwnerScriptedTransport(this._handler);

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

Widget _wrap(Widget child) => MaterialApp(theme: KcTheme.light, home: child);

OwnerStallDto _sampleStall({bool isListed = true, bool isOpen = false}) =>
    OwnerStallDto(
      id: 'stall-1',
      ownerId: 'owner-1',
      name: 'Kantin Bu Sari',
      campus: 'Universitas Nusantara',
      block: 'Gedung A Lantai 1',
      isListed: isListed,
      isOpen: isOpen,
      description: 'Masakan rumahan harian',
      waitMinutes: 10,
    );

void main() {
  group('OwnerRootScaffold (4 tab datar tanpa notch & tanpa FAB robot)', () {
    testWidgets('menampilkan 4 tab sejajar tanpa BottomAppBar/FAB robot', (
      tester,
    ) async {
      OwnerRootTab selected = OwnerRootTab.home;
      await tester.pumpWidget(
        _wrap(
          OwnerRootScaffold(
            currentTab: selected,
            onSelectTab: (tab) => selected = tab,
            body: const Center(child: Text('Konten Owner')),
          ),
        ),
      );

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(BottomAppBar), findsNothing);
      expect(find.byIcon(Icons.smart_toy_rounded), findsNothing);
      expect(find.text('Beranda'), findsOneWidget);
      expect(find.text('Pesanan'), findsOneWidget);
      expect(find.text('Menu'), findsOneWidget);
      expect(find.text('Kantin'), findsOneWidget);

      await tester.tap(find.text('Menu'));
      await tester.pumpAndSettle();
      expect(selected, OwnerRootTab.menu);
    });
  });

  group('UI-OWNER-001 OwnerHomePage', () {
    testWidgets('Owner baru menampilkan empty state Siapkan kantinmu', (
      tester,
    ) async {
      var setupTapped = false;
      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: OwnerHomePage(
              dashboardState: const OwnerDashboardState(
                dashboard: OwnerDashboardDto(),
              ),
              onOpenAccount: () {},
              onOpenStallSetup: () => setupTapped = true,
              onToggleStallOpen: (_) {},
              onOpenOrdersWithFilter: (_) {},
              onOpenOrderDetail: (_) {},
            ),
          ),
        ),
      );

      expect(find.text('Siapkan kantinmu'), findsOneWidget);
      await tester.tap(find.text('Mulai Buat Kantin'));
      await tester.pumpAndSettle();
      expect(setupTapped, isTrue);
    });

    testWidgets(
      'Kantin terbit menampilkan status Diterbitkan, tombol Buka/Tutup, ringkasan aktif, tanpa grafik pendapatan',
      (tester) async {
        bool? toggledOpen;
        await tester.pumpWidget(
          _wrap(
            Scaffold(
              body: OwnerHomePage(
                dashboardState: OwnerDashboardState(
                  dashboard: OwnerDashboardDto(
                    stall: _sampleStall(isListed: true, isOpen: false),
                    activeCounts: const OwnerActiveOrderCountsDto(
                      menungguKonfirmasi: 3,
                      diproses: 2,
                      siapDiambil: 1,
                    ),
                  ),
                ),
                onOpenAccount: () {},
                onOpenStallSetup: () {},
                onToggleStallOpen: (next) => toggledOpen = next,
                onOpenOrdersWithFilter: (_) {},
                onOpenOrderDetail: (_) {},
              ),
            ),
          ),
        );

        expect(find.text('Diterbitkan'), findsOneWidget);
        expect(find.text('Tutup'), findsOneWidget);
        expect(find.text('3'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);
        expect(find.text('1'), findsOneWidget);
        expect(find.text('Perlu Ditangani'), findsOneWidget);
        expect(find.textContaining('Pendapatan'), findsNothing);

        await tester.tap(find.text('Buka Kantin'));
        await tester.pumpAndSettle();
        expect(find.text('Buka kantin sekarang?'), findsOneWidget);

        await tester.tap(find.widgetWithText(FilledButton, 'Buka Kantin').last);
        await tester.pumpAndSettle();
        expect(toggledOpen, isTrue);
      },
    );
  });

  group('UI-OWNER-002 OwnerStallProfilePage', () {
    testWidgets(
      'memvalidasi field wajib Kampus/Universitas dan mengirim campus saat simpan',
      (tester) async {
        String? savedCampus;
        await tester.pumpWidget(
          _wrap(
            OwnerStallProfilePage(
              stall: null,
              schedules: const [],
              publishEligibility: OwnerPublishEligibilityDto.empty(),
              onSaveStall:
                  ({
                    required name,
                    required campus,
                    required block,
                    required description,
                    required waitMinutes,
                    required isNew,
                  }) async {
                    savedCampus = campus;
                    return true;
                  },
              onPublishStall: () {},
              onToggleOpen: (_) {},
            ),
          ),
        );

        expect(find.text('Kampus/Universitas *'), findsOneWidget);
        final saveButton = find.text('Simpan & Buat Kantin');
        await tester.ensureVisible(saveButton);
        await tester.tap(saveButton);
        await tester.pumpAndSettle();
        expect(find.text('Kampus/Universitas wajib diisi.'), findsOneWidget);
        expect(savedCampus, isNull);

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Contoh: Kantin Bu Sari'),
          'Kantin Mawar',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Contoh: Universitas Contoh'),
          'Universitas Negeri Contoh',
        );
        await tester.enterText(
          find.widgetWithText(
            TextFormField,
            'Contoh: Kantin Barat Blok A No. 3',
          ),
          'Blok B No. 2',
        );
        await tester.pumpAndSettle();
        await tester.drag(
          find.byType(SingleChildScrollView),
          const Offset(0, -600),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(saveButton);
        await tester.pumpAndSettle();
        await tester.tap(saveButton);
        await tester.pumpAndSettle();

        expect(savedCampus, 'Universitas Negeri Contoh');
      },
    );

    testWidgets(
      'Terbitkan Kantin nonaktif jika syarat belum terpenuhi dan aktif dengan konfirmasi saat memenuhi syarat',
      (tester) async {
        var published = false;
        await tester.pumpWidget(
          _wrap(
            OwnerStallProfilePage(
              stall: _sampleStall(isListed: false, isOpen: false),
              schedules: const [],
              publishEligibility: const OwnerPublishEligibilityDto(
                canPublish: false,
                missingProfileFields: [],
                availableMenuCount: 0,
              ),
              onSaveStall:
                  ({
                    required name,
                    required campus,
                    required block,
                    required description,
                    required waitMinutes,
                    required isNew,
                  }) async => true,
              onPublishStall: () => published = true,
              onToggleOpen: (_) {},
            ),
          ),
        );

        final publishFinder = find.widgetWithText(
          FilledButton,
          'Terbitkan Kantin',
        );
        await tester.ensureVisible(publishFinder);
        expect(tester.widget<FilledButton>(publishFinder).onPressed, isNull);

        await tester.pumpWidget(
          _wrap(
            OwnerStallProfilePage(
              stall: _sampleStall(isListed: false, isOpen: false),
              schedules: const [],
              publishEligibility: const OwnerPublishEligibilityDto(
                canPublish: true,
                missingProfileFields: [],
                availableMenuCount: 2,
              ),
              onSaveStall:
                  ({
                    required name,
                    required campus,
                    required block,
                    required description,
                    required waitMinutes,
                    required isNew,
                  }) async => true,
              onPublishStall: () => published = true,
              onToggleOpen: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(publishFinder);
        await tester.tap(publishFinder);
        await tester.pumpAndSettle();

        expect(find.text('Terbitkan kantin sekarang?'), findsOneWidget);
        expect(find.textContaining('tanpa Unpublish'), findsOneWidget);
        await tester.tap(
          find.widgetWithText(FilledButton, 'Terbitkan Kantin').last,
        );
        await tester.pumpAndSettle();
        expect(published, isTrue);
      },
    );
  });

  group('UI-OWNER-003 OwnerCategoriesPage (OWNER-004A)', () {
    testWidgets(
      'kategori kosong boleh dihapus; kategori dengan 0 aktif & 1 arsip TIDAK boleh dihapus',
      (tester) async {
        String? deletedId;
        final emptyCat = OwnerCategoryDto.fromJson(const {
          'id': 'cat-empty',
          'stall_id': 'stall-1',
          'name': 'Cemilan',
          'active_menu_count': 0,
          'archived_menu_count': 0,
          'total_menu_count': 0,
          'can_delete': true,
        });
        final archivedCat = OwnerCategoryDto.fromJson(const {
          'id': 'cat-archived',
          'stall_id': 'stall-1',
          'name': 'Minuman Lama',
          'active_menu_count': 0,
          'archived_menu_count': 1,
          'total_menu_count': 1,
          'can_delete':
              true, // Model tetap memblokir karena total_menu_count > 0
        });

        expect(emptyCat.canDelete, isTrue);
        expect(archivedCat.canDelete, isFalse);

        await tester.pumpWidget(
          _wrap(
            OwnerCategoriesPage(
              categoriesState: OwnerCategoriesState(
                items: [emptyCat, archivedCat],
              ),
              onCreateCategory: (_) async => true,
              onRenameCategory: (_, _) async => true,
              onDeleteCategory: (id) async {
                deletedId = id;
                return true;
              },
            ),
          ),
        );

        // 1. Kategori yang punya 1 menu arsip tidak menampilkan tombol Hapus Kategori
        await tester.tap(find.byTooltip('Ubah Minuman Lama'));
        await tester.pumpAndSettle();
        expect(find.text('Hapus Kategori'), findsNothing);
        expect(find.textContaining('1 menu arsip'), findsOneWidget);
        await tester.tap(find.text('Batal'));
        await tester.pumpAndSettle();

        // 2. Kategori kosong menampilkan tombol Hapus Kategori & meminta konfirmasi
        await tester.tap(find.byTooltip('Ubah Cemilan'));
        await tester.pumpAndSettle();
        expect(find.text('Hapus Kategori'), findsOneWidget);
        await tester.tap(find.text('Hapus Kategori'));
        await tester.pumpAndSettle();
        expect(find.text('Hapus kategori "Cemilan"?'), findsOneWidget);

        await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
        await tester.pumpAndSettle();
        expect(deletedId, 'cat-empty');
      },
    );

    testWidgets(
      'error state kategori tidak menampilkan 0 kategori palsu dan menyediakan tombol Coba Lagi',
      (tester) async {
        var retried = false;
        await tester.pumpWidget(
          _wrap(
            OwnerCategoriesPage(
              categoriesState: const OwnerCategoriesState(
                items: [],
                errorMessage: 'Koneksi gagal',
              ),
              onRetry: () => retried = true,
              onCreateCategory: (_) async => true,
              onRenameCategory: (_, _) async => true,
              onDeleteCategory: (_) async => true,
            ),
          ),
        );

        expect(find.text('Gagal memuat kategori'), findsOneWidget);
        expect(find.text('Koneksi gagal'), findsOneWidget);
        expect(find.text('0 kategori'), findsNothing);
        expect(find.text('Belum ada kategori'), findsNothing);

        await tester.tap(find.text('Coba Lagi'));
        await tester.pumpAndSettle();
        expect(retried, isTrue);
      },
    );

    test(
      'OwnerCategoriesController.createCategory mengabaikan double-submit saat request in-flight',
      () async {
        var createCalls = 0;
        final gate = Completer<KcHttpResponse>();

        final transport = _OwnerScriptedTransport((method, uri, body) async {
          if (method == 'POST' && uri.path.endsWith('/owner/categories')) {
            createCalls++;
            return gate.future;
          }
          if (method == 'GET' && uri.path.endsWith('/owner/categories')) {
            return KcHttpResponse(
              statusCode: 200,
              headers: const {'content-type': 'application/json'},
              bodyBytes: Uint8List.fromList(
                utf8.encode(
                  jsonEncode({
                    'success': true,
                    'data': {
                      'items': [
                        {
                          'id': 'cat-new',
                          'stall_id': 'stall-1',
                          'name': 'Minuman',
                          'active_menu_count': 0,
                          'archived_menu_count': 0,
                          'total_menu_count': 0,
                          'can_delete': true,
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

        final container = ProviderContainer(
          overrides: [kcHttpTransportProvider.overrideWithValue(transport)],
        );
        addTearDown(container.dispose);

        final ctrl = container.read(ownerCategoriesControllerProvider.notifier);
        final first = ctrl.createCategory('Minuman', bearerToken: 'tok');
        final second = await ctrl.createCategory('Minuman', bearerToken: 'tok');

        expect(second, isFalse);
        expect(createCalls, 1);

        gate.complete(
          KcHttpResponse(
            statusCode: 201,
            headers: const {'content-type': 'application/json'},
            bodyBytes: Uint8List.fromList(
              utf8.encode(
                jsonEncode({
                  'success': true,
                  'data': {
                    'id': 'cat-new',
                    'stall_id': 'stall-1',
                    'name': 'Minuman',
                    'active_menu_count': 0,
                    'archived_menu_count': 0,
                    'total_menu_count': 0,
                    'can_delete': true,
                  },
                }),
              ),
            ),
          ),
        );

        expect(await first, isTrue);
        expect(
          container.read(ownerCategoriesControllerProvider).items.single.name,
          'Minuman',
        );
      },
    );
  });

  group('UI-OWNER-004 OwnerMenuListPage & OwnerMenuFormPage (OWNER-005)', () {
    testWidgets(
      'FAB + hanya tampil pada tab Menu Aktif dan hilang di tab Arsip',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            OwnerMenuListPage(
              menusState: const OwnerMenusState(
                activeMenus: [
                  OwnerMenuDto(
                    id: 'm-1',
                    stallId: 'stall-1',
                    categoryId: 'cat-1',
                    categoryName: 'Makanan',
                    name: 'Nasi Goreng',
                    price: 15000,
                    isAvailable: true,
                    isArchived: false,
                  ),
                ],
                archivedMenus: [
                  OwnerMenuDto(
                    id: 'm-2',
                    stallId: 'stall-1',
                    categoryId: 'cat-1',
                    categoryName: 'Makanan',
                    name: 'Mie Lama',
                    price: 12000,
                    isAvailable: false,
                    isArchived: true,
                  ),
                ],
              ),
              onOpenCategories: () {},
              onOpenAddMenu: () {},
              onOpenMenuDetail: (_) {},
              onToggleAvailability: (_, _) {},
            ),
          ),
        );

        expect(find.byType(FloatingActionButton), findsOneWidget);
        await tester.tap(find.text('Arsip'));
        await tester.pumpAndSettle();
        expect(find.byType(FloatingActionButton), findsNothing);
        expect(find.text('Mie Lama'), findsOneWidget);
      },
    );

    testWidgets(
      'Detail menu arsip mendukung Pulihkan Menu dengan konfirmasi dan tanpa hapus permanen',
      (tester) async {
        var restored = false;
        await tester.pumpWidget(
          _wrap(
            OwnerMenuFormPage(
              categories: const [
                OwnerCategoryDto(
                  id: 'cat-1',
                  stallId: 'stall-1',
                  name: 'Makanan',
                ),
              ],
              existingMenu: const OwnerMenuDto(
                id: 'm-2',
                stallId: 'stall-1',
                categoryId: 'cat-1',
                categoryName: 'Makanan',
                name: 'Mie Lama',
                price: 12000,
                isAvailable: false,
                isArchived: true,
              ),
              onSave:
                  ({
                    required name,
                    required categoryId,
                    required price,
                    required isAvailable,
                    required description,
                  }) async => true,
              onRestore: () => restored = true,
            ),
          ),
        );

        expect(find.text('Detail Menu Arsip'), findsOneWidget);
        expect(find.text('Hapus Permanen'), findsNothing);
        await tester.tap(find.text('Pulihkan Menu'));
        await tester.pumpAndSettle();

        expect(find.text('Pulihkan menu dari arsip?'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Pulihkan'));
        await tester.pumpAndSettle();
        expect(restored, isTrue);
      },
    );
  });
}
