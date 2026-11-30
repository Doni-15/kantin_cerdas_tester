import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/app/app_startup.dart';
import 'package:kantin_cerdas/app/notifications/app_order_notification_wiring.dart';
import 'package:kantin_cerdas/app/session/app_session_lifecycle.dart';
import 'package:kantin_cerdas/core/router/kc_app_router.dart';
import 'package:kantin_cerdas/core/router/kc_role_router.dart';
import 'package:kantin_cerdas/features/admin/presentation/admin_shell_wiring.dart';
import 'package:kantin_cerdas/features/ai/application/ai_controller.dart';
import 'package:kantin_cerdas/features/ai/presentation/ai_routes.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/customer/application/customer_media.dart';
import 'package:kantin_cerdas/features/customer/presentation/customer_shell_wiring.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/edit_profile_settings_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/owner_shell_wiring.dart';

/// Composition root produksi yang menyambungkan:
/// Splash/Session Restore -> Auth Flow -> Role Router otoritatif
/// (`CustomerShellPage` / `OwnerShellPage` / `AdminShellPage`) -> Subhalaman ->
/// Deep Link & Realtime/Push Coordinator (`ORDER-017A`, `ADMIN-005`, `R2`).
class KantinCerdasRoot extends ConsumerStatefulWidget {
  const KantinCerdasRoot({
    super.key,
    required this.child,
    required this.rootNavigatorKey,
    this.autoRestoreSession = true,
    this.initialDeepLink,
  });

  final bool autoRestoreSession;
  final Uri? initialDeepLink;
  final Widget child;
  final GlobalKey<NavigatorState> rootNavigatorKey;

  static Widget roleHome(BuildContext context, KcWorkspaceArea area, int tab) =>
      context.findAncestorStateOfType<_KantinCerdasRootState>()!._roleHome(
        area,
        tab,
      );

  @override
  ConsumerState<KantinCerdasRoot> createState() => _KantinCerdasRootState();
}

class _KantinCerdasRootState extends ConsumerState<KantinCerdasRoot> {
  late final AppStartupCoordinator _startup;
  late final AppOrderNotificationWiring _notifications;
  late final AppSessionLifecycle _sessionLifecycle;
  late final CustomerShellWiring _customerWiring;
  late final OwnerShellWiring _ownerWiring;
  late final AdminShellWiring _adminWiring;

  @override
  void initState() {
    super.initState();
    _startup = AppStartupCoordinator(
      readRef: () => ref,
      readContext: () => context,
      isMounted: () => mounted,
      readRootNavigatorKey: () => widget.rootNavigatorKey,
      readAutoRestoreSession: () => widget.autoRestoreSession,
      readInitialDeepLink: () => widget.initialDeepLink,
    );
    _customerWiring = CustomerShellWiring(
      readRef: () => ref,
      isMounted: () => mounted,
      readNavigator: () => _roleNavigator,
      onLogout: () => unawaited(_sessionLifecycle.performFullLogout()),
      onRequestPasswordReset: () => unawaited(
        _sessionLifecycle.performFullLogout(
          targetScreen: AuthScreen.forgotPassword,
        ),
      ),
      onOpenAssistant: _pushFoodAssistant,
      onEnterOwnerMode: () =>
          ref.read(kcOwnerInCustomerModeProvider.notifier).enterOwnerMode(),
    );
    _ownerWiring = OwnerShellWiring(
      readRef: () => ref,
      isMounted: () => mounted,
      readNavigator: () => _roleNavigator,
      onOpenAccountInfo: (account) => _customerWiring.pushEditProfileSettings(
        account,
        ProfileSettingsSection.editProfile,
      ),
      onOpenSettings: (account) => _customerWiring.pushEditProfileSettings(
        account,
        ProfileSettingsSection.settings,
      ),
      onSwitchToCustomer: () =>
          ref.read(kcOwnerInCustomerModeProvider.notifier).enterCustomerMode(),
      onLogout: () => unawaited(_sessionLifecycle.performFullLogout()),
      invalidateCustomerPhoto: (target) =>
          ref.invalidate(customerPhotoProvider(target)),
    );
    _adminWiring = AdminShellWiring(
      readRef: () => ref,
      isMounted: () => mounted,
      readNavigator: () => _roleNavigator,
      onRequestPasswordReset: () => unawaited(
        _sessionLifecycle.performFullLogout(
          targetScreen: AuthScreen.forgotPassword,
        ),
      ),
      onLogout: () => unawaited(_sessionLifecycle.performFullLogout()),
    );
    _notifications = AppOrderNotificationWiring(
      readRef: () => ref,
      readContext: () => context,
      isMounted: () => mounted,
      onOpenCustomerOrderDetail: _customerWiring.pushOrderDetailById,
      onOpenOwnerOrderDetail: _ownerWiring.pushOrderDetailById,
    );
    _sessionLifecycle = AppSessionLifecycle(
      readRef: () => ref,
      readContext: () => context,
      isMounted: () => mounted,
      notifications: _notifications,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _notifications.attach();
      unawaited(_startup.initialize());
    });
  }

  @override
  void dispose() {
    _startup.dispose();
    _notifications.dispose();
    super.dispose();
  }

  void _pushFoodAssistant() {
    unawaited(
      ref.read(aiAssistantControllerProvider.notifier).ensureStatusLoaded(),
    );
    _roleNavigator?.push<void>(
      foodAssistantRoute(onOpenMenuDetail: _customerWiring.pushMenuDetailById),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authControllerProvider, (_, next) {
      unawaited(_sessionLifecycle.syncSessionSideEffects(next));
    });

    return widget.child;
  }

  NavigatorState? get _roleNavigator {
    final auth = ref.read(authControllerProvider);
    if (!auth.isAuthenticated) return null;
    final area = resolveWorkspaceArea(
      role: auth.account!.role,
      ownerInCustomerMode: ref.read(kcOwnerInCustomerModeProvider),
    );
    return ref.read(roleNavigatorKeysProvider)[area]?.currentState;
  }

  Widget _roleHome(KcWorkspaceArea area, int tab) => Consumer(
    builder: (_, ref, _) {
      final auth = ref.watch(authControllerProvider);
      final account = auth.account;
      if (!auth.isAuthenticated || account == null) {
        return const SizedBox.shrink();
      }
      return switch (area) {
        KcWorkspaceArea.customer => _customerWiring.buildShell(
          account: account,
          tabIndex: tab,
          isLoggingOut: auth.isLoggingOut,
        ),
        KcWorkspaceArea.owner => _ownerWiring.buildShell(ref, account),
        KcWorkspaceArea.admin => _adminWiring.buildShell(account),
      };
    },
  );
}
