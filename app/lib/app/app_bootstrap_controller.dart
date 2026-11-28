import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/core/storage/kc_session_storage.dart';
import 'package:kantin_cerdas/features/admin/application/admin_controllers.dart';
import 'package:kantin_cerdas/features/ai/application/ai_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/customer/application/customer_controllers.dart';
import 'package:kantin_cerdas/features/owner/application/owner_controllers.dart';

const Object _sentinel = Object();

/// Konfigurasi timeout dan durasi minimal tampilan bootstrap agar mudah diuji
/// secara deterministik.
class KcBootstrapConfig {
  const KcBootstrapConfig({
    this.sessionTimeout = const Duration(seconds: 12),
    this.preloadTimeout = const Duration(seconds: 12),
    this.photoPreloadTimeout = const Duration(seconds: 4),
    this.minimumDisplayDuration = const Duration(seconds: 1),
  });

  final Duration sessionTimeout;
  final Duration preloadTimeout;
  final Duration photoPreloadTimeout;
  final Duration minimumDisplayDuration;
}

final kcBootstrapConfigProvider = Provider<KcBootstrapConfig>(
  (ref) => const KcBootstrapConfig(),
);

enum AppBootstrapPhase { idle, checkingSession, preloadingData, ready, failed }

class AppBootstrapState {
  const AppBootstrapState({
    this.phase = AppBootstrapPhase.idle,
    this.statusMessage = 'Memeriksa sesi akun...',
    this.errorMessage,
    this.isTimedOut = false,
    this.preloadedAccountId,
    this.preloadedRole,
    this.preloadedEpoch,
  });

  final AppBootstrapPhase phase;
  final String statusMessage;
  final String? errorMessage;
  final bool isTimedOut;
  final String? preloadedAccountId;
  final KcAccountRole? preloadedRole;
  final int? preloadedEpoch;

  bool get isBlocking =>
      phase == AppBootstrapPhase.checkingSession ||
      phase == AppBootstrapPhase.preloadingData ||
      phase == AppBootstrapPhase.failed;

  bool hasPreloaded({
    required String accountId,
    required KcAccountRole role,
    required int epoch,
  }) {
    return phase == AppBootstrapPhase.ready &&
        preloadedAccountId == accountId &&
        preloadedRole == role &&
        preloadedEpoch == epoch;
  }

  AppBootstrapState copyWith({
    AppBootstrapPhase? phase,
    String? statusMessage,
    Object? errorMessage = _sentinel,
    bool? isTimedOut,
    Object? preloadedAccountId = _sentinel,
    Object? preloadedRole = _sentinel,
    Object? preloadedEpoch = _sentinel,
  }) {
    return AppBootstrapState(
      phase: phase ?? this.phase,
      statusMessage: statusMessage ?? this.statusMessage,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
      isTimedOut: isTimedOut ?? this.isTimedOut,
      preloadedAccountId: identical(preloadedAccountId, _sentinel)
          ? this.preloadedAccountId
          : preloadedAccountId as String?,
      preloadedRole: identical(preloadedRole, _sentinel)
          ? this.preloadedRole
          : preloadedRole as KcAccountRole?,
      preloadedEpoch: identical(preloadedEpoch, _sentinel)
          ? this.preloadedEpoch
          : preloadedEpoch as int?,
    );
  }
}

/// Mengoordinasikan dua fase startup aplikasi (`AppLoadingScreen`):
/// - Fase 1: Verifikasi sesi tersimpan & kelengkapan akun/foto.
///   Jika tidak ada sesi atau tidak valid -> langsung ke Login tanpa preload.
/// - Fase 2: Setelah sesi valid, preload paralel data inti sesuai role otoritatif
///   dengan batas timeout & state gagal + Coba Lagi (tanpa angka `0` palsu).
class AppBootstrapController extends Notifier<AppBootstrapState> {
  Future<void>? _activeRun;
  Timer? _minDisplayTimer;
  Completer<void>? _minDisplayCompleter;

  @override
  AppBootstrapState build() {
    ref.onDispose(_cancelMinimumDisplayTimer);
    return const AppBootstrapState();
  }

  KcBootstrapConfig get _config => ref.read(kcBootstrapConfigProvider);
  KcSessionEpoch get _epoch => ref.read(kcSessionEpochProvider);

  Future<void> _startMinimumDisplayTimer() {
    _cancelMinimumDisplayTimer();
    final duration = _config.minimumDisplayDuration;
    if (duration <= Duration.zero) return Future<void>.value();
    final completer = Completer<void>();
    _minDisplayCompleter = completer;
    _minDisplayTimer = Timer(duration, () {
      if (!completer.isCompleted) completer.complete();
      if (identical(_minDisplayCompleter, completer)) {
        _minDisplayTimer = null;
        _minDisplayCompleter = null;
      }
    });
    return completer.future;
  }

