import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:kantin_cerdas/core/router/kc_role_router.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/presentation/pages/auth_flow_page.dart';

final roleNavigatorKeysProvider = Provider(
  (ref) => {
    for (final area in KcWorkspaceArea.values)
      area: GlobalKey<NavigatorState>(),
  },
);

String _authLocation(AuthState auth, bool customerMode) {
  if (auth.isInitializing) return '/';
  if (auth.isAuthenticated) {
    final area = resolveWorkspaceArea(
      role: auth.account!.role,
      ownerInCustomerMode: customerMode,
    );
    return '/${area.name}';
  }
  return switch (auth.screen) {
    AuthScreen.registerStep1 => '/register',
    AuthScreen.registerStep2 => '/register/photo',
    AuthScreen.verifyEmail => '/verify-email',
    AuthScreen.forgotPassword => '/forgot-password',
    AuthScreen.resetPassword => '/reset-password',
    _ => '/login',
  };
}

GoRouter createKcAppRouter(
  Ref ref,
  Widget Function(BuildContext, KcWorkspaceArea, int) roleHome,
) {
  const customerPaths = [
    '/customer',
    '/customer/search',
    '/customer/orders',
    '/customer/profile',
  ];
  final keys = ref.watch(roleNavigatorKeysProvider);
  String location() => _authLocation(
    ref.read(authControllerProvider),
    ref.read(kcOwnerInCustomerModeProvider),
  );
  final router = GoRouter(
    initialLocation: '/',
    overridePlatformDefaultLocation: true,
    redirect: (context, state) {
      final target = location();
      if (target == '/customer' && customerPaths.contains(state.uri.path)) {
        return null;
      }
      return state.uri.toString() == target ? null : target;
    },
    routes: [
      for (final path in [
        '/',
        '/login',
        '/register',
        '/register/photo',
        '/verify-email',
        '/forgot-password',
        '/reset-password',
      ])
        GoRoute(
          path: path,
          pageBuilder: (_, state) =>
              NoTransitionPage(key: state.pageKey, child: const AuthFlowPage()),
        ),
      ShellRoute(
        navigatorKey: keys[KcWorkspaceArea.customer],
        builder: (_, _, child) => child,
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (_, _, shell) => shell,
            branches: [
              for (var i = 0; i < customerPaths.length; i++)
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: customerPaths[i],
                      builder: (context, _) =>
                          roleHome(context, KcWorkspaceArea.customer, i),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
      for (final area in [KcWorkspaceArea.owner, KcWorkspaceArea.admin])
        StatefulShellRoute.indexedStack(
          builder: (_, _, shell) => shell,
          branches: [
            StatefulShellBranch(
              navigatorKey: keys[area],
              routes: [
                GoRoute(
                  path: '/${area.name}',
                  builder: (context, _) => roleHome(context, area, 0),
                ),
              ],
            ),
          ],
        ),
    ],
  );
  ref.listen(
    authControllerProvider.select(
      (state) => (
        state.screen,
        state.isInitializing,
        state.isAuthenticated,
        state.verifiedRole,
      ),
    ),
    (_, _) => router.refresh(),
  );
  ref.listen(kcOwnerInCustomerModeProvider, (_, _) => router.refresh());
  ref.onDispose(router.dispose);
  return router;
}
