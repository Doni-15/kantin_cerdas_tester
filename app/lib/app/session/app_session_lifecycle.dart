import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/app/notifications/app_order_notification_wiring.dart';
import 'package:kantin_cerdas/app/session/app_session_resources.dart';
import 'package:kantin_cerdas/core/router/kc_app_router.dart';
import 'package:kantin_cerdas/core/router/kc_role_router.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/notifications/application/realtime_order_sync_controller.dart';

class AppSessionLifecycle {
  AppSessionLifecycle({
    required this.readRef,
    required this.readContext,
    required this.isMounted,
    required this.notifications,
  });

  final WidgetRef Function() readRef;
  final BuildContext Function() readContext;
  final bool Function() isMounted;
  final AppOrderNotificationWiring notifications;

  String? _syncedUserId;
  KcAccountRole? _syncedRole;
  int? _syncedEpoch;
  Future<bool> _deviceCleanup = Future.value(true);
  String? _syncedAccessToken;
  Future<void>? _logoutInFlight;
  Completer<void>? _logoutMarker;

  Future<void> syncSessionSideEffects(AuthState next) async {
    final ref = readRef();
    final session = next.session;
    final account = next.account;
    final isAuth =
        next.screen == AuthScreen.authenticated &&
        session != null &&
        account != null &&
        account.profileComplete &&
        !next.isLoggingOut;

    final epoch = ref.read(kcSessionEpochProvider);
    final scopeChanged =
        _syncedUserId != null &&
        (!isAuth ||
            _syncedUserId != account.id ||
            _syncedRole != account.role ||
            _syncedEpoch != epoch.current);
    if (scopeChanged) {
      final previousUserId = _syncedUserId;
      // A role update can retain the same Supabase session. Without an
      // acknowledged binding, a late DELETE could revoke the new role.
      final roleRebind =
          isAuth && previousUserId == account.id && _syncedRole != account.role;
      _deviceCleanup = ref
          .read(realtimeOrderSyncControllerProvider.notifier)
          .cleanupOnLogout(
            bearerToken: _syncedAccessToken,
            afterMarker: _logoutMarker?.future,
            revokeUnconfirmed: !roleRebind,
          );
      if (isAuth) {
        for (final key in ref.read(roleNavigatorKeysProvider).values) {
          key.currentState?.popUntil((route) => route.isFirst);
        }
      }
      _resetAllSessionScopedState(previousUserId: previousUserId);
    }
    if (!isAuth) {
      if (!next.isLoggingOut &&
          next.account == null &&
          ref.read(kcOwnerInCustomerModeProvider)) {
        ref.read(kcOwnerInCustomerModeProvider.notifier).reset();
      }
      return;
    }

    if (_syncedUserId == account.id && _syncedRole == account.role) {
      // Sinkronkan access token baru hasil runtime refresh ke realtime controller.
      if (_syncedAccessToken != session.accessToken) {
        _syncedAccessToken = session.accessToken;
        ref
            .read(realtimeOrderSyncControllerProvider.notifier)
            .updateBearerToken(session.accessToken);
      }
      return;
    }

    final generation = epoch.current;
    _syncedEpoch = generation;
    _syncedRole = account.role;
    _syncedUserId = account.id;
    _syncedAccessToken = session.accessToken;

    preloadRoleSessionResources(ref, account, generation);

    // Admin dikecualikan dari realtime/push (ADMIN-005).
    if (account.role != KcAccountRole.admin) {
      await _deviceCleanup;
      if (!isMounted() || !epoch.isValid(generation)) return;
      final activeSession = ref.read(authControllerProvider).session;
      if (activeSession == null) return;
      await ref
          .read(realtimeOrderSyncControllerProvider.notifier)
          .startForSession(
            session: activeSession,
            onAuthoritativeRefresh: notifications.handleAuthoritativeRefresh,
            onSessionRevoked: (_) => unawaited(handleServerSessionRevoked()),
          );

      await notifications.checkInitialMessageIfNeeded(generation);
    }
  }

  Future<void> handleServerSessionRevoked() async {
    if (_logoutInFlight != null) return;
    await readRef().read(authControllerProvider.notifier).forceSessionExpired();
  }

  void _resetAllSessionScopedState({String? previousUserId}) {
    final userIdToClear = previousUserId ?? _syncedUserId;
    _syncedUserId = null;
    _syncedRole = null;
    _syncedEpoch = null;
    _syncedAccessToken = null;
    resetAllSessionScopedResources(
      ref: readRef(),
      context: readContext(),
      previousUserId: userIdToClear,
      onResetPush: notifications.resetForSessionChange,
    );
  }

  Future<void> performFullLogout({AuthScreen targetScreen = AuthScreen.login}) {
    final existing = _logoutInFlight;
    if (existing != null) {
      return existing;
    }

    final completion = Completer<void>();
    _logoutInFlight = completion.future;
    completion.complete(_executeFullLogout(targetScreen: targetScreen));
    return completion.future;
  }

  Future<void> _executeFullLogout({required AuthScreen targetScreen}) async {
    final marker = _logoutMarker = Completer<void>();
    try {
      final result = await readRef()
          .read(authControllerProvider.notifier)
          .logout(
            targetScreen: targetScreen,
            beforeRemoteLogout: (_) {
              marker.complete();
              return _deviceCleanup;
            },
          );
      final statusMsg = result.statusMessage;
      if (isMounted() && statusMsg != null && statusMsg.isNotEmpty) {
        final messenger = ScaffoldMessenger.maybeOf(readContext());
        messenger
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(statusMsg)));
      }
    } finally {
      if (!marker.isCompleted) marker.complete();
      _logoutMarker = null;
      _logoutInFlight = null;
    }
  }
}
