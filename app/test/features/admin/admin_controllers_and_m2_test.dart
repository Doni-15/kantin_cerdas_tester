import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/features/admin/application/admin_controllers.dart';
import 'package:kantin_cerdas/features/admin/application/admin_state.dart';
import 'package:kantin_cerdas/features/admin/data/repositories/admin_repository.dart';

class _RecordedCall {
  const _RecordedCall(this.method, this.payload);

  final String method;
  final Map<String, Object?> payload;
}

class _FakeAdminRepository implements AdminRepository {
  final List<_RecordedCall> calls = [];
  KcApiException? nextError;
  Future<List<AdminUserDto>> Function(String query)? onListUsers;
  Future<List<AdminStallDto>> Function(String query)? onListStalls;

  @override
  Future<AdminApplicationDto> reviewApplication({
    required String bearerToken,
    required String applicationId,
    required String decision,
    String? rejectionReason,
  }) async {
    calls.add(
      _RecordedCall('reviewApplication', {
        'applicationId': applicationId,
        'decision': decision,
        'rejectionReason': rejectionReason,
      }),
    );
    if (nextError != null) throw nextError!;
    return AdminApplicationDto(
      id: applicationId,
      customerId: 'user-1',
      applicantName: 'Budi Pemohon',
      applicantEmail: 'budi@kampus.ac.id',
      applicantRole: decision == 'disetujui'
          ? KcAccountRole.owner
          : KcAccountRole.customer,
      applicantIsActive: true,
      plannedStallName: 'Kantin Budi',
      plannedLocation: 'Gedung C',
      reason: 'Ingin berjualan makanan sehat',
      status: decision == 'disetujui'
          ? AdminApplicationStatus.disetujui
          : AdminApplicationStatus.ditolak,
      rejectionReason: rejectionReason,
      decidedByName: 'Admin Utama',
      decidedAt: DateTime.utc(2026, 11, 27, 10),
      createdAt: DateTime.utc(2026, 11, 27, 8),
      activeOrderIndicator: ActiveOrderIndicatorDto.empty('user-1'),
    );
  }

  @override
  Future<AdminUserDto> setUserActiveStatus({
    required String bearerToken,
    required String targetUserId,
    required bool isActive,
    String? reason,
  }) async {
    calls.add(
      _RecordedCall('setUserActiveStatus', {
        'targetUserId': targetUserId,
        'isActive': isActive,
        'reason': reason,
      }),
    );
    if (nextError != null) throw nextError!;
    return AdminUserDto(
      id: targetUserId,
      email: 'target@kampus.ac.id',
      displayName: 'Target User',
      role: KcAccountRole.customer,
      isActive: isActive,
      emailVerified: true,
      createdAt: DateTime.utc(2026, 11, 20),
      activeOrderIndicator: ActiveOrderIndicatorDto.empty(targetUserId),
    );
  }

  @override
  Future<AdminDashboardSummaryDto> getDashboard({
    required String bearerToken,
  }) async {
    calls.add(const _RecordedCall('getDashboard', {}));
    if (nextError != null) throw nextError!;
    return const AdminDashboardSummaryDto(
      totalUsers: 24,
      activeUsers: 22,
      inactiveUsers: 2,
      pendingApplications: 3,
      totalStalls: 8,
      publishedStalls: 6,
      openStalls: 4,
    );
  }

  @override
  Future<List<AdminApplicationDto>> listApplications({
    required String bearerToken,
    String scope = 'pending',
    int limit = 30,
    int offset = 0,
  }) async {
    calls.add(_RecordedCall('listApplications', {'scope': scope}));
    return const [];
  }

  @override
  Future<AdminApplicationDto> getApplication({
    required String bearerToken,
    required String applicationId,
  }) => throw UnimplementedError();

