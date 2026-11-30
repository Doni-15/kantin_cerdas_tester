import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kantin_cerdas/core/session/kc_auth_refresh_bridge.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';

import 'auth_state.dart';
import 'credentials/credentials_controller.dart';
import 'flow/auth_flow_controller.dart';
import 'operations/auth_mutation_guard.dart';
import 'password_recovery/password_recovery_controller.dart';
import 'profile/profile_edit_controller.dart';
import 'profile/profile_photo_draft_controller.dart';
import 'profile/profile_setup_controller.dart';
import 'registration/registration_controller.dart';
import 'session/kc_logout_result.dart';
import 'session/session_installation_controller.dart';
import 'session/session_refresh_controller.dart';
import 'session/session_restore_controller.dart';
import 'session/session_termination_controller.dart';
import 'sign_in/sign_in_controller.dart';
import 'verification/email_verification_controller.dart';

export 'session/kc_logout_result.dart';

class _AuthControllerCollaborators {
  _AuthControllerCollaborators({
    required this.credentials,
    required this.flow,
    required this.passwordRecovery,
    required this.profileEdit,
    required this.profilePhotoDraft,
    required this.profileSetup,
    required this.registration,
    required this.sessionInstallation,
    required this.sessionRefresh,
    required this.sessionRestore,
    required this.sessionTermination,
    required this.signIn,
    required this.emailVerification,
  });

  final CredentialsController credentials;
  final AuthFlowController flow;
  final PasswordRecoveryController passwordRecovery;
  final ProfileEditController profileEdit;
  final ProfilePhotoDraftController profilePhotoDraft;
  final ProfileSetupController profileSetup;
  final RegistrationController registration;
  final SessionInstallationController sessionInstallation;
  final SessionRefreshController sessionRefresh;
  final SessionRestoreController sessionRestore;
  final SessionTerminationController sessionTermination;
  final SignInController signIn;
  final EmailVerificationController emailVerification;
}

/// Composition point dan state owner fitur Authentication.
///
/// Implementasi operasi Authentication didelegasikan kepada
/// controller berdasarkan tanggung jawab masing-masing.
class AuthController extends Notifier<AuthState> {
  late final _AuthControllerCollaborators _collaborators = _createCollaborators();

