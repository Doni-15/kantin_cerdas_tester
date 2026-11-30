import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kantin_cerdas/core/config/app_config.dart';

import 'package:kantin_cerdas/features/auth/application/auth_state.dart';

/// Area workspace root yang diizinkan berdasarkan role otoritatif backend.
enum KcWorkspaceArea { customer, owner, admin }

/// Menentukan area workspace yang sah dari role backend (`AGENTS.md`, `AUTH-003`,
/// `ADMIN-005`).
///
/// - `customer` -> selalu `customer` (tidak dapat eskalasi ke Owner/Admin).
/// - `owner` -> default `owner`, boleh beralih ke tampilan `customer` tanpa
///   mengubah role DB atau memaksa logout (`UI-OWNER-008`).
/// - `admin` -> selalu `admin` (`ADMIN-005`).
KcWorkspaceArea resolveWorkspaceArea({
  required KcAccountRole role,
  required bool ownerInCustomerMode,
}) {
  return switch (role) {
    KcAccountRole.customer => KcWorkspaceArea.customer,
    KcAccountRole.owner =>
      ownerInCustomerMode ? KcWorkspaceArea.customer : KcWorkspaceArea.owner,
    KcAccountRole.admin => KcWorkspaceArea.admin,
  };
}

/// Preferensi tampilan UI lokal bagi Owner untuk beralih ke shell Customer
/// dan kembali ke area Owner tanpa mengubah role DB atau logout.
class KcOwnerWorkspaceToggleController extends Notifier<bool> {
  @override
  bool build() => false;

  void enterCustomerMode() => state = true;

  void enterOwnerMode() => state = false;

  void reset() => state = false;
}

final kcOwnerInCustomerModeProvider =
    NotifierProvider<KcOwnerWorkspaceToggleController, bool>(
      KcOwnerWorkspaceToggleController.new,
    );

enum KcDeepLinkType { passwordReset, emailVerification, emailChange }

class KcDeepLinkIntent {
  const KcDeepLinkIntent({required this.type, this.tokenHash});

  final KcDeepLinkType type;
  final String? tokenHash;
}

/// Mem-parse deep link Auth (reset password, verifikasi, dan perubahan email) dari URI masuk.
KcDeepLinkIntent? parseAppDeepLink(Uri uri, {required String emailHost}) {
  if (uri.userInfo.isNotEmpty || uri.hasPort) return null;
  final custom =
      uri.scheme == KcAppConfig.androidOAuthScheme && uri.host == 'auth';
  final hosted =
      emailHost.isNotEmpty &&
      uri.scheme == 'https' &&
      uri.host == emailHost.toLowerCase();
  if (!custom && !hosted) return null;
  final type = switch (uri.path) {
    '/auth/reset-password' ||
    '/reset-password' when hosted => KcDeepLinkType.passwordReset,
    '/auth/verify-email' || '/verify-email' => KcDeepLinkType.emailVerification,
    '/auth/change-email' when hosted => KcDeepLinkType.emailChange,
    _ => null,
  };
  if (type == null) return null;
  if (type == KcDeepLinkType.emailChange) {
    final String? token;
    try {
      final tokens = uri.queryParametersAll['token_hash'];
      token = tokens?.length == 1 ? tokens!.single : null;
    } on FormatException {
      return KcDeepLinkIntent(type: type);
    }
    return KcDeepLinkIntent(
      type: type,
      tokenHash:
          !uri.hasFragment &&
              token != null &&
              RegExp(r'^[A-Za-z0-9_-]{32,256}$').hasMatch(token)
          ? token
          : null,
    );
  }
  final token = uri.queryParameters['token_hash'];
  return KcDeepLinkIntent(
    type: type,
    tokenHash: token == null || token.isEmpty ? null : token,
  );
}
