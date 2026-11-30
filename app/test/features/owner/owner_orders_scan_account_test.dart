import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/owner/application/owner_controllers.dart';
import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/features/owner/data/repositories/owner_repository.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_account_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_order_detail_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_order_scan_page.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

Widget _wrap(Widget child) => MaterialApp(theme: KcTheme.light, home: child);

OwnerOrderDetailDto _buildOrderDetail({
  required KcOrderStatus status,
  KcPaymentStatus paymentStatus = KcPaymentStatus.belumLunas,
  String orderNumber = '00042',
  String? statusReason,
}) {
  return OwnerOrderDetailDto(
    summary: OwnerOrderSummaryDto(
      id: 'order-1',
      orderNumber: orderNumber,
      stallId: 'stall-1',
      customerName: 'Budi Santoso',
      status: status,
      paymentStatus: paymentStatus,
      statusReason: statusReason,
      itemCount: 2,
      itemSummary: '2x Nasi Goreng',
      totalAmount: 30000,
      createdAt: DateTime.utc(2026, 11, 27, 4, 30),
    ),
    items: const [
      OrderItemSnapshotDto(
        menuItemId: 'menu-1',
        menuName: 'Nasi Goreng',
        quantity: 2,
        unitPrice: 15000,
        lineTotal: 30000,
        itemNote: 'Pedas sedang',
      ),
    ],
    events: [
      OrderStatusEventDto(
        id: 'evt-1',
        toStatus: status,
        actorRole: 'owner',
        reason: statusReason,
        createdAt: DateTime.utc(2026, 11, 27, 4, 35),
      ),
    ],
  );
}

class _LookupRecordingOwnerRepository implements OwnerRepository {
  final List<String> lookupCodes = [];
  int mutationCallCount = 0;

  @override
  Future<OwnerOrderDetailDto> lookupOrder({
    required String bearerToken,
    required String code,
  }) async {
    lookupCodes.add(code);
    return _buildOrderDetail(
      status: KcOrderStatus.siapDiambil,
      orderNumber: code,
    );
  }

  @override
  Future<OwnerOrderDetailDto> completeOrder({
    required String bearerToken,
    required String orderId,
  }) async {
    mutationCallCount++;
    return _buildOrderDetail(
      status: KcOrderStatus.selesai,
      paymentStatus: KcPaymentStatus.lunas,
    );
  }

  @override
  Future<OwnerOrderDetailDto> failPickup({
    required String bearerToken,
    required String orderId,
    required String reason,
  }) async {
    mutationCallCount++;
    return _buildOrderDetail(
      status: KcOrderStatus.gagalDiambil,
      paymentStatus: KcPaymentStatus.belumLunas,
      statusReason: reason,
    );
  }

  @override
  Future<OwnerOrderDetailDto> acceptOrder({
    required String bearerToken,
    required String orderId,
  }) => throw UnimplementedError();

  @override
  Future<OwnerMenuDto> archiveMenu({
    required String bearerToken,
    required String menuId,
  }) => throw UnimplementedError();

  @override
  Future<OwnerCategoryDto> createCategory({
    required String bearerToken,
    required String name,
  }) => throw UnimplementedError();

  @override
  Future<OwnerMenuDto> createMenu({
    required String bearerToken,
    required String name,
    required String categoryId,
    required int price,
    bool isAvailable = true,
    String description = '',
  }) => throw UnimplementedError();