  @override
  Future<List<AdminUserDto>> listUsers({
    required String bearerToken,
    String? role,
    String? status,
    String query = '',
    int limit = 30,
    int offset = 0,
  }) async {
    calls.add(_RecordedCall('listUsers', {'query': query}));
    if (onListUsers != null) return onListUsers!(query);
    return [
      AdminUserDto(
        id: 'user-1',
        email: 'target@kampus.ac.id',
        displayName: 'Target User',
        role: KcAccountRole.customer,
        isActive: true,
        emailVerified: true,
        createdAt: DateTime.utc(2026, 11, 20),
        activeOrderIndicator: ActiveOrderIndicatorDto.empty('user-1'),
      ),
    ];
  }

  @override
  Future<AdminUserDto> getUser({
    required String bearerToken,
    required String userId,
  }) => throw UnimplementedError();

  @override
  Future<List<AdminStallDto>> listStalls({
    required String bearerToken,
    String query = '',
    int limit = 30,
    int offset = 0,
  }) async {
    calls.add(_RecordedCall('listStalls', {'query': query}));
    if (onListStalls != null) return onListStalls!(query);
    return const [];
  }

  @override
  Future<AdminStallDto> getStall({
    required String bearerToken,
    required String stallId,
  }) => throw UnimplementedError();

  @override
  Future<List<AdminActionLogDto>> listActionLogs({
    required String bearerToken,
    String? targetUserId,
    int limit = 30,
    int offset = 0,
  }) async => const [];
}

// Derived provider yang me-watch controller Admin untuk memverifikasi
// anti-regresi Skenario M2 (TIDAK pernah memicu CircularDependencyError).
final _pendingCountDerivedProvider = Provider<int>(
  (ref) => ref.watch(adminApplicationsControllerProvider).pendingItems.length,
);

final _inactiveUsersDerivedProvider = Provider<int>(
  (ref) => ref
      .watch(adminUsersControllerProvider)
      .items
      .where((u) => !u.isActive)
      .length,
);

