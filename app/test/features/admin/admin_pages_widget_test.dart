import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/features/admin/application/admin_state.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_account_page.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_application_detail_page.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_home_page.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_stall_detail_page.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_user_detail_page.dart';
import 'package:kantin_cerdas/features/admin/presentation/widgets/admin_bottom_nav.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

Widget _wrap(Widget child) => MaterialApp(theme: KcTheme.light, home: child);

AdminApplicationDto _sampleApplication({required bool hasActiveOrders}) {
  return AdminApplicationDto(
    id: 'app-1',
    customerId: 'user-1',
    applicantName: 'Budi Santoso',
    applicantEmail: 'budi@kampus.ac.id',
    applicantRole: KcAccountRole.customer,
    applicantIsActive: true,
    plannedStallName: 'Kantin Sehat Budi',
    plannedLocation: 'Gedung B Lantai 1',
    reason: 'Menyediakan menu sarapan sehat mahasiswa',
    status: AdminApplicationStatus.menungguReview,
    createdAt: DateTime.utc(2026, 11, 27, 4, 0),
    activeOrderIndicator: ActiveOrderIndicatorDto(
      userId: 'user-1',
      hasActiveOrders: hasActiveOrders,
      activeOrderCount: hasActiveOrders ? 1 : 0,
    ),
  );
}

AdminUserDto _sampleUser({
  required bool isActive,
  bool hasActiveOrders = false,
  KcAccountRole role = KcAccountRole.customer,
}) {
  return AdminUserDto(
    id: 'user-1',
    email: 'sari@kampus.ac.id',
    displayName: 'Sari Mahasiswa',
    role: role,
    isActive: isActive,
    emailVerified: true,
    createdAt: DateTime.utc(2026, 11, 20, 3, 0),
    activeOrderIndicator: ActiveOrderIndicatorDto(
      userId: 'user-1',
      hasActiveOrders: hasActiveOrders,
      activeOrderCount: hasActiveOrders ? 2 : 0,
    ),
  );
}

