import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_photo_providers.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/presentation/pages/forgot_password_page.dart';
import 'package:kantin_cerdas/features/auth/presentation/pages/login_page.dart';
import 'package:kantin_cerdas/features/auth/presentation/pages/register_step1_page.dart';
import 'package:kantin_cerdas/features/auth/presentation/pages/register_step2_page.dart';
import 'package:kantin_cerdas/features/auth/presentation/pages/reset_password_page.dart';
import 'package:kantin_cerdas/features/auth/presentation/pages/verify_email_page.dart';
import 'package:kantin_cerdas/features/auth/presentation/widgets/account_inactive_sheet.dart';
import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';

/// Penghubung tipis antara [authControllerProvider] dengan keenam layar UI Auth
/// tanpa mengubah layout layar maupun menaruh logic bisnis di layer presentation.
class AuthFlowPage extends ConsumerStatefulWidget {
  const AuthFlowPage({super.key, this.authenticatedBuilder});

  final Widget Function(BuildContext context, AuthAccountDto account)?
  authenticatedBuilder;

  @override
  ConsumerState<AuthFlowPage> createState() => _AuthFlowPageState();
}

class _AuthFlowPageState extends ConsumerState<AuthFlowPage> {
  bool _isInactiveSheetOpen = false;
  int? _lastHandledInactiveNoticeId;

  @override
  Widget build(BuildContext context) {
    ref.listen<AccountInactiveNotice?>(
      authControllerProvider.select((s) => s.inactiveAccountNotice),
      (previous, next) {
        if (next == null ||
            _isInactiveSheetOpen ||
            _lastHandledInactiveNoticeId == next.id) {
          return;
        }
        _isInactiveSheetOpen = true;
        _lastHandledInactiveNoticeId = next.id;
        AccountInactiveSheet.show(
          context,
          message: next.message,
          reason: next.reason,
        ).whenComplete(() {
          _isInactiveSheetOpen = false;
          if (!mounted) return;
          ref
              .read(authControllerProvider.notifier)
              .dismissInactiveAccountNotice();
        });
      },
    );

    final state = ref.watch(authControllerProvider);
    final controller = ref.read(authControllerProvider.notifier);

    if (state.isInitializing) {
      return const Scaffold(
        body: KcLoadingState(message: 'Memeriksa sesi akun...'),
      );
    }

    final busy =
        state.isLoggingOut ||
        state.isSubmitting ||
        state.isGoogleSubmitting ||
        state.isPickingPhoto ||
        state.isUploadingPhoto ||
        state.isCheckingVerification ||
        state.isResendingVerification;
    return PopScope(
      canPop:
          !busy &&
          (state.screen == AuthScreen.login ||
              state.screen == AuthScreen.authenticated),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || busy) return;
        if (state.screen == AuthScreen.registerStep2) {
          controller.goBackFromRegisterStep2();
        } else if (state.screen != AuthScreen.login &&
            state.screen != AuthScreen.authenticated) {
          controller.goToLogin();
        }
      },
      child: switch (state.screen) {
        AuthScreen.login => LoginPage(
          isLoading: state.isSubmitting,
          isGoogleLoading: state.isGoogleSubmitting,
          errorMessage: state.errorMessage,
          onSubmit: (email, password) =>
              controller.login(email: email, password: password),
          onGooglePressed: controller.startGoogleLogin,
          onForgotPasswordPressed: controller.goToForgotPassword,
          onRegisterPressed: controller.goToRegisterStep1,
        ),
        AuthScreen.registerStep1 => RegisterStep1Page(
          initialFullName: state.registrationFullName,
          initialEmail: state.registrationEmail,
          isLoading: state.isSubmitting,
          isGoogleLoading: state.isGoogleSubmitting,
          errorMessage: state.errorMessage,
          onBackPressed: controller.goToLogin,
          onContinue: (fullName, email, password) =>
              controller.registerWithEmail(
                fullName: fullName,
                email: email,
                password: password,
              ),
          onGooglePressed: controller.startGoogleLogin,
          onLoginPressed: controller.goToLogin,
        ),
        AuthScreen.registerStep2 => RegisterStep2Page(
          photoProvider: ref.watch(authPhotoPreviewProvider),
          isGooglePhoto: state.usingGoogleDefaultPhoto,
          isLoading: state.isUploadingPhoto,
          isPickingPhoto: state.isPickingPhoto,
          errorMessage: state.errorMessage,
          onBackPressed: controller.goBackFromRegisterStep2,
          onPickPhotoPressed: controller.pickProfilePhoto,
          onCompletePressed: controller.completeProfileSetup,
        ),
        AuthScreen.verifyEmail => VerifyEmailPage(
          email:
              state.pendingVerificationEmail ?? state.registrationEmail ?? '',
          isChecking: state.isCheckingVerification,
          isResending: state.isResendingVerification,
          statusMessage: state.statusMessage,
          errorMessage: state.errorMessage,
          onBackPressed: controller.goToLogin,
          onCheckVerifiedPressed: controller.checkEmailVerificationStatus,
          onResendPressed:
              (state.pendingVerificationEmail ?? state.registrationEmail) ==
                  null
              ? null
              : controller.resendVerificationEmail,
          onBackToLoginPressed: controller.goToLogin,
        ),
        AuthScreen.forgotPassword => ForgotPasswordPage(
          isLoading: state.isSubmitting,
          isSubmitted: state.forgotPasswordSubmitted,
          errorMessage: state.errorMessage,
          onBackPressed: controller.goToLogin,
          onSubmit: controller.requestPasswordReset,
          onBackToLoginPressed: controller.goToLogin,
        ),
        AuthScreen.resetPassword => ResetPasswordPage(
          viewState: state.resetPasswordViewState,
          isLoading: state.isSubmitting,
          errorMessage: state.errorMessage,
          onBackPressed: controller.goToLogin,
          onSubmit: controller.confirmPasswordReset,
          onRetryCheck: controller.retryPasswordResetLink,
          onRequestNewLinkPressed: controller.goToForgotPassword,
          onBackToLoginPressed: controller.goToLogin,
        ),
        AuthScreen.authenticated =>
          state.account != null && widget.authenticatedBuilder != null
              ? widget.authenticatedBuilder!(context, state.account!)
              : Scaffold(
                  body: KcEmptyState(
                    icon: Icons.verified_user_outlined,
                    title: 'Sesi aktif (${state.account?.role.name ?? '-'})',
                    description: state.account?.email,
                    actionLabel: 'Keluar',
                    onAction: controller.logout,
                  ),
                ),
      },
    );
  }
}