  _AuthControllerCollaborators _createCollaborators() {
    final mutationGuard = AuthMutationGuard();

    Ref readRef() => ref;

    AuthState readState() => state;

    void writeState(AuthState value) => state = value;

    // Dependency yang saling berkoordinasi melalui callback.
    late final SessionInstallationController installation;
    late final SessionRefreshController refresh;
    late final SessionTerminationController termination;
    late final EmailVerificationController verification;

    bool isLoggingOut() => termination.isLoggingOut;

    installation = SessionInstallationController(
      readRef: readRef,
      readState: readState,
      writeState: writeState,
      clearVerificationToken: () => verification.clearVerificationToken(),
      clearPreviousBearer: () => refresh.clearPreviousBearer(),
    );

    refresh = SessionRefreshController(
      readRef: readRef,
      readState: readState,
      writeState: writeState,
      readInstallEpoch: () => installation.installEpoch,
      forceSessionExpired: forceSessionExpired,
      isLoggingOut: isLoggingOut,
    );

    verification = EmailVerificationController(
      readRef: readRef,
      readState: readState,
      writeState: writeState,
      mutationGuard: mutationGuard,
      applyVerifiedSession: installation.applyVerifiedSession,
      verifyEmailLink: verifyEmailLink,
      isLoggingOut: isLoggingOut,
    );

    termination = SessionTerminationController(
      readRef: readRef,
      readState: readState,
      writeState: writeState,
      mutationGuard: mutationGuard,
      clearPreviousBearer: refresh.clearPreviousBearer,
      clearVerificationToken: verification.clearVerificationToken,
      clearRefreshInFlight: refresh.clearRefreshInFlight,
      clearInstallEpoch: installation.clearInstallEpoch,
    );

    final sessionRestore = SessionRestoreController(
      readRef: readRef,
      readState: readState,
      writeState: writeState,
      mutationGuard: mutationGuard,
      applyVerifiedSession: installation.applyVerifiedSession,
      forceSessionExpired: forceSessionExpired,
      isLoggingOut: isLoggingOut,
    );

    final signIn = SignInController(
      readRef: readRef,
      readState: readState,
      writeState: writeState,
      mutationGuard: mutationGuard,
      applyVerifiedSession: installation.applyVerifiedSession,
      isLoggingOut: isLoggingOut,
    );

    final registration = RegistrationController(
      readRef: readRef,
      readState: readState,
      writeState: writeState,
      mutationGuard: mutationGuard,
      isLoggingOut: isLoggingOut,
    );

    final passwordRecovery = PasswordRecoveryController(
      readRef: readRef,
      readState: readState,
      writeState: writeState,
      mutationGuard: mutationGuard,
      isLoggingOut: isLoggingOut,
      openPasswordResetLink: openPasswordResetLink,
    );

    final credentials = CredentialsController(
      readRef: readRef,
      readState: readState,
      writeState: writeState,
      mutationGuard: mutationGuard,
      clearPreviousBearer: refresh.clearPreviousBearer,
      isLoggingOut: isLoggingOut,
    );

    final profilePhotoDraft = ProfilePhotoDraftController(
      readRef: readRef,
      readState: readState,
      writeState: writeState,
      mutationGuard: mutationGuard,
      isLoggingOut: isLoggingOut,
      selectLocalProfilePhoto: selectLocalProfilePhoto,
    );

    final profileSetup = ProfileSetupController(
      readRef: readRef,
      readState: readState,
      writeState: writeState,
      mutationGuard: mutationGuard,
      isLoggingOut: isLoggingOut,
    );

    final profileEdit = ProfileEditController(
      readRef: readRef,
      readState: readState,
      writeState: writeState,
      mutationGuard: mutationGuard,
      clearPreviousBearer: refresh.clearPreviousBearer,
      isLoggingOut: isLoggingOut,
    );

    final flow = AuthFlowController(
      readState: readState,
      writeState: writeState,
      clearVerificationToken: verification.clearVerificationToken,
    );

    return _AuthControllerCollaborators(
      credentials: credentials,
      flow: flow,
      passwordRecovery: passwordRecovery,
      profileEdit: profileEdit,
      profilePhotoDraft: profilePhotoDraft,
      profileSetup: profileSetup,
      registration: registration,
      sessionInstallation: installation,
      sessionRefresh: refresh,
      sessionRestore: sessionRestore,
      sessionTermination: termination,
      signIn: signIn,
      emailVerification: verification,
    );
  }

  @override
  AuthState build() {
    final scope = ref;
    var registered = true;
    final bridge = scope.read(kcAuthRefreshBridgeProvider);

    Future<String?> handleUnauthorized({
      required String failedBearerToken,
      required int expectedEpoch,
    }) {
      if (!registered || !scope.mounted) return Future.value(null);
      return refreshSessionIfNeeded(
        failedBearerToken: failedBearerToken,
        expectedEpoch: expectedEpoch,
      );
    }

    bridge.register(handleUnauthorized);

    bridge.sessionRejected = (token, epoch) async {
      if (registered &&
          scope.mounted &&
          scope.read(kcSessionEpochProvider).isValid(epoch) &&
          state.session?.accessToken == token) {
        await forceSessionExpired();
      }
    };

    scope.onDispose(() {
      registered = false;
      bridge.clear(handleUnauthorized);
    });

    return AuthState.initial();
  }

  // ============================================================
  // Session Management
  // ============================================================

  Future<void> restoreSession() =>
      _collaborators.sessionRestore.restoreSession();

  Future<String?> refreshSessionIfNeeded({
    String? failedBearerToken,
    int? expectedEpoch,
    void Function(String nextBearerToken)? onTokenRefreshed,
  }) => _collaborators.sessionRefresh.refreshSessionIfNeeded(
    failedBearerToken: failedBearerToken,
    expectedEpoch: expectedEpoch,
    onTokenRefreshed: onTokenRefreshed,
  );

  Future<KcLogoutResult> logout({
    AuthScreen targetScreen = AuthScreen.login,
    Duration totalRemoteBudget = const Duration(seconds: 5),
    Future<bool> Function(String token)? beforeRemoteLogout,
  }) => _collaborators.sessionTermination.logout(
    targetScreen: targetScreen,
    totalRemoteBudget: totalRemoteBudget,
    beforeRemoteLogout: beforeRemoteLogout,
  );