void main() {
  group('AdminRootScaffold (4 tab datar tanpa FAB)', () {
    testWidgets('menampilkan 4 tab sejajar tanpa FAB dan tanpa BottomAppBar', (
      tester,
    ) async {
      AdminRootTab selected = AdminRootTab.home;
      await tester.pumpWidget(
        _wrap(
          AdminRootScaffold(
            currentTab: selected,
            onSelectTab: (tab) => selected = tab,
            body: const Center(child: Text('Body Admin')),
          ),
        ),
      );

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byType(BottomAppBar), findsNothing);
      expect(find.text('Beranda'), findsOneWidget);
      expect(find.text('Pengajuan'), findsOneWidget);
      expect(find.text('Pengguna'), findsOneWidget);
      expect(find.text('Kantin'), findsOneWidget);

      await tester.tap(find.text('Pengajuan'));
      await tester.pumpAndSettle();
      expect(selected, AdminRootTab.applications);
    });
  });

  group('UI-ADMIN-001 AdminHomePage', () {
    testWidgets('saat error tidak menampilkan angka 0 palsu', (tester) async {
      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: AdminHomePage(
              dashboardState: const AdminDashboardState(
                errorMessage: 'Koneksi ke server gagal.',
              ),
              onOpenAccount: () {},
              onOpenAllApplications: () {},
              onOpenApplicationPreview: (_) {},
              onRetry: () {},
            ),
          ),
        ),
      );

      expect(find.text('Gagal memuat ringkasan Admin'), findsOneWidget);
      expect(find.text('Coba Lagi'), findsOneWidget);
      expect(find.text('0'), findsNothing);
      expect(find.text('Pengguna'), findsNothing);
    });

    testWidgets(
      'menampilkan 4 ringkasan administratif tanpa statistik transaksi/keuangan',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            Scaffold(
              body: AdminHomePage(
                dashboardState: AdminDashboardState(
                  dashboard: AdminDashboardSummaryDto(
                    totalUsers: 45,
                    activeUsers: 42,
                    inactiveUsers: 3,
                    pendingApplications: 2,
                    totalStalls: 9,
                    publishedStalls: 7,
                    openStalls: 5,
                    recentPendingApplications: [
                      AdminPendingPreviewDto(
                        id: 'app-1',
                        customerId: 'user-1',
                        applicantName: 'Budi Santoso',
                        applicantEmail: 'budi@kampus.ac.id',
                        plannedStallName: 'Kantin Budi',
                        plannedLocation: 'Blok C',
                        status: AdminApplicationStatus.menungguReview,
                        createdAt: DateTime.utc(2026, 11, 27, 4, 0),
                      ),
                    ],
                  ),
                ),
                onOpenAccount: () {},
                onOpenAllApplications: () {},
                onOpenApplicationPreview: (_) {},
              ),
            ),
          ),
        );

        expect(find.text('Pengguna'), findsOneWidget);
        expect(find.text('45'), findsOneWidget);
        expect(find.text('Pengajuan Owner'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);
        expect(find.text('Kantin'), findsOneWidget);
        expect(find.text('9'), findsOneWidget);
        expect(find.text('Akun Nonaktif'), findsOneWidget);
        expect(find.text('3'), findsOneWidget);
        expect(find.text('Pengajuan Menunggu Review'), findsOneWidget);
        expect(find.textContaining('Transaksi'), findsNothing);
        expect(find.textContaining('Pendapatan'), findsNothing);
      },
    );
  });

  group('UI-ADMIN-002 AdminApplicationDetailPage', () {
    testWidgets(
      'Indikator Pesanan Aktif: Ada memblokir Setujui dan mengizinkan Tolak wajib alasan',
      (tester) async {
        String? rejectedReason;
        await tester.pumpWidget(
          _wrap(
            AdminApplicationDetailPage(
              application: _sampleApplication(hasActiveOrders: true),
              onApprove: () {},
              onReject: (r) => rejectedReason = r,
            ),
          ),
        );

        expect(find.text('Indikator Pesanan Aktif'), findsOneWidget);
        expect(find.text('Ada'), findsOneWidget);
        final approveBtn = find.widgetWithText(
          FilledButton,
          'Setujui Pengajuan',
        );
        expect(tester.widget<FilledButton>(approveBtn).onPressed, isNull);

        await tester.tap(find.text('Tolak Pengajuan'));
        await tester.pumpAndSettle();

        final confirmRejectBtn = find.widgetWithText(
          FilledButton,
          'Tolak Pengajuan',
        );
        expect(tester.widget<FilledButton>(confirmRejectBtn).onPressed, isNull);

        await tester.enterText(
          find.byType(TextFormField),
          'Pemohon masih memiliki pesanan aktif',
        );
        await tester.pumpAndSettle();
        await tester.tap(confirmRejectBtn);
        await tester.pumpAndSettle();
        expect(rejectedReason, 'Pemohon masih memiliki pesanan aktif');
      },
    );

    testWidgets(
      'Indikator Pesanan Aktif: Tidak Ada mengizinkan Setujui via KcConfirmSheet',
      (tester) async {
        var approved = false;
        await tester.pumpWidget(
          _wrap(
            AdminApplicationDetailPage(
              application: _sampleApplication(hasActiveOrders: false),
              onApprove: () => approved = true,
              onReject: (_) {},
            ),
          ),
        );

        expect(find.text('Tidak Ada'), findsOneWidget);
        await tester.tap(find.text('Setujui Pengajuan'));
        await tester.pumpAndSettle();
        expect(find.text('Setujui pengajuan Owner?'), findsOneWidget);

        await tester.tap(
          find.widgetWithText(FilledButton, 'Setujui Pengajuan').last,
        );
        await tester.pumpAndSettle();
        expect(approved, isTrue);
      },
    );
  });

  group('UI-ADMIN-003 AdminUserDetailPage', () {
    testWidgets(
      'akun Aktif -> Nonaktifkan Akun wajib alasan; menampilkan error guard backend',
      (tester) async {
        String? deactivateReason;
        await tester.pumpWidget(
          _wrap(
            AdminUserDetailPage(
              user: _sampleUser(isActive: true),
              errorMessage: 'Admin aktif terakhir tidak dapat dinonaktifkan.',
              onDeactivate: (r) => deactivateReason = r,
              onReactivate: () {},
            ),
          ),
        );

        expect(
          find.text('Admin aktif terakhir tidak dapat dinonaktifkan.'),
          findsOneWidget,
        );
        expect(find.text('Indikator Pesanan Aktif'), findsOneWidget);
        expect(find.textContaining('Daftar Item'), findsNothing);

        await tester.tap(find.text('Nonaktifkan Akun'));
        await tester.pumpAndSettle();

        final confirmBtn = find
            .widgetWithText(FilledButton, 'Nonaktifkan Akun')
            .last;
        expect(tester.widget<FilledButton>(confirmBtn).onPressed, isNull);

        await tester.enterText(
          find.byType(TextFormField),
          'Pelanggaran berulang',
        );
        await tester.pumpAndSettle();
        await tester.tap(confirmBtn);
        await tester.pumpAndSettle();
        expect(deactivateReason, 'Pelanggaran berulang');
      },
    );

    testWidgets(
      'akun Nonaktif menampilkan Aktifkan Kembali via KcConfirmSheet',
      (tester) async {
        var reactivated = false;
        await tester.pumpWidget(
          _wrap(
            AdminUserDetailPage(
              user: _sampleUser(isActive: false),
              onDeactivate: (_) {},
              onReactivate: () => reactivated = true,
            ),
          ),
        );

        expect(find.text('Nonaktifkan Akun'), findsNothing);
        await tester.tap(find.text('Aktifkan Kembali'));
        await tester.pumpAndSettle();
        expect(
          find.text('Aktifkan kembali akun Sari Mahasiswa?'),
          findsOneWidget,
        );

        await tester.tap(
          find.widgetWithText(FilledButton, 'Aktifkan Kembali').last,
        );
        await tester.pumpAndSettle();
        expect(reactivated, isTrue);
      },
    );
  });

  group('UI-ADMIN-004 AdminStallDetailPage (READ-ONLY)', () {
    testWidgets(
      'menampilkan Hanya dapat dilihat oleh Admin tanpa satu pun tombol mutasi atau transaksi',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            const AdminStallDetailPage(
              stall: AdminStallDto(
                id: 'stall-1',
                name: 'Kantin Bu Sari',
                campus: 'Universitas Nusantara',
                block: 'Blok A No. 2',
                description: 'Masakan rumahan',
                isListed: true,
                isOpen: true,
                ownerId: 'owner-1',
                ownerName: 'Bu Sari',
                ownerEmail: 'sari@kampus.ac.id',
                ownerIsActive: true,
                schedules: [
                  StallScheduleDto(
                    dayOfWeek: 1,
                    isOpenDay: true,
                    openTime: '08:00',
                    closeTime: '16:00',
                  ),
                ],
              ),
            ),
          ),
        );

        expect(find.text('Hanya dapat dilihat oleh Admin'), findsOneWidget);
        expect(find.text('Kantin Bu Sari'), findsOneWidget);
        expect(find.byType(FilledButton), findsNothing);
        expect(find.byType(ElevatedButton), findsNothing);
        expect(find.byType(OutlinedButton), findsNothing);
        expect(find.byType(Switch), findsNothing);
        expect(find.text('Tutup Kantin'), findsNothing);
        expect(find.text('Terbitkan Kantin'), findsNothing);
        expect(find.textContaining('Transaksi'), findsNothing);
      },
    );
  });

  group('UI-ADMIN-005 AdminAccountPage', () {
    testWidgets('mendukung pilihan tema 3 mode dan logout dengan konfirmasi', (
      tester,
    ) async {
      ThemeMode? selectedTheme;
      var loggedOut = false;

      await tester.pumpWidget(
        _wrap(
          AdminAccountPage(
            account: const AuthAccountDto(
              id: 'admin-1',
              email: 'admin@kampus.ac.id',
              displayName: 'Admin Kampus',
              role: KcAccountRole.admin,
              hasPhoto: false,
              canManageCredentials: true,
              profileComplete: true,
            ),
            themeMode: ThemeMode.system,
            onThemeModeChanged: (mode) => selectedTheme = mode,
            onLogout: () => loggedOut = true,
          ),
        ),
      );

      await tester.tap(find.text('Mode Gelap'));
      await tester.pumpAndSettle();
      expect(selectedTheme, ThemeMode.dark);

      final logoutBtn = find.text('Keluar');
      await tester.ensureVisible(logoutBtn);
      await tester.tap(logoutBtn);
      await tester.pumpAndSettle();
      expect(find.text('Keluar dari akun Admin?'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Keluar'));
      await tester.pumpAndSettle();
      expect(loggedOut, isTrue);
    });
  });
}
