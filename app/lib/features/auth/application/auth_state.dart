import 'dart:typed_data';

import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';

export 'package:kantin_cerdas/features/auth/data/models/auth_models.dart'
    show AuthAccountDto, KcAccountRole;

/// Layar aktif dalam alur autentikasi.
enum AuthScreen {
  login,
  registerStep1,
  registerStep2,
  verifyEmail,
  forgotPassword,
  resetPassword,
  authenticated,
}

enum ResetPasswordViewState {
  checking,
  checkFailed,
  valid,
  invalidLink,
  success,
}

const Object _sentinel = Object();

/// Pemberitahuan terstruktur saat login ditolak karena akun dinonaktifkan Admin.
class AccountInactiveNotice {
  const AccountInactiveNotice({
    required this.id,
    required this.message,
    this.reason,
  });

  final int id;
  final String message;
  final String? reason;
}

/// State tunggal alur autentikasi yang dikelola [AuthController].
///
/// Role (`account.role`) dan status profil/verifikasi selalu berasal dari
/// respons otoritatif backend Shelf, tidak pernah ditentukan oleh UI.
class AuthState {
  const AuthState({
    this.screen = AuthScreen.login,
    this.session,
    this.account,
    this.profilePhotoBytes,
    this.isInitializing = false,
    this.isLoggingOut = false,
    this.isSubmitting = false,
    this.isGoogleSubmitting = false,
    this.isCheckingVerification = false,
    this.isResendingVerification = false,
    this.isUploadingPhoto = false,
    this.isPickingPhoto = false,
    this.forgotPasswordSubmitted = false,
    this.resetPasswordViewState = ResetPasswordViewState.invalidLink,
    this.activeResetTokenHash,
    this.pendingVerificationEmail,
    this.registrationFullName,
    this.registrationEmail,
    this.pendingPhotoBytes,
    this.pendingPhotoMimeType,
    this.usingGoogleDefaultPhoto = false,
    this.statusMessage,
    this.errorMessage,
    this.inactiveAccountNotice,
  });

  factory AuthState.initial() => const AuthState();

  final AuthScreen screen;
  final AuthSessionDto? session;
  final AuthAccountDto? account;
  final Uint8List? profilePhotoBytes;
  final bool isInitializing;
  final bool isLoggingOut;
  final bool isSubmitting;
  final bool isGoogleSubmitting;
  final bool isCheckingVerification;
  final bool isResendingVerification;
  final bool isUploadingPhoto;
  final bool isPickingPhoto;
  final bool forgotPasswordSubmitted;
  final ResetPasswordViewState resetPasswordViewState;
  final String? activeResetTokenHash;
  final String? pendingVerificationEmail;
  final String? registrationFullName;
  final String? registrationEmail;
  final Uint8List? pendingPhotoBytes;
  final String? pendingPhotoMimeType;
  final bool usingGoogleDefaultPhoto;
  final String? statusMessage;
  final String? errorMessage;
  final AccountInactiveNotice? inactiveAccountNotice;

  bool get isAuthenticated =>
      screen == AuthScreen.authenticated &&
      session != null &&
      account != null &&
      account!.profileComplete;

  KcAccountRole? get verifiedRole => account?.role;

  AuthState copyWith({
    AuthScreen? screen,
    Object? session = _sentinel,
    Object? account = _sentinel,
    Object? profilePhotoBytes = _sentinel,
    bool? isInitializing,
    bool? isLoggingOut,
    bool? isSubmitting,
    bool? isGoogleSubmitting,
    bool? isCheckingVerification,
    bool? isResendingVerification,
    bool? isUploadingPhoto,
    bool? isPickingPhoto,
    bool? forgotPasswordSubmitted,
    ResetPasswordViewState? resetPasswordViewState,
    Object? activeResetTokenHash = _sentinel,
    Object? pendingVerificationEmail = _sentinel,
    Object? registrationFullName = _sentinel,
    Object? registrationEmail = _sentinel,
    Object? pendingPhotoBytes = _sentinel,
    Object? pendingPhotoMimeType = _sentinel,
    bool? usingGoogleDefaultPhoto,
    Object? statusMessage = _sentinel,
    Object? errorMessage = _sentinel,
    Object? inactiveAccountNotice = _sentinel,
  }) {
    return AuthState(
      screen: screen ?? this.screen,
      session: identical(session, _sentinel)
          ? this.session
          : session as AuthSessionDto?,
      account: identical(account, _sentinel)
          ? this.account
          : account as AuthAccountDto?,
      profilePhotoBytes: identical(profilePhotoBytes, _sentinel)
          ? this.profilePhotoBytes
          : profilePhotoBytes as Uint8List?,
      isInitializing: isInitializing ?? this.isInitializing,
      isLoggingOut: isLoggingOut ?? this.isLoggingOut,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      isGoogleSubmitting: isGoogleSubmitting ?? this.isGoogleSubmitting,
      isCheckingVerification:
          isCheckingVerification ?? this.isCheckingVerification,
      isResendingVerification:
          isResendingVerification ?? this.isResendingVerification,
      isPickingPhoto: isPickingPhoto ?? this.isPickingPhoto,
      isUploadingPhoto: isUploadingPhoto ?? this.isUploadingPhoto,
      forgotPasswordSubmitted:
          forgotPasswordSubmitted ?? this.forgotPasswordSubmitted,
      resetPasswordViewState:
          resetPasswordViewState ?? this.resetPasswordViewState,
      activeResetTokenHash: identical(activeResetTokenHash, _sentinel)
          ? this.activeResetTokenHash
          : activeResetTokenHash as String?,
      pendingVerificationEmail: identical(pendingVerificationEmail, _sentinel)
          ? this.pendingVerificationEmail
          : pendingVerificationEmail as String?,
      registrationFullName: identical(registrationFullName, _sentinel)
          ? this.registrationFullName
          : registrationFullName as String?,
      registrationEmail: identical(registrationEmail, _sentinel)
          ? this.registrationEmail
          : registrationEmail as String?,
      pendingPhotoBytes: identical(pendingPhotoBytes, _sentinel)
          ? this.pendingPhotoBytes
          : pendingPhotoBytes as Uint8List?,
      pendingPhotoMimeType: identical(pendingPhotoMimeType, _sentinel)
          ? this.pendingPhotoMimeType
          : pendingPhotoMimeType as String?,
      usingGoogleDefaultPhoto:
          usingGoogleDefaultPhoto ?? this.usingGoogleDefaultPhoto,
      statusMessage: identical(statusMessage, _sentinel)
          ? this.statusMessage
          : statusMessage as String?,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
      inactiveAccountNotice: identical(inactiveAccountNotice, _sentinel)
          ? this.inactiveAccountNotice
          : inactiveAccountNotice as AccountInactiveNotice?,
    );
  }
}