  Future<void> forceSessionExpired({String? message}) =>
      _collaborators.sessionTermination.forceSessionExpired(message: message);

  // ============================================================
  // Sign In
  // ============================================================

  Future<void> login({required String email, required String password}) =>
      _collaborators.signIn.login(email: email, password: password);

  Future<void> startGoogleLogin() =>
      _collaborators.signIn.startGoogleLogin();

  Future<void> handleGoogleCallback(Uri uri) =>
      _collaborators.signIn.handleGoogleCallback(uri);

  Future<void> exchangeGooglePkce({
    required String code,
    required String codeVerifier,
    String? origin,
  }) => _collaborators.signIn.exchangeGooglePkce(
    code: code,
    codeVerifier: codeVerifier,
    origin: origin,
  );

  // ============================================================
  // Registration
  // ============================================================

  Future<void> registerWithEmail({
    required String fullName,
    required String email,
    required String password,
  }) => _collaborators.registration.registerWithEmail(
    fullName: fullName,
    email: email,
    password: password,
  );

  // ============================================================
  // Email Verification
  // ============================================================

  Future<void> verifyEmailLink(String tokenHash) =>
      _collaborators.emailVerification.verifyEmailLink(tokenHash);

  void openVerificationLink(String? hash) =>
      _collaborators.emailVerification.openVerificationLink(hash);

  Future<void> checkEmailVerificationStatus() =>
      _collaborators.emailVerification.checkEmailVerificationStatus();

  Future<void> resendVerificationEmail() =>
      _collaborators.emailVerification.resendVerificationEmail();

  // ============================================================
  // Password Recovery
  // ============================================================

  Future<void> requestPasswordReset(String email) =>
      _collaborators.passwordRecovery.requestPasswordReset(email);

  Future<void> openPasswordResetLink(String tokenHash) =>
      _collaborators.passwordRecovery.openPasswordResetLink(tokenHash);

  Future<void> retryPasswordResetLink() =>
      _collaborators.passwordRecovery.retryPasswordResetLink();

  Future<void> confirmPasswordReset(String newPassword) =>
      _collaborators.passwordRecovery.confirmPasswordReset(newPassword);

  // ============================================================
  // Credentials Management
  // ============================================================

  Future<String?> changeAccountEmail(String currentPassword, String newEmail) =>
      _collaborators.credentials.changeAccountEmail(
        currentPassword,
        newEmail,
      );

  Future<String?> changeAccountPassword(
    String currentPassword,
    String newPassword,
  ) => _collaborators.credentials.changeAccountPassword(
    currentPassword,
    newPassword,
  );

  Future<String?> confirmAccountEmailChange(String tokenHash) =>
      _collaborators.credentials.confirmAccountEmailChange(tokenHash);

  // ============================================================
  // Profile Management
  // ============================================================

  Future<void> pickProfilePhoto() =>
      _collaborators.profilePhotoDraft.pickProfilePhoto();

  void selectLocalProfilePhoto({
    required Uint8List bytes,
    required String mimeType,
  }) => _collaborators.profilePhotoDraft.selectLocalProfilePhoto(
    bytes: bytes,
    mimeType: mimeType,
  );

  void discardProfileDraft() =>
      _collaborators.profilePhotoDraft.discardProfileDraft();

  Future<void> completeProfileSetup() =>
      _collaborators.profileSetup.completeProfileSetup();

  Future<void> saveEditedProfile(String name) =>
      _collaborators.profileEdit.saveEditedProfile(name);

  // ============================================================
  // Authentication Flow
  // ============================================================

  void dismissInactiveAccountNotice() =>
      _collaborators.flow.dismissInactiveAccountNotice();

  void goToLogin() => _collaborators.flow.goToLogin();

  void goToRegisterStep1() => _collaborators.flow.goToRegisterStep1();

  void goToForgotPassword() => _collaborators.flow.goToForgotPassword();

  void goBackFromRegisterStep2() =>
      _collaborators.flow.goBackFromRegisterStep2();
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
