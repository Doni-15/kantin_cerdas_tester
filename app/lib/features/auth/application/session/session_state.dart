import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';

const Object _sentinel = Object();

class SessionState {
  const SessionState({
    this.session,
    this.account,
    this.isInitializing = false,
    this.isLoggingOut = false,
  });

  final AuthSessionDto? session;
  final AuthAccountDto? account;
  final bool isInitializing;
  final bool isLoggingOut;

  KcAccountRole? get verifiedRole => account?.role;

  SessionState copyWith({
    Object? session = _sentinel,
    Object? account = _sentinel,
    bool? isInitializing,
    bool? isLoggingOut,
  }) {
    return SessionState(
      session: identical(session, _sentinel)
          ? this.session
          : session as AuthSessionDto?,
      account: identical(account, _sentinel)
          ? this.account
          : account as AuthAccountDto?,
      isInitializing: isInitializing ?? this.isInitializing,
      isLoggingOut: isLoggingOut ?? this.isLoggingOut,
    );
  }
}