  void _cancelMinimumDisplayTimer() {
    _minDisplayTimer?.cancel();
    _minDisplayTimer = null;
    final completer = _minDisplayCompleter;
    _minDisplayCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  /// Menjalankan startup penuh (Fase 1 -> Fase 2 jika terautentikasi).
  Future<void> runStartupBootstrap() {
    final existing = _activeRun;
    if (existing != null) return existing;
    final run = _executeStartup().whenComplete(() => _activeRun = null);
    _activeRun = run;
    return run;
  }

  /// Mengulangi fase yang gagal setelah timeout/error jaringan.
  Future<void> retry() {
    final auth = ref.read(authControllerProvider);
    if (auth.isAuthenticated) {
      final existing = _activeRun;
      if (existing != null) return existing;
      final run = _executePreloadPhase().whenComplete(() => _activeRun = null);
      _activeRun = run;
      return run;
    }
    return runStartupBootstrap();
  }

  /// Keluar dari state error bootstrap menuju layar Login secara aman.
  Future<void> fallbackToLogin() async {
    _cancelMinimumDisplayTimer();
    _activeRun = null;
    await ref.read(authControllerProvider.notifier).logout();
    if (!ref.mounted) return;
    state = const AppBootstrapState(phase: AppBootstrapPhase.ready);
  }

  void reset() {
    _cancelMinimumDisplayTimer();
    _activeRun = null;
    if (!ref.mounted) return;
    state = const AppBootstrapState(phase: AppBootstrapPhase.idle);
  }

  Future<void> _executeStartup() async {
    if (!ref.mounted) return;
    final minDisplay = _startMinimumDisplayTimer();
    state = const AppBootstrapState(
      phase: AppBootstrapPhase.checkingSession,
      statusMessage: 'Memeriksa sesi akun...',
    );

    try {
      await ref
          .read(authControllerProvider.notifier)
          .restoreSession()
          .timeout(_config.sessionTimeout);
    } on TimeoutException {
      _cancelMinimumDisplayTimer();
      if (!ref.mounted) return;
      state = const AppBootstrapState(
        phase: AppBootstrapPhase.failed,
        isTimedOut: true,
        errorMessage:
            'Waktu pemeriksaan sesi habis. Periksa koneksi internetmu, lalu coba lagi.',
      );
      return;
    } catch (_) {
      _cancelMinimumDisplayTimer();
      if (!ref.mounted) return;
      state = const AppBootstrapState(
        phase: AppBootstrapPhase.failed,
        errorMessage:
            'Gagal memeriksa sesi akun. Periksa koneksi dan coba lagi.',
      );
      return;
    }

    if (!ref.mounted) return;
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated) {
      // Jika masih ada sesi tersimpan dan restore gagal transien (jaringan/5xx),
      // tampilkan state gagal + Coba Lagi agar sesi sah tidak hilang.
      final stored = await ref
          .read(kcSessionStorageProvider)
          .read()
          .catchError((Object _) => null);
      if (!ref.mounted) return;
      if (stored != null &&
          auth.errorMessage != null &&
          auth.errorMessage!.trim().isNotEmpty) {
        _cancelMinimumDisplayTimer();
        state = AppBootstrapState(
          phase: AppBootstrapPhase.failed,
          errorMessage: auth.errorMessage,
        );
        return;
      }
      // Tidak ada sesi / sesi invalid / profil belum lengkap -> tanpa preload
      // endpoint terproteksi; pastikan durasi minimal splash terpenuhi.
      await minDisplay;
      if (!ref.mounted) return;
      state = const AppBootstrapState(phase: AppBootstrapPhase.ready);
      return;
    }

    await _executePreloadPhase(minimumDisplay: minDisplay);
  }

