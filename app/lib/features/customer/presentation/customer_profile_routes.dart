import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/router/kc_theme_controller.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_photo_providers.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/customer/application/customer_controllers.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/edit_profile_settings_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/owner_application_page.dart';

Future<String?> Function(String, String) _scopedCredentialChange({
  required WidgetRef ref,
  required bool Function() isMounted,
  required AuthAccountDto account,
  required Future<String?> Function(String, String) change,
}) {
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

void pushCustomerEditProfileSettings({
  required WidgetRef ref,
  required bool Function() isMounted,
  required NavigatorState? Function() readNavigator,
  required AuthAccountDto account,
  required ProfileSettingsSection section,
  required VoidCallback onRequestPasswordReset,
}) {
  final auth = ref.read(authControllerProvider.notifier);
  auth.discardProfileDraft();
  readNavigator()?.push<void>(
    MaterialPageRoute<void>(
      builder: (_) => Consumer(
        builder: (ctx, ref, _) {
          final themeMode = ref.watch(kcThemeModeProvider);
          final authState = ref.watch(authControllerProvider);
          final currentAccount = authState.account ?? account;
          return EditProfileSettingsPage(
            account: currentAccount,
            themeMode: themeMode,
            initialSection: section,
            isLoggingOut: authState.isLoggingOut,
            photoProvider:
                ref.watch(authPhotoPreviewProvider) ??
                ref.watch(savedProfilePhotoProvider).asData?.value,
            hasPendingPhoto: authState.pendingPhotoBytes != null,
            isGooglePhoto:
                account.googlePhoto != null &&
                authState.pendingPhotoBytes == null,
            isSaving: authState.isUploadingPhoto || authState.isPickingPhoto,
            errorMessage: authState.errorMessage,
            onChangePhotoPressed: auth.pickProfilePhoto,
            onSaveName: auth.saveEditedProfile,
            onChangeEmail: _scopedCredentialChange(
              ref: ref,
              isMounted: isMounted,
              account: currentAccount,
              change: auth.changeAccountEmail,
            ),
            onChangePassword: _scopedCredentialChange(
              ref: ref,
              isMounted: isMounted,
              account: currentAccount,
              change: auth.changeAccountPassword,
            ),
            onThemeModeChanged: ref
                .read(kcThemeModeProvider.notifier)
                .setThemeMode,
            onRequestPasswordReset: onRequestPasswordReset,
          );
        },
      ),
    ),
  );
}

void pushCustomerOwnerApplication({
  required WidgetRef ref,
  required NavigatorState? Function() readNavigator,
  required AuthAccountDto account,
  VoidCallback? onEnterOwnerArea,
}) {
  unawaited(
    ref
        .read(customerOwnerApplicationControllerProvider.notifier)
        .ensureLoaded(),
  );
  readNavigator()?.push<void>(
    MaterialPageRoute<void>(
      builder: (_) => Consumer(
        builder: (ctx, ref, _) {
          final appState = ref.watch(
            customerOwnerApplicationControllerProvider,
          );
          return OwnerApplicationPage(
            account: account,
            applicationState: appState,
            onRetry: () => ref
                .read(customerOwnerApplicationControllerProvider.notifier)
                .loadState(),
            onSubmit:
                ({
                  required plannedStallName,
                  required plannedLocation,
                  required reason,
                }) => ref
                    .read(customerOwnerApplicationControllerProvider.notifier)
                    .submit(
                      plannedStallName: plannedStallName,
                      plannedLocation: plannedLocation,
                      reason: reason,
                    ),
            onEnterOwnerArea:
                account.role == KcAccountRole.owner && onEnterOwnerArea != null
                ? () {
                    Navigator.of(ctx).pop();
                    onEnterOwnerArea();
                  }
                : null,
          );
        },
      ),
    ),
  );
}