void main() {
  group('Skenario M2 — Anti-Regresi CircularDependencyError & 1 Mutasi Logis', () {
    test(
      'approveApplication & rejectApplication mencapai repository tepat 1x tanpa CircularDependencyError',
      () async {
        final fakeRepo = _FakeAdminRepository();
        final container = ProviderContainer(
          overrides: [adminRepositoryProvider.overrideWithValue(fakeRepo)],
        );
        addTearDown(container.dispose);

        // Aktifkan listener pada derived provider yang me-watch controller
        final sub = container.listen(
          _pendingCountDerivedProvider,
          (_, _) {},
          fireImmediately: true,
        );
        addTearDown(sub.close);

        final approved = await container
            .read(adminApplicationsControllerProvider.notifier)
            .approveApplication('app-1', bearerToken: 'token-admin');

        expect(approved, isNotNull);
        expect(approved!.status, AdminApplicationStatus.disetujui);
        expect(fakeRepo.calls, hasLength(1));
        expect(fakeRepo.calls.first.method, 'reviewApplication');
        expect(fakeRepo.calls.first.payload['decision'], 'disetujui');
        expect(fakeRepo.calls.first.payload['rejectionReason'], isNull);

        final rejected = await container
            .read(adminApplicationsControllerProvider.notifier)
            .rejectApplication(
              'app-2',
              'Masih ada pesanan aktif',
              bearerToken: 'token-admin',
            );

        expect(rejected, isNotNull);
        expect(rejected!.status, AdminApplicationStatus.ditolak);
        expect(rejected.rejectionReason, 'Masih ada pesanan aktif');
        expect(fakeRepo.calls, hasLength(2));
        expect(fakeRepo.calls.last.payload['decision'], 'ditolak');
        expect(
          fakeRepo.calls.last.payload['rejectionReason'],
          'Masih ada pesanan aktif',
        );
      },
    );

    test(
      'deactivateUser & reactivateUser mencapai repository tepat 1x tanpa CircularDependencyError',
      () async {
        final fakeRepo = _FakeAdminRepository();
        final container = ProviderContainer(
          overrides: [adminRepositoryProvider.overrideWithValue(fakeRepo)],
        );
        addTearDown(container.dispose);

        final sub = container.listen(
          _inactiveUsersDerivedProvider,
          (_, _) {},
          fireImmediately: true,
        );
        addTearDown(sub.close);

        await container
            .read(adminUsersControllerProvider.notifier)
            .loadUsers(bearerToken: 'token-admin');
        fakeRepo.calls.clear();

        final deactivated = await container
            .read(adminUsersControllerProvider.notifier)
            .deactivateUser(
              'user-1',
              'Pelanggaran aturan',
              bearerToken: 'token-admin',
            );

        expect(deactivated, isNotNull);
        expect(deactivated!.isActive, isFalse);
        expect(container.read(_inactiveUsersDerivedProvider), 1);
        expect(fakeRepo.calls, hasLength(1));
        expect(fakeRepo.calls.first.method, 'setUserActiveStatus');
        expect(fakeRepo.calls.first.payload['isActive'], isFalse);
        expect(fakeRepo.calls.first.payload['reason'], 'Pelanggaran aturan');

        final reactivated = await container
            .read(adminUsersControllerProvider.notifier)
            .reactivateUser('user-1', bearerToken: 'token-admin');

        expect(reactivated, isNotNull);
        expect(reactivated!.isActive, isTrue);
        expect(container.read(_inactiveUsersDerivedProvider), 0);
        expect(fakeRepo.calls, hasLength(2));
        expect(fakeRepo.calls.last.payload['isActive'], isTrue);
      },
    );

    test(
      'error guard backend (self-deactivation / last-admin / active orders) mempertahankan state tanpa mutasi optimistik',
      () async {
        final fakeRepo = _FakeAdminRepository();
        final container = ProviderContainer(
          overrides: [adminRepositoryProvider.overrideWithValue(fakeRepo)],
        );
        addTearDown(container.dispose);

        await container
            .read(adminUsersControllerProvider.notifier)
            .loadUsers(bearerToken: 'token-admin');

        fakeRepo.nextError = const KcApiException(
          statusCode: 409,
          code: 'LAST_ADMIN_PROTECTED',
          message: 'Admin aktif terakhir tidak dapat dinonaktifkan.',
        );

        final result = await container
            .read(adminUsersControllerProvider.notifier)
            .deactivateUser('user-1', 'Uji nonaktif', bearerToken: 'token');

        expect(result, isNull);
        final state = container.read(adminUsersControllerProvider);
        expect(state.items.first.isActive, isTrue);
        expect(
          state.mutationErrorMessage,
          'Admin aktif terakhir tidak dapat dinonaktifkan.',
        );
      },
    );

    test(
      'dashboard fetch error tidak mengisi angka 0 palsu pada state',
      () async {
        final fakeRepo = _FakeAdminRepository()
          ..nextError = const KcApiException(
            statusCode: 503,
            code: 'ADMIN_UNAVAILABLE',
            message: 'Layanan Admin sedang tidak tersedia.',
          );
        final container = ProviderContainer(
          overrides: [adminRepositoryProvider.overrideWithValue(fakeRepo)],
        );
        addTearDown(container.dispose);

        await container
            .read(adminDashboardControllerProvider.notifier)
            .loadDashboard(bearerToken: 'token-admin');

        final state = container.read(adminDashboardControllerProvider);
        expect(state.dashboard, isNull);
        expect(state.errorMessage, 'Layanan Admin sedang tidak tersedia.');
      },
    );
  });

  group('Audit Hardening — Debounce & Stale-Response Guard', () {
    test(
      'AdminUsersController: setQueryDebounced menggabungkan ketikan cepat dan mengabaikan respons query lama',
      () async {
        final slowOld = Completer<List<AdminUserDto>>();
        final fakeRepo = _FakeAdminRepository()
          ..onListUsers = (query) {
            if (query == 'lama') return slowOld.future;
            return Future.value([
              AdminUserDto(
                id: 'u-$query',
                email: '$query@kampus.ac.id',
                displayName: 'User $query',
                role: KcAccountRole.customer,
                isActive: true,
                emailVerified: true,
                createdAt: DateTime.utc(2026, 11, 20),
                activeOrderIndicator: ActiveOrderIndicatorDto.empty('u-$query'),
              ),
            ]);
          };

        final container = ProviderContainer(
          overrides: [
            adminRepositoryProvider.overrideWithValue(fakeRepo),
            adminSearchDebounceProvider.overrideWithValue(
              const Duration(milliseconds: 40),
            ),
          ],
        );
        addTearDown(container.dispose);

        final ctrl = container.read(adminUsersControllerProvider.notifier);
        ctrl.setQueryDebounced('b', bearerToken: 'token-admin');
        ctrl.setQueryDebounced('bu', bearerToken: 'token-admin');
        ctrl.setQueryDebounced('budi', bearerToken: 'token-admin');
        expect(fakeRepo.calls, isEmpty);

        await Future<void>.delayed(const Duration(milliseconds: 90));
        expect(fakeRepo.calls, hasLength(1));
        expect(fakeRepo.calls.single.payload['query'], 'budi');
        expect(
          container.read(adminUsersControllerProvider).items.single.displayName,
          'User budi',
        );

        final oldReq = ctrl.loadUsers(
          query: 'lama',
          bearerToken: 'token-admin',
        );
        await ctrl.loadUsers(query: 'baru', bearerToken: 'token-admin');
        expect(
          container.read(adminUsersControllerProvider).items.single.displayName,
          'User baru',
        );

        slowOld.complete([
          AdminUserDto(
            id: 'u-lama',
            email: 'lama@kampus.ac.id',
            displayName: 'User lama',
            role: KcAccountRole.customer,
            isActive: true,
            emailVerified: true,
            createdAt: DateTime.utc(2026, 11, 20),
            activeOrderIndicator: ActiveOrderIndicatorDto.empty('u-lama'),
          ),
        ]);
        await oldReq;

        expect(
          container.read(adminUsersControllerProvider).items.single.displayName,
          'User baru',
        );
      },
    );

    test(
      'AdminStallsController: setQueryDebounced menggabungkan ketikan cepat dan mengabaikan respons query lama',
      () async {
        final slowOld = Completer<List<AdminStallDto>>();
        final fakeRepo = _FakeAdminRepository()
          ..onListStalls = (query) {
            if (query == 'lama') return slowOld.future;
            return Future.value([
              AdminStallDto(
                id: 'st-$query',
                ownerId: 'own-1',
                ownerName: 'Owner',
                ownerEmail: 'own@kampus.ac.id',
                ownerIsActive: true,
                name: 'Kantin $query',
                campus: 'Kampus',
                block: 'Blok A',
                isListed: true,
                isOpen: true,
                waitMinutes: 10,
              ),
            ]);
          };

        final container = ProviderContainer(
          overrides: [
            adminRepositoryProvider.overrideWithValue(fakeRepo),
            adminSearchDebounceProvider.overrideWithValue(
              const Duration(milliseconds: 40),
            ),
          ],
        );
        addTearDown(container.dispose);

        final ctrl = container.read(adminStallsControllerProvider.notifier);
        ctrl.setQueryDebounced('s', bearerToken: 'token-admin');
        ctrl.setQueryDebounced('sa', bearerToken: 'token-admin');
        ctrl.setQueryDebounced('sari', bearerToken: 'token-admin');
        expect(fakeRepo.calls, isEmpty);

        await Future<void>.delayed(const Duration(milliseconds: 90));
        expect(fakeRepo.calls, hasLength(1));
        expect(fakeRepo.calls.single.payload['query'], 'sari');
        expect(
          container.read(adminStallsControllerProvider).items.single.name,
          'Kantin sari',
        );

        final oldReq = ctrl.loadStalls(
          query: 'lama',
          bearerToken: 'token-admin',
        );
        await ctrl.loadStalls(query: 'baru', bearerToken: 'token-admin');

        slowOld.complete(const [
          AdminStallDto(
            id: 'st-lama',
            ownerId: 'own-1',
            ownerName: 'Owner',
            ownerEmail: 'own@kampus.ac.id',
            ownerIsActive: true,
            name: 'Kantin lama',
            campus: 'Kampus',
            block: 'Blok A',
            isListed: true,
            isOpen: true,
            waitMinutes: 10,
          ),
        ]);
        await oldReq;

        expect(
          container.read(adminStallsControllerProvider).items.single.name,
          'Kantin baru',
        );
      },
    );
  });
}