  Future<void> _executePreloadPhase({Future<void>? minimumDisplay}) async {
    if (!ref.mounted) return;
    final auth = ref.read(authControllerProvider);
    final account = auth.account;
    final session = auth.session;
    if (!auth.isAuthenticated || account == null || session == null) {
      if (minimumDisplay != null) {
        await minimumDisplay;
        if (!ref.mounted) return;
      }
      state = const AppBootstrapState(phase: AppBootstrapPhase.ready);
      return;
    }

    final capturedEpoch = _epoch.current;
    state = const AppBootstrapState(
      phase: AppBootstrapPhase.preloadingData,
      statusMessage: 'Menyiapkan data akun...',
    );

    try {
      await _preloadForRole(
        account: account,
        bearerToken: session.accessToken,
      ).timeout(_config.preloadTimeout);
    } on TimeoutException {
      _cancelMinimumDisplayTimer();
      if (!ref.mounted || !_epoch.isValid(capturedEpoch)) {
        if (ref.mounted) {
          state = const AppBootstrapState(phase: AppBootstrapPhase.ready);
        }
        return;
      }
      state = const AppBootstrapState(
        phase: AppBootstrapPhase.failed,
        isTimedOut: true,
        errorMessage:
            'Waktu pemuatan data awal habis. Periksa koneksi internetmu, lalu coba lagi.',
      );
      return;
    } catch (_) {
      _cancelMinimumDisplayTimer();
      if (!ref.mounted || !_epoch.isValid(capturedEpoch)) {
        if (ref.mounted) {
          state = const AppBootstrapState(phase: AppBootstrapPhase.ready);
        }
        return;
      }
      state = const AppBootstrapState(
        phase: AppBootstrapPhase.failed,
        errorMessage: 'Gagal memuat data awal. Periksa koneksi dan coba lagi.',
      );
      return;
    }

    if (!ref.mounted) return;
    if (!_epoch.isValid(capturedEpoch) ||
        !ref.read(authControllerProvider).isAuthenticated) {
      _cancelMinimumDisplayTimer();
      state = const AppBootstrapState(phase: AppBootstrapPhase.ready);
      return;
    }

    final failureMessage = _validatePreloadedData(account.role);
    if (failureMessage != null) {
      _cancelMinimumDisplayTimer();
      state = AppBootstrapState(
        phase: AppBootstrapPhase.failed,
        errorMessage: failureMessage,
      );
      return;
    }

    if (minimumDisplay != null) {
      await minimumDisplay;
      if (!ref.mounted) return;
      if (!_epoch.isValid(capturedEpoch) ||
          !ref.read(authControllerProvider).isAuthenticated) {
        state = const AppBootstrapState(phase: AppBootstrapPhase.ready);
        return;
      }
    }

    state = AppBootstrapState(
      phase: AppBootstrapPhase.ready,
      preloadedAccountId: account.id,
      preloadedRole: account.role,
      preloadedEpoch: capturedEpoch,
    );
  }

  Future<void> _preloadForRole({
    required AuthAccountDto account,
    required String bearerToken,
  }) async {
    Future<void> preloadPhoto() async {
      if (!account.hasPhoto) return;
      try {
        await ref
            .read(savedProfilePhotoProvider.future)
            .timeout(_config.photoPreloadTimeout);
      } catch (_) {
        // Foto profil opsional saat lambat/gagal sementara; avatar fallback
        // tetap aman dan tidak menahan splash screen selamanya.
      }
    }

    switch (account.role) {
      case KcAccountRole.customer:
        await Future.wait<void>([
          preloadPhoto(),
          ref
              .read(customerHomeControllerProvider.notifier)
              .loadStalls(bearerToken: bearerToken),
          ref
              .read(customerCartControllerProvider.notifier)
              .loadCart(bearerToken: bearerToken),
          ref
              .read(aiAssistantControllerProvider.notifier)
              .restoreHistoryForAccount(account.id),
        ]);
      case KcAccountRole.owner:
        await Future.wait<void>([
          preloadPhoto(),
          ref
              .read(ownerDashboardControllerProvider.notifier)
              .loadDashboard(bearerToken: bearerToken),
          ref
              .read(ownerOrdersControllerProvider.notifier)
              .loadOrders(bearerToken: bearerToken),
        ]);
      case KcAccountRole.admin:
        await Future.wait<void>([
          preloadPhoto(),
          ref
              .read(adminDashboardControllerProvider.notifier)
              .loadDashboard(bearerToken: bearerToken),
          ref
              .read(adminApplicationsControllerProvider.notifier)
              .loadApplications(bearerToken: bearerToken),
        ]);
    }
  }

  String? _validatePreloadedData(KcAccountRole role) {
    switch (role) {
      case KcAccountRole.customer:
        final home = ref.read(customerHomeControllerProvider);
        final cart = ref.read(customerCartControllerProvider);
        if (!home.hasLoaded || home.errorMessage != null) {
          return home.errorMessage ?? 'Gagal memuat daftar kantin. Coba lagi.';
        }
        if (!cart.hasLoaded || cart.errorMessage != null) {
          return cart.errorMessage ?? 'Gagal memuat keranjang. Coba lagi.';
        }
        return null;
      case KcAccountRole.owner:
        final dash = ref.read(ownerDashboardControllerProvider);
        final orders = ref.read(ownerOrdersControllerProvider);
        if (dash.dashboard == null || dash.errorMessage != null) {
          return dash.errorMessage ?? 'Gagal memuat data kantin. Coba lagi.';
        }
        if (!orders.hasLoaded || orders.errorMessage != null) {
          return orders.errorMessage ??
              'Gagal memuat ringkasan pesanan. Coba lagi.';
        }
        return null;
      case KcAccountRole.admin:
        final dash = ref.read(adminDashboardControllerProvider);
        final apps = ref.read(adminApplicationsControllerProvider);
        if (dash.dashboard == null || dash.errorMessage != null) {
          return dash.errorMessage ??
              'Gagal memuat ringkasan Admin. Coba lagi.';
        }
        if (!apps.hasLoaded || apps.errorMessage != null) {
          return apps.errorMessage ??
              'Gagal memuat antrean pengajuan. Coba lagi.';
        }
        return null;
    }
  }
}

final appBootstrapControllerProvider =
    NotifierProvider<AppBootstrapController, AppBootstrapState>(
      AppBootstrapController.new,
    );
