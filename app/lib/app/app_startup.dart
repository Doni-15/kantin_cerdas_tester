import 'dart:async';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/app/app_bootstrap_controller.dart';
import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/router/kc_role_router.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/data/auth_platform.dart';
import 'package:kantin_cerdas/features/notifications/application/realtime_order_sync_controller.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';

class AppStartupCoordinator {
  AppStartupCoordinator({
    required this.readRef,
    required this.readContext,
    required this.isMounted,
    required this.readRootNavigatorKey,
    required this.readAutoRestoreSession,
    required this.readInitialDeepLink,
  });

  final WidgetRef Function() readRef;
  final BuildContext Function() readContext;
  final bool Function() isMounted;
  final GlobalKey<NavigatorState> Function() readRootNavigatorKey;
  final bool Function() readAutoRestoreSession;
  final Uri? Function() readInitialDeepLink;

  StreamSubscription<void>? _authLinkSubscription;

  Future<void> initialize() async {
    final links = Platform.isAndroid ? AppLinks() : null;
    final initial = readInitialDeepLink() ?? await links?.getInitialLink();
    if (!isMounted()) return;
    // The Android plugin also emits its launch intent as the first stream event.
    Uri? launchEvent = initial;
    final ready = _handleInitialLink(initial);
    _authLinkSubscription = links?.uriLinkStream
        .asyncMap<void>((uri) async {
          final duplicate = uri == launchEvent;
          launchEvent = null;
          await ready;
          if (isMounted() && !duplicate) await _handleDeepLink(uri);
        })
        .listen((_) {});
    await ready;
    if (!isMounted()) return;
    final ref = readRef();
    if (ref.read(authControllerProvider).session == null) {
      await ref
          .read(realtimeOrderSyncControllerProvider.notifier)
          .cleanupOnLogout();
    }
  }

  void dispose() {
    unawaited(_authLinkSubscription?.cancel());
  }

  Future<void> _handleInitialLink(Uri? initial) async {
    final deferredEmailChange =
        initial != null &&
        _parseAuthLink(initial)?.type == KcDeepLinkType.emailChange;
    if (initial != null &&
        !deferredEmailChange &&
        await _handleDeepLink(initial)) {
      return;
    }
    if (isMounted() && readAutoRestoreSession()) {
      await readRef()
          .read(appBootstrapControllerProvider.notifier)
          .runStartupBootstrap();
    }
    if (isMounted() && deferredEmailChange) {
      // The confirmation dialog belongs over the route selected by bootstrap.
      await WidgetsBinding.instance.endOfFrame;
      if (isMounted()) await _handleDeepLink(initial);
    }
  }

  KcDeepLinkIntent? _parseAuthLink(Uri uri) => parseAppDeepLink(
    uri,
    emailHost: readRef().read(kcAppConfigProvider).authEmailLinkHost,
  );

  Future<bool> _handleDeepLink(Uri uri) async {
    final auth = readRef().read(authControllerProvider.notifier);
    if (AuthPlatform.isGoogleCallback(uri)) {
      await auth.handleGoogleCallback(uri);
      return true;
    }
    final intent = _parseAuthLink(uri);
    if (intent == null) return false;
    switch (intent.type) {
      case KcDeepLinkType.passwordReset:
        await auth.openPasswordResetLink(intent.tokenHash ?? '');
      case KcDeepLinkType.emailVerification:
        auth.openVerificationLink(intent.tokenHash);
      case KcDeepLinkType.emailChange:
        await _confirmEmailChangeLink(intent.tokenHash);
    }
    return true;
  }

  Future<void> _confirmEmailChangeLink(String? tokenHash) async {
    final ref = readRef();
    final epoch = ref.read(kcSessionEpochProvider);
    final generation = epoch.current;
    if (!epoch.isValid(generation)) return;
    if (tokenHash == null) {
      _showEmailChangeLinkMessage('Tautan perubahan email tidak valid.');
      return;
    }
    final navigator = readRootNavigatorKey().currentState;
    if (navigator == null || !navigator.mounted) return;
    final confirmed = await KcConfirmSheet.show(
      navigator.context,
      title: 'Konfirmasi perubahan email?',
      description: 'Lanjutkan hanya jika kamu meminta perubahan email ini.',
      confirmLabel: 'Konfirmasi Email',
    );
    if (!isMounted() || confirmed != true || !epoch.isValid(generation)) return;
    final error = await ref
        .read(authControllerProvider.notifier)
        .confirmAccountEmailChange(tokenHash);
    if (!isMounted() || !epoch.isValid(generation)) return;
    _showEmailChangeLinkMessage(
      error ??
          'Konfirmasi diterima. Ikuti tautan pada kedua alamat jika diminta.',
    );
  }

  void _showEmailChangeLinkMessage(String message) {
    ScaffoldMessenger.maybeOf(readContext())
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
