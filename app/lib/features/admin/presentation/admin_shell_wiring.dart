import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/router/kc_theme_controller.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/admin/application/admin_controllers.dart';
import 'package:kantin_cerdas/features/admin/data/repositories/admin_repository.dart';
import 'package:kantin_cerdas/features/admin/presentation/admin_routes.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_account_page.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_shell_page.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';

class AdminShellWiring {
  AdminShellWiring({
    required this.readRef,
    required this.isMounted,
    required this.readNavigator,
    required this.onRequestPasswordReset,
    required this.onLogout,
  });

  final WidgetRef Function() readRef;
  final bool Function() isMounted;
  final NavigatorState? Function() readNavigator;
  final VoidCallback onRequestPasswordReset;
  final VoidCallback onLogout;

  String get _bearer =>
      readRef().read(authControllerProvider).session?.accessToken ?? '';

  Future<String?> Function(String, String) _scopedCredentialChange(
    WidgetRef ref,
    AuthAccountDto account,
    Future<String?> Function(String, String) change,
  ) {
    final epoch = ref.read(kcSessionEpochProvider);
    final generation = epoch.current;
    return (currentPassword, value) async {
      if (!isMounted() ||
          !epoch.isValid(generation, expectedAccountId: account.id)) {
        return 'Sesi akun telah berubah. Masuk kembali.';
      }
      return change(currentPassword, value);
    };
  }

  void pushAccount(AuthAccountDto account) {
    readNavigator()?.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Consumer(
          builder: (ctx, ref, _) {
            final themeMode = ref.watch(kcThemeModeProvider);
            final authState = ref.watch(authControllerProvider);
            final auth = ref.read(authControllerProvider.notifier);
            final currentAccount = authState.account ?? account;
            return AdminAccountPage(
              account: currentAccount,
              themeMode: themeMode,
              isLoggingOut: authState.isLoggingOut,
              onChangeEmail: _scopedCredentialChange(
                ref,
                currentAccount,
                auth.changeAccountEmail,
              ),
              onChangePassword: _scopedCredentialChange(
                ref,
                currentAccount,
                auth.changeAccountPassword,
              ),
              onThemeModeChanged: ref
                  .read(kcThemeModeProvider.notifier)
                  .setThemeMode,
              onRequestPasswordReset: onRequestPasswordReset,
              onLogout: onLogout,
            );
          },
        ),
      ),
    );
  }

  void pushApplicationDetailById(String applicationId) {
    final ref = readRef();
    ref.read(adminApplicationsControllerProvider.notifier).clearMutationError();
    readNavigator()?.push<void>(
      adminApplicationDetailRoute(
        load: () => ref
            .read(adminRepositoryProvider)
            .getApplication(bearerToken: _bearer, applicationId: applicationId),
      ),
    );
  }

  void pushUserDetailById(String userId) {
    final ref = readRef();
    ref.read(adminUsersControllerProvider.notifier).clearMutationError();
    readNavigator()?.push<void>(
      adminUserDetailRoute(
        load: () => ref
            .read(adminRepositoryProvider)
            .getUser(bearerToken: _bearer, userId: userId),
      ),
    );
  }

  void pushStallDetailById(String stallId) {
    final ref = readRef();
    readNavigator()?.push<void>(
      adminStallDetailRoute(
        load: () => ref
            .read(adminRepositoryProvider)
            .getStall(bearerToken: _bearer, stallId: stallId),
      ),
    );
  }

  Widget buildShell(AuthAccountDto account) => AdminShellPage(
    key: ValueKey(account.id),
    onOpenAccount: () => pushAccount(account),
    onOpenApplicationId: pushApplicationDetailById,
    onOpenApplicationDetail: (app) => pushApplicationDetailById(app.id),
    onOpenUserDetail: (user) => pushUserDetailById(user.id),
    onOpenStallDetail: (stall) => pushStallDetailById(stall.id),
  );
}