  @override
  Future<OwnerStallOverviewDto> createStall({
    required String bearerToken,
    required String name,
    required String campus,
    required String block,
    String description = '',
    int waitMinutes = 0,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteCategory({
    required String bearerToken,
    required String categoryId,
  }) => throw UnimplementedError();

  @override
  Future<OwnerOrderDetailDto> failFulfillment({
    required String bearerToken,
    required String orderId,
    required String reason,
  }) => throw UnimplementedError();

  @override
  Future<OwnerDashboardDto> getDashboard({required String bearerToken}) =>
      throw UnimplementedError();

  @override
  Future<OwnerOrderDetailDto> getOrder({
    required String bearerToken,
    required String orderId,
  }) => throw UnimplementedError();

  @override
  Future<OwnerStallOverviewDto> getStall({required String bearerToken}) =>
      throw UnimplementedError();

  @override
  Future<Uint8List?> getStallPhoto({required String bearerToken}) =>
      throw UnimplementedError();

  @override
  Future<Uint8List?> getMenuPhoto({
    required String bearerToken,
    required String menuId,
  }) => throw UnimplementedError();

  @override
  Future<List<OwnerCategoryDto>> listCategories({
    required String bearerToken,
  }) => throw UnimplementedError();

  @override
  Future<List<OwnerMenuDto>> listMenus({
    required String bearerToken,
    bool? archived,
    String query = '',
  }) => throw UnimplementedError();

  @override
  Future<OwnerOrderListDto> listOrders({
    required String bearerToken,
    required String scope,
    String? status,
    String query = '',
    int limit = 30,
    int offset = 0,
  }) => throw UnimplementedError();

  @override
  Future<OwnerOrderDetailDto> markNotPickedUp({
    required String bearerToken,
    required String orderId,
  }) => throw UnimplementedError();

  @override
  Future<OwnerOrderDetailDto> markOrderReady({
    required String bearerToken,
    required String orderId,
  }) => throw UnimplementedError();

  @override
  Future<OwnerStallOverviewDto> publishStall({required String bearerToken}) =>
      throw UnimplementedError();

  @override
  Future<OwnerOrderDetailDto> rejectOrder({
    required String bearerToken,
    required String orderId,
    required String reason,
  }) => throw UnimplementedError();

  @override
  Future<OwnerCategoryDto> renameCategory({
    required String bearerToken,
    required String categoryId,
    required String name,
  }) => throw UnimplementedError();

  @override
  Future<OwnerMenuDto> restoreMenu({
    required String bearerToken,
    required String menuId,
  }) => throw UnimplementedError();

  @override
  Future<OwnerMenuDto> setMenuAvailability({
    required String bearerToken,
    required String menuId,
    required bool isAvailable,
  }) => throw UnimplementedError();

  @override
  Future<OwnerStallOverviewDto> setSchedule({
    required String bearerToken,
    required List<StallScheduleDto> schedules,
  }) => throw UnimplementedError();

  @override
  Future<OwnerStallOverviewDto> setStallOpen({
    required String bearerToken,
    required bool isOpen,
  }) => throw UnimplementedError();

  @override
  Future<OwnerMenuDto> updateMenu({
    required String bearerToken,
    required String menuId,
    required String name,
    required String categoryId,
    required int price,
    required bool isAvailable,
    String description = '',
  }) => throw UnimplementedError();

  @override
  Future<OwnerStallOverviewDto> updateStall({
    required String bearerToken,
    required String name,
    required String campus,
    required String block,
    String description = '',
    int waitMinutes = 0,
  }) => throw UnimplementedError();

  @override
  Future<Uint8List> uploadMenuPhoto({
    required String bearerToken,
    required String menuId,
    required Uint8List bytes,
    required String contentType,
  }) => throw UnimplementedError();

  @override
  Future<Uint8List> uploadStallPhoto({
    required String bearerToken,
    required Uint8List bytes,
    required String contentType,
  }) => throw UnimplementedError();
}

void main() {
  group('UI-OWNER-006 OwnerOrderDetailPage (Transisi & Gagal Diambil)', () {
    testWidgets(
      'Siap Diambil -> Gagal Diambil mewajibkan alasan & konfirmasi Belum Lunas',
      (tester) async {
        String? capturedFailPickupReason;
        await tester.pumpWidget(
          _wrap(
            OwnerOrderDetailPage(
              detail: _buildOrderDetail(status: KcOrderStatus.siapDiambil),
              onAccept: () {},
              onReject: (_) {},
              onMarkReady: () {},
              onFailFulfillment: (_) {},
              onComplete: () {},
              onMarkNotPickedUp: () {},
              onFailPickup: (reason) => capturedFailPickupReason = reason,
            ),
          ),
        );

        expect(find.text('Selesaikan (Tunai Diterima)'), findsOneWidget);
        expect(find.text('Tidak Diambil'), findsOneWidget);
        expect(find.text('Gagal Diambil'), findsOneWidget);

        await tester.tap(find.text('Gagal Diambil'));
        await tester.pumpAndSettle();

        // Tombol Lanjutkan pada KcReasonSheet nonaktif saat alasan kosong
        final continueBtn = find.widgetWithText(FilledButton, 'Lanjutkan');
        expect(tester.widget<FilledButton>(continueBtn).onPressed, isNull);

        await tester.enterText(
          find.byType(TextFormField),
          'Customer tidak membawa uang tunai',
        );
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(continueBtn).onPressed, isNotNull);

        await tester.tap(continueBtn);
        await tester.pumpAndSettle();

        // Langkah 2: Konfirmasi terminal Belum Lunas
        expect(find.text('Konfirmasi Gagal Diambil'), findsOneWidget);
        expect(find.textContaining('Belum Lunas'), findsWidgets);
        await tester.tap(
          find.widgetWithText(FilledButton, 'Tandai Gagal Diambil'),
        );
        await tester.pumpAndSettle();

        expect(capturedFailPickupReason, 'Customer tidak membawa uang tunai');
      },
    );

    testWidgets(
      'Status terminal Gagal Diambil bersifat read-only, tampilkan alasan & Belum Lunas',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            OwnerOrderDetailPage(
              detail: _buildOrderDetail(
                status: KcOrderStatus.gagalDiambil,
                paymentStatus: KcPaymentStatus.belumLunas,
                statusReason: 'Pelanggan membatalkan di lokasi',
              ),
              onAccept: () {},
              onReject: (_) {},
              onMarkReady: () {},
              onFailFulfillment: (_) {},
              onComplete: () {},
              onMarkNotPickedUp: () {},
              onFailPickup: (_) {},
            ),
          ),
        );

        expect(find.text('Gagal Diambil'), findsWidgets);
        expect(find.text('Pelanggan membatalkan di lokasi'), findsOneWidget);
        expect(find.text('Belum Lunas'), findsOneWidget);
        expect(find.text('Terima Pesanan'), findsNothing);
        expect(find.text('Tandai Siap Diambil'), findsNothing);
        expect(find.text('Selesaikan (Tunai Diterima)'), findsNothing);
        expect(find.text('Tidak Diambil'), findsNothing);
      },
    );

