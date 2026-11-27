import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/app/kantin_cerdas_app.dart';
import 'package:kantin_cerdas/core/router/kc_role_router.dart';
import 'package:kantin_cerdas/core/router/kc_theme_controller.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_shell_page.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/customer_shell_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_shell_page.dart';

class _PreAuthenticatedAuthController extends AuthController {
  _PreAuthenticatedAuthController(this._role);

  final KcAccountRole _role;

  @override
  AuthState build() {
    final account = AuthAccountDto(
      id: 'user-${_role.name}',
      email: '${_role.name}@kampus.ac.id',
      displayName: 'Akun ${_role.name}',
      role: _role,
      hasPhoto: false,
      canManageCredentials: true,
      profileComplete: true,
    );
    return AuthState(
      screen: AuthScreen.authenticated,
      session: AuthSessionDto(
        accessToken: 'token-${_role.name}',
        refreshToken: 'refresh-${_role.name}',
        expiresAt: DateTime.utc(2026, 12, 1),
        account: account,
      ),
      account: account,
    );
  }
}

void main() {
  group('KcRoleRouter & DeepLink Parser', () {
    test(
      'resolveWorkspaceArea menjaga otorisasi role dan mendukung Owner <-> Customer tanpa ubah role DB',
      () {
        expect(
          resolveWorkspaceArea(
            role: KcAccountRole.customer,
            ownerInCustomerMode: false,
          ),
          KcWorkspaceArea.customer,
        );
        expect(
          resolveWorkspaceArea(
            role: KcAccountRole.customer,
            ownerInCustomerMode: true,
          ),
          KcWorkspaceArea.customer,
        );
        expect(
          resolveWorkspaceArea(
            role: KcAccountRole.owner,
            ownerInCustomerMode: false,
          ),
          KcWorkspaceArea.owner,
        );
        expect(
          resolveWorkspaceArea(
            role: KcAccountRole.owner,
            ownerInCustomerMode: true,
          ),
          KcWorkspaceArea.customer,
        );
        expect(
          resolveWorkspaceArea(
            role: KcAccountRole.admin,
            ownerInCustomerMode: true,
          ),
          KcWorkspaceArea.admin,
        );
      },
    );

    test('parseAppDeepLink mengenali reset password & verifikasi email', () {
      final reset = parseAppDeepLink(
        Uri.parse(
          'https://app.kantincerdas.id/reset-password?type=recovery&token_hash=abc123',
        ),
        emailHost: 'app.kantincerdas.id',
      );
      expect(reset?.type, KcDeepLinkType.passwordReset);
      expect(reset?.tokenHash, 'abc123');
      for (final address in [
        'https://other.test/auth/reset-password',
        'http://app.kantincerdas.id/auth/verify-email',
        'https://app.kantincerdas.id/unknown?type=recovery',
      ]) {
        expect(
          parseAppDeepLink(
            Uri.parse(address),
            emailHost: 'app.kantincerdas.id',
          ),
          isNull,
        );
      }

      final verify = parseAppDeepLink(
        Uri.parse('https://app.kantincerdas.id/verify-email?type=signup'),
        emailHost: 'app.kantincerdas.id',
      );
      expect(verify?.type, KcDeepLinkType.emailVerification);
    });
  });

  group('Final App Wiring (Role Shells, Owner<->Customer Toggle, ThemeMode)', () {
    testWidgets(
      'Redirect menolak URL privat tanpa sesi dan mengikuti navigasi auth',
      (tester) async {
        await tester.pumpWidget(
          const ProviderScope(
            child: KantinCerdasApp(autoRestoreSession: false),
          ),
        );
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(KantinCerdasApp)),
        );
        final router = container.read(kcAppRouterProvider);
        router.go('/admin');
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/login');
        final auth = container.read(authControllerProvider.notifier);
        auth.goToForgotPassword();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/forgot-password');
        router.go('/owner');
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/forgot-password');
      },
    );

    testWidgets('Role Customer merender CustomerShellPage dengan FAB robot', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _PreAuthenticatedAuthController(KcAccountRole.customer),
            ),
          ],
          child: const KantinCerdasApp(autoRestoreSession: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CustomerShellPage), findsOneWidget);
      expect(find.byIcon(Icons.smart_toy_rounded), findsOneWidget);
    });

    testWidgets(
      'Role Owner merender OwnerShellPage dan dapat beralih ke CustomerShellPage tanpa ubah role DB / logout',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(
                () => _PreAuthenticatedAuthController(KcAccountRole.owner),
              ),
            ],
            child: const KantinCerdasApp(autoRestoreSession: false),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(OwnerShellPage), findsOneWidget);
        expect(find.byIcon(Icons.smart_toy_rounded), findsNothing);

        final container = ProviderScope.containerOf(
          tester.element(find.byType(KantinCerdasApp)),
        );
        container
            .read(kcOwnerInCustomerModeProvider.notifier)
            .enterCustomerMode();
        await tester.pumpAndSettle();

        expect(find.byType(CustomerShellPage), findsOneWidget);
        expect(
          container.read(authControllerProvider).account?.role,
          KcAccountRole.owner,
        );

        // Kembali ke Area Owner
        container.read(kcOwnerInCustomerModeProvider.notifier).enterOwnerMode();
        await tester.pumpAndSettle();
        expect(find.byType(OwnerShellPage), findsOneWidget);
      },
    );

    testWidgets('Role Admin merender AdminShellPage tanpa FAB', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _PreAuthenticatedAuthController(KcAccountRole.admin),
            ),
          ],
          child: const KantinCerdasApp(autoRestoreSession: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AdminShellPage), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
    });

    testWidgets(
      'kcThemeModeProvider memperbarui MaterialApp.themeMode secara langsung',
      (tester) async {
        await tester.pumpWidget(
          const ProviderScope(
            child: KantinCerdasApp(autoRestoreSession: false),
          ),
        );
        final container = ProviderScope.containerOf(
          tester.element(find.byType(KantinCerdasApp)),
        );

        expect(
          tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
          ThemeMode.system,
        );

        container
            .read(kcThemeModeProvider.notifier)
            .setThemeMode(ThemeMode.dark);
        await tester.pumpAndSettle();
        expect(
          tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
          ThemeMode.dark,
        );

        container
            .read(kcThemeModeProvider.notifier)
            .setThemeMode(ThemeMode.light);
        await tester.pumpAndSettle();
        expect(
          tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
          ThemeMode.light,
        );
      },
    );
  });
}
