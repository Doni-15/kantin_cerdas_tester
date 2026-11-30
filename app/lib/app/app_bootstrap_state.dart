import 'package:kantin_cerdas/features/auth/application/auth_state.dart';

const Object _sentinel = Object();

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