    testWidgets(
      'Menunggu Konfirmasi: Tolak Pesanan mewajibkan alasan non-kosong',
      (tester) async {
        String? rejectedReason;
        await tester.pumpWidget(
          _wrap(
            OwnerOrderDetailPage(
              detail: _buildOrderDetail(
                status: KcOrderStatus.menungguKonfirmasi,
              ),
              onAccept: () {},
              onReject: (r) => rejectedReason = r,
              onMarkReady: () {},
              onFailFulfillment: (_) {},
              onComplete: () {},
              onMarkNotPickedUp: () {},
              onFailPickup: (_) {},
            ),
          ),
        );

        await tester.tap(find.text('Tolak Pesanan'));
        await tester.pumpAndSettle();
        final confirmBtn = find.widgetWithText(FilledButton, 'Tolak Pesanan');
        expect(tester.widget<FilledButton>(confirmBtn).onPressed, isNull);

        await tester.enterText(find.byType(TextFormField), 'Stok nasi habis');
        await tester.pumpAndSettle();
        await tester.tap(confirmBtn);
        await tester.pumpAndSettle();
        expect(rejectedReason, 'Stok nasi habis');
      },
    );
  });

  group('UI-OWNER-007 OwnerOrderScanPage & lookup-only controller', () {
    test(
      'lookupByCode mempertahankan leading zero dan tidak memicu mutasi',
      () async {
        final fakeRepo = _LookupRecordingOwnerRepository();
        final container = ProviderContainer(
          overrides: [ownerRepositoryProvider.overrideWithValue(fakeRepo)],
        );
        addTearDown(container.dispose);

        final detail = await container
            .read(ownerOrdersControllerProvider.notifier)
            .lookupByCode('00042', bearerToken: 'token-owner');

        expect(detail, isNotNull);
        expect(detail!.summary.orderNumber, '00042');
        expect(detail.summary.status, KcOrderStatus.siapDiambil);
        expect(fakeRepo.lookupCodes, ['00042']);
        expect(fakeRepo.mutationCallCount, 0);
      },
    );

    testWidgets(
      'fallback kamera ditolak & input manual mempertahankan leading zero tanpa auto-complete',
      (tester) async {
        String? lookedUpCode;
        OwnerOrderDetailDto? openedDetail;
        final result = _buildOrderDetail(
          status: KcOrderStatus.siapDiambil,
          orderNumber: '00042',
        );

        await tester.pumpWidget(
          _wrap(
            OwnerOrderScanPage(
              cameraPermissionDenied: true,
              lookupResult: result,
              onLookupCode: (code) => lookedUpCode = code,
              onOpenOrderDetail: (d) => openedDetail = d,
            ),
          ),
        );

        expect(
          find.textContaining('Izin kamera tidak tersedia'),
          findsOneWidget,
        );
        await tester.enterText(find.byType(TextFormField), '00042');
        await tester.tap(find.text('Cari Pesanan'));
        await tester.pumpAndSettle();
        expect(lookedUpCode, '00042');

        final openDetailBtn = find.text('Lihat Detail Pesanan');
        await tester.ensureVisible(openDetailBtn);
        await tester.tap(openDetailBtn);
        await tester.pumpAndSettle();
        expect(openedDetail?.summary.orderNumber, '00042');
        expect(openedDetail?.summary.status, KcOrderStatus.siapDiambil);
      },
    );
  });

  group('UI-OWNER-008 OwnerAccountPage', () {
    testWidgets(
      'Beralih ke Customer berpindah mode tanpa logout; Keluar memerlukan konfirmasi',
      (tester) async {
        var switched = false;
        var loggedOut = false;
        await tester.pumpWidget(
          _wrap(
            OwnerAccountPage(
              account: const AuthAccountDto(
                id: 'owner-1',
                email: 'owner@kampus.ac.id',
                displayName: 'Sari Pemilik',
                role: KcAccountRole.owner,
                hasPhoto: false,
                canManageCredentials: true,
                profileComplete: true,
              ),
              onSwitchToCustomer: () => switched = true,
              onLogout: () => loggedOut = true,
            ),
          ),
        );

        await tester.tap(find.text('Beralih ke Customer'));
        await tester.pumpAndSettle();
        expect(switched, isTrue);
        expect(loggedOut, isFalse);

        final logoutBtn = find.text('Keluar');
        await tester.ensureVisible(logoutBtn);
        await tester.tap(logoutBtn);
        await tester.pumpAndSettle();
        expect(find.text('Keluar dari akun?'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Keluar'));
        await tester.pumpAndSettle();
        expect(loggedOut, isTrue);
      },
    );
  });
}
