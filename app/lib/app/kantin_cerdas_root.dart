import 'dart:async';
import 'dart:io';

import 'package:app_links/app_links.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/app/app_bootstrap_controller.dart';
import 'package:kantin_cerdas/core/cache/kc_account_media_cache.dart';
import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_request_deduplicator.dart';
import 'package:kantin_cerdas/core/router/kc_app_router.dart';
import 'package:kantin_cerdas/core/router/kc_role_router.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/ai/data/storage/kc_ai_chat_storage.dart';
import 'package:kantin_cerdas/features/admin/application/admin_controllers.dart';
import 'package:kantin_cerdas/features/admin/presentation/admin_routes.dart';
import 'package:kantin_cerdas/features/admin/data/repositories/admin_repository.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_account_page.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_shell_page.dart';
import 'package:kantin_cerdas/features/ai/application/ai_controller.dart';
import 'package:kantin_cerdas/features/ai/presentation/ai_routes.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_photo_providers.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/data/auth_platform.dart';
import 'package:kantin_cerdas/features/customer/application/customer_controllers.dart';
import 'package:kantin_cerdas/features/customer/presentation/customer_routes.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/application/customer_media.dart';
import 'package:kantin_cerdas/features/customer/data/checkout_connectivity.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';
import 'package:kantin_cerdas/features/customer/data/repositories/customer_repository.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/cart_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/checkout_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/customer_shell_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/edit_profile_settings_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/owner_application_page.dart';
import 'package:kantin_cerdas/features/notifications/application/push_notification_coordinator.dart';
import 'package:kantin_cerdas/features/notifications/application/push_order_access.dart';
import 'package:kantin_cerdas/features/notifications/application/realtime_order_sync_controller.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/push_messaging_client.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/push_installation_fence.dart';
import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';
import 'package:kantin_cerdas/features/owner/application/owner_controllers.dart';
import 'package:kantin_cerdas/features/owner/presentation/owner_routes.dart';
import 'package:kantin_cerdas/features/owner/application/owner_media.dart';
import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/features/owner/data/repositories/owner_repository.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_account_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_menu_form_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_order_camera_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_order_scan_page.dart';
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
  StreamSubscription<IncomingPushMessage>? _foregroundSub;
  StreamSubscription<IncomingPushMessage>? _openedAppSub;
  PushNotificationCoordinator? _pushCoordinator;
  StreamSubscription<void>? _authLinkSubscription;
  String? _syncedUserId;
  KcAccountRole? _syncedRole;
  int? _syncedEpoch;
  Future<bool> _deviceCleanup = Future.value(true);
  String? _syncedAccessToken;
  bool _initialPushChecked = false;
  Future<void>? _logoutInFlight;
  Completer<void>? _logoutMarker;
  bool _isOpeningCart = false;
  bool _isOpeningCheckout = false;

  @override
  void initState() {
    super.initState();
    _pushCoordinator = PushNotificationCoordinator(
      onAuthoritativeRefresh: _handleAuthoritativeRefresh,
      onNavigateToDestination: _navigateToPushDestination,
      onForegroundBanner: _showForegroundBanner,
      isCurrentMessage: _isCurrentPushMessage,
      canAccessDestination: (destination) =>
          ref.read(pushOrderAccessProvider)(destination),
      claimForeground: (message) async =>
          await ref
              .read(pushInstallationFenceProvider)
              ?.claimForeground(message)
              .timeout(const Duration(seconds: 2)) ??
          false,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _attachPushStreams();
      unawaited(_initializeAuth());
    });
  }

  @override
  void dispose() {
    unawaited(_authLinkSubscription?.cancel());
    unawaited(_foregroundSub?.cancel());
    unawaited(_openedAppSub?.cancel());
    super.dispose();
  }

  void _attachPushStreams() {
    final pushClient = ref.read(pushMessagingClientProvider);
    _foregroundSub = pushClient.onForegroundMessage.listen((message) {
      unawaited(_handlePushMessage(message));
    });
    _openedAppSub = pushClient.onMessageOpenedApp.listen((message) {
      unawaited(_handlePushMessage(message));
    });
  }

  bool _canHandlePush(AuthState auth) {
    if (!auth.isAuthenticated || auth.isLoggingOut) return false;
    final realtime = ref.read(realtimeOrderSyncControllerProvider);
    return realtime.activeUserId == auth.account?.id &&
        realtime.registeredBindingId != null;
  }

  bool _isCurrentPushMessage(IncomingPushMessage message) {
    if (!mounted || !_canHandlePush(ref.read(authControllerProvider))) {
      return false;
    }
    final binding = ref
        .read(realtimeOrderSyncControllerProvider)
        .registeredBindingId;
    return message.bindingId == binding &&
        (message.expiresAt?.isAfter(DateTime.now()) ?? false);
  }

  Future<void> _handlePushMessage(IncomingPushMessage message) async {
    if (!_isCurrentPushMessage(message)) return;
    await _pushCoordinator?.handleIncoming(
      message: message,
      account: ref.read(authControllerProvider).account,
    );
  }

  Future<void> _initializeAuth() async {
    final links = Platform.isAndroid ? AppLinks() : null;
    final initial = widget.initialDeepLink ?? await links?.getInitialLink();
    if (!mounted) return;
    // The Android plugin also emits its launch intent as the first stream event.
    Uri? launchEvent = initial;
    final ready = _handleInitialLink(initial);
    _authLinkSubscription = links?.uriLinkStream
        .asyncMap<void>((uri) async {
          final duplicate = uri == launchEvent;
          launchEvent = null;
          await ready;
          if (mounted && !duplicate) await _handleDeepLink(uri);
        })
        .listen((_) {});
    await ready;
    if (mounted && ref.read(authControllerProvider).session == null) {
      await ref
          .read(realtimeOrderSyncControllerProvider.notifier)
          .cleanupOnLogout();
    }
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
    if (mounted && widget.autoRestoreSession) {
      await ref
          .read(appBootstrapControllerProvider.notifier)
          .runStartupBootstrap();
    }
    if (mounted && deferredEmailChange) {
      // The confirmation dialog belongs over the route selected by bootstrap.
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) await _handleDeepLink(initial);
    }
  }

  KcDeepLinkIntent? _parseAuthLink(Uri uri) => parseAppDeepLink(
    uri,
    emailHost: ref.read(kcAppConfigProvider).authEmailLinkHost,
  );

  Future<bool> _handleDeepLink(Uri uri) async {
    final auth = ref.read(authControllerProvider.notifier);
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
    final epoch = ref.read(kcSessionEpochProvider);
    final generation = epoch.current;
    if (!epoch.isValid(generation)) return;
    if (tokenHash == null) {
      _showEmailChangeLinkMessage('Tautan perubahan email tidak valid.');
      return;
    }
    final navigator = widget.rootNavigatorKey.currentState;
    if (navigator == null || !navigator.mounted) return;
    final confirmed = await KcConfirmSheet.show(
      navigator.context,
      title: 'Konfirmasi perubahan email?',
      description: 'Lanjutkan hanya jika kamu meminta perubahan email ini.',
      confirmLabel: 'Konfirmasi Email',
    );
    if (!mounted || confirmed != true || !epoch.isValid(generation)) return;
    final error = await ref
        .read(authControllerProvider.notifier)
        .confirmAccountEmailChange(tokenHash);
    if (!mounted || !epoch.isValid(generation)) return;
    _showEmailChangeLinkMessage(
      error ??
          'Konfirmasi diterima. Ikuti tautan pada kedua alamat jika diminta.',
    );
  }

  void _showEmailChangeLinkMessage(String message) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleAuthoritativeRefresh(String reason) async {
    final auth = ref.read(authControllerProvider);
    final account = auth.account;
    if (auth.isLoggingOut || account == null || !account.profileComplete) {
      return;
    }

    if (account.role == KcAccountRole.customer ||
        account.role == KcAccountRole.owner) {
      final customerOrders = ref.read(
        customerOrdersControllerProvider.notifier,
      );
      unawaited(customerOrders.loadActive());
      unawaited(customerOrders.loadHistory());
    }
    if (account.role == KcAccountRole.owner) {
      unawaited(
        ref.read(ownerDashboardControllerProvider.notifier).loadDashboard(),
      );
      unawaited(ref.read(ownerOrdersControllerProvider.notifier).loadOrders());
    }
  }

  void _showForegroundBanner(
    IncomingPushMessage message,
    AuthorizedPushDestination destination,
  ) {
    if (!mounted) return;
    final epoch = ref.read(kcSessionEpochProvider);
    final generation = epoch.current;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Pembaruan pesanan tersedia.'),
          action: SnackBarAction(
            label: 'Lihat',
            onPressed: () {
              if (epoch.isValid(generation)) {
                unawaited(_handlePushMessage(message.asTap()));
              }
            },
          ),
        ),
      );
  }

  void _navigateToPushDestination(AuthorizedPushDestination destination) {
    if (!mounted) return;
    switch (destination.route) {
      case PushDestinationRoute.customerOrderDetail:
        _pushCustomerOrderDetailById(destination.orderId);
      case PushDestinationRoute.ownerOrderDetail:
        final epoch = ref.read(kcSessionEpochProvider);
        final generation = epoch.current;
        ref.read(kcOwnerInCustomerModeProvider.notifier).enterOwnerMode();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              epoch.isValid(generation) &&
              ref.read(authControllerProvider).verifiedRole ==
                  KcAccountRole.owner) {
            _pushOwnerOrderDetailById(destination.orderId);
          }
        });
    }
  }

  Future<void> _syncSessionSideEffects(AuthState next) async {
    final session = next.session;
    final account = next.account;
    final isAuth =
        next.screen == AuthScreen.authenticated &&
        session != null &&
        account != null &&
        account.profileComplete &&
        !next.isLoggingOut;

    final epoch = ref.read(kcSessionEpochProvider);
    final scopeChanged =
        _syncedUserId != null &&
        (!isAuth ||
            _syncedUserId != account.id ||
            _syncedRole != account.role ||
            _syncedEpoch != epoch.current);
    if (scopeChanged) {
      final previousUserId = _syncedUserId;
      // A role update can retain the same Supabase session. Without an
      // acknowledged binding, a late DELETE could revoke the new role.
      final roleRebind =
          isAuth && previousUserId == account.id && _syncedRole != account.role;
      _deviceCleanup = ref
          .read(realtimeOrderSyncControllerProvider.notifier)
          .cleanupOnLogout(
            bearerToken: _syncedAccessToken,
            afterMarker: _logoutMarker?.future,
            revokeUnconfirmed: !roleRebind,
          );
      if (isAuth) {
        for (final key in ref.read(roleNavigatorKeysProvider).values) {
          key.currentState?.popUntil((route) => route.isFirst);
        }
      }
      _resetAllSessionScopedState(previousUserId: previousUserId);
    }
    if (!isAuth) {
      if (!next.isLoggingOut &&
          next.account == null &&
          ref.read(kcOwnerInCustomerModeProvider)) {
        ref.read(kcOwnerInCustomerModeProvider.notifier).reset();
      }
      return;
    }

    if (_syncedUserId == account.id && _syncedRole == account.role) {
      // Sinkronkan access token baru hasil runtime refresh ke realtime controller.
      if (_syncedAccessToken != session.accessToken) {
        _syncedAccessToken = session.accessToken;
        ref
            .read(realtimeOrderSyncControllerProvider.notifier)
            .updateBearerToken(session.accessToken);
      }
      return;
    }

    final generation = epoch.current;
    _syncedEpoch = generation;
    _syncedRole = account.role;
    _syncedUserId = account.id;
    _syncedAccessToken = session.accessToken;

    final bootstrap = ref.read(appBootstrapControllerProvider);
    final bootstrapHandlesPreload =
        bootstrap.phase == AppBootstrapPhase.checkingSession ||
        bootstrap.phase == AppBootstrapPhase.preloadingData ||
        bootstrap.hasPreloaded(
          accountId: account.id,
          role: account.role,
          epoch: generation,
        );

    if (account.role == KcAccountRole.customer ||
        account.role == KcAccountRole.owner) {
      unawaited(
        ref
            .read(aiAssistantControllerProvider.notifier)
            .restoreHistoryForAccount(account.id),
      );
    }

    // Muat data awal sesuai role otoritatif backend jika tidak sedang/sudah
    // di-preload oleh Fase 2 AppBootstrapController.
    if (!bootstrapHandlesPreload) {
      switch (account.role) {
        case KcAccountRole.customer:
          unawaited(
            ref.read(customerHomeControllerProvider.notifier).loadStalls(),
          );
          unawaited(
            ref.read(customerCartControllerProvider.notifier).loadCart(),
          );
        case KcAccountRole.owner:
          unawaited(
            ref.read(ownerDashboardControllerProvider.notifier).loadDashboard(),
          );
          unawaited(
            ref.read(customerHomeControllerProvider.notifier).loadStalls(),
          );
        case KcAccountRole.admin:
          unawaited(
            ref.read(adminDashboardControllerProvider.notifier).loadDashboard(),
          );
      }
    }

    // Admin dikecualikan dari realtime/push (ADMIN-005).
    if (account.role != KcAccountRole.admin) {
      await _deviceCleanup;
      if (!mounted || !epoch.isValid(generation)) return;
      final activeSession = ref.read(authControllerProvider).session;
      if (activeSession == null) return;
      await ref
          .read(realtimeOrderSyncControllerProvider.notifier)
          .startForSession(
            session: activeSession,
            onAuthoritativeRefresh: _handleAuthoritativeRefresh,
            onSessionRevoked: (_) => unawaited(_handleServerSessionRevoked()),
          );

      if (!_initialPushChecked &&
          mounted &&
          epoch.isValid(generation) &&
          _canHandlePush(ref.read(authControllerProvider))) {
        _initialPushChecked = true;
        final initialMsg = await ref
            .read(pushMessagingClientProvider)
            .getInitialMessage()
            .timeout(const Duration(seconds: 5))
            .catchError((Object _) => null);
        if (initialMsg != null &&
            mounted &&
            epoch.isValid(generation) &&
            _canHandlePush(ref.read(authControllerProvider))) {
          await _handlePushMessage(initialMsg);
        }
      }
    }
  }

  Future<void> _handleServerSessionRevoked() async {
    if (_logoutInFlight != null) return;
    await ref.read(authControllerProvider.notifier).forceSessionExpired();
  }

  /// Membersihkan seluruh state & cache berbasis sesi SETELAH `AuthState`
  /// berubah menjadi unauthenticated agar tidak memicu fetch dengan sesi lama.
  void _resetAllSessionScopedState({String? previousUserId}) {
    final userIdToClear = previousUserId ?? _syncedUserId;
    _syncedUserId = null;
    _syncedRole = null;
    _syncedEpoch = null;
    _syncedAccessToken = null;
    _initialPushChecked = false;
    _pushCoordinator?.clearDeduplicationCache();
    ref.read(kcAccountMediaCacheProvider).clearAll();
    ref.read(kcRequestDeduplicatorProvider).clear();
    ref.read(appBootstrapControllerProvider.notifier).reset();
    if (userIdToClear != null && userIdToClear.isNotEmpty) {
      unawaited(
        ref
            .read(kcAiChatStorageProvider)
            .clearAccount(
              envOrigin: ref.read(kcAppConfigProvider).apiBaseUrl,
              accountId: userIdToClear,
            ),
      );
    }
    ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
    if (!ref.read(authControllerProvider).isLoggingOut) {
      ref.read(kcOwnerInCustomerModeProvider.notifier).reset();
    }

    // Invalidasi seluruh 15 domain NotifierProvider (Customer, Owner, Admin, AI).
    ref.invalidate(customerHomeControllerProvider);
    ref.invalidate(customerCartControllerProvider);
    ref.invalidate(customerCheckoutControllerProvider);
    ref.invalidate(customerSearchControllerProvider);
    ref.invalidate(customerOrdersControllerProvider);
    ref.invalidate(customerOwnerApplicationControllerProvider);
    ref.invalidate(ownerDashboardControllerProvider);
    ref.invalidate(ownerCategoriesControllerProvider);
    ref.invalidate(ownerMenusControllerProvider);
    ref.invalidate(ownerOrdersControllerProvider);
    ref.invalidate(adminDashboardControllerProvider);
    ref.invalidate(adminApplicationsControllerProvider);
    ref.invalidate(adminUsersControllerProvider);
    ref.invalidate(adminStallsControllerProvider);
    ref.invalidate(aiAssistantControllerProvider);

    // Invalidasi provider media & bersihkan cache gambar Flutter (live + decoded).
    ref.invalidate(savedProfilePhotoProvider);
    ref.invalidate(customerPhotoProvider);
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  }

  Future<void> _performFullLogout({
    AuthScreen targetScreen = AuthScreen.login,
  }) {
    final existing = _logoutInFlight;
    if (existing != null) {
      return existing;
    }

    final completion = Completer<void>();
    _logoutInFlight = completion.future;
    completion.complete(_executeFullLogout(targetScreen: targetScreen));
    return completion.future;
  }

  Future<void> _executeFullLogout({required AuthScreen targetScreen}) async {
    final marker = _logoutMarker = Completer<void>();
    try {
      final result = await ref
          .read(authControllerProvider.notifier)
          .logout(
            targetScreen: targetScreen,
            beforeRemoteLogout: (_) {
              marker.complete();
              return _deviceCleanup;
            },
          );
      final statusMsg = result.statusMessage;
      if (mounted && statusMsg != null && statusMsg.isNotEmpty) {
        final messenger = ScaffoldMessenger.maybeOf(context);
        messenger
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(statusMsg)));
      }
    } finally {
      if (!marker.isCompleted) marker.complete();
      _logoutMarker = null;
      _logoutInFlight = null;
    }
  }

  String get _bearer =>
      ref.read(authControllerProvider).session?.accessToken ?? '';

  // ---------------------------------------------------------------------------
  // Navigasi Subhalaman Customer & AI
  // ---------------------------------------------------------------------------

  void _pushFoodAssistant() {
    unawaited(
      ref.read(aiAssistantControllerProvider.notifier).ensureStatusLoaded(),
    );
    _roleNavigator?.push<void>(
      foodAssistantRoute(onOpenMenuDetail: _pushMenuDetailById),
    );
  }

  void _pushStallDetail(CatalogStallDto stall) {
    unawaited(ref.read(customerCartControllerProvider.notifier).ensureLoaded());
    _roleNavigator?.push<void>(
      customerStallDetailRoute(
        load: () => ref
            .read(customerRepositoryProvider)
            .getStallDetail(bearerToken: _bearer, stallId: stall.id),
        onOpenCart: _pushCart,
        onOpenMenuDetail: _pushMenuDetailById,
        adjustMenu: _adjustStallMenuOptimistic,
      ),
    );
  }

  Future<void> _adjustStallMenuOptimistic(
    BuildContext context,
    CatalogStallDto stall,
    CatalogMenuItemDto menu,
    int delta,
  ) async {
    final cartCtrl = ref.read(customerCartControllerProvider.notifier);
    final outcome = cartCtrl.adjustMenuQuantityOptimistic(
      stall: stall,
      menu: menu,
      delta: delta,
    );
    if (!context.mounted) return;
    if (outcome.status == CartAddStatus.requiresReplaceConfirmation) {
      final confirmed = await KcConfirmSheet.show(
        context,
        title: 'Ganti isi keranjang?',
        description:
            'Keranjang berisi menu dari kantin lain. Ganti dengan menu yang dipilih?',
        confirmLabel: 'Ganti Keranjang',
        isDestructive: true,
      );
      if (confirmed != true || !context.mounted) return;
      await _addCustomerItem(context, menu.id, 1, null, true);
      return;
    }
    if (outcome.errorMessage != null && outcome.errorMessage!.isNotEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(outcome.errorMessage!)));
    }
  }

  void _pushMenuDetailById(String menuId) {
    _roleNavigator?.push<void>(
      customerMenuDetailRoute(
        load: () => ref
            .read(customerRepositoryProvider)
            .getMenuDetail(bearerToken: _bearer, menuId: menuId),
        onOpenCart: _pushCart,
        addItem: _addCustomerItem,
        menuId: menuId,
      ),
    );
  }

  Future<bool> _addCustomerItem(
    BuildContext context,
    String menuId,
    int qty,
    String? note,
    bool replace,
  ) async {
    final cart = ref.read(customerCartControllerProvider.notifier);
    Future<CartAddOutcome> add(bool confirmed) => cart.addItem(
      menuItemId: menuId,
      quantity: qty,
      itemNote: note,
      replaceStall: confirmed,
    );
    var result = await add(replace);
    if (!context.mounted) return false;
    if (result.status == CartAddStatus.requiresReplaceConfirmation &&
        !replace) {
      final confirmed = await KcConfirmSheet.show(
        context,
        title: 'Ganti isi keranjang?',
        description:
            'Keranjang berisi menu dari kantin lain. Ganti dengan menu yang dipilih?',
        confirmLabel: 'Ganti Keranjang',
        isDestructive: true,
      );
      if (confirmed != true || !context.mounted) return false;
      result = await add(true);
    }
    if (context.mounted && result.errorMessage != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result.errorMessage!)));
    }
    return result.status == CartAddStatus.added;
  }

  Future<void> _pushCart() async {
    if (_isOpeningCart) return;
    _isOpeningCart = true;
    final epoch = ref.read(kcSessionEpochProvider);
    final capturedEpoch = epoch.current;
    try {
      final cartCtrl = ref.read(customerCartControllerProvider.notifier);
      if (cartCtrl.hasPendingSyncs) {
        await cartCtrl.flushPendingSyncs();
      }
      if (!mounted || !epoch.isValid(capturedEpoch)) return;
      unawaited(
        ref.read(customerCheckoutControllerProvider.notifier).restorePending(),
      );
      unawaited(cartCtrl.ensureLoaded());
      _roleNavigator?.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => Consumer(
            builder: (ctx, ref, _) {
              ref.listen<CustomerCartState>(customerCartControllerProvider, (
                prev,
                next,
              ) {
                if (next.syncErrorId != (prev?.syncErrorId ?? 0) &&
                    next.syncErrorMessage != null &&
                    next.syncErrorMessage!.isNotEmpty &&
                    ctx.mounted) {
                  ScaffoldMessenger.of(ctx)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(content: Text(next.syncErrorMessage!)),
                    );
                }
              });

              final cartState = ref.watch(customerCartControllerProvider);
              final cartCtrl = ref.read(
                customerCartControllerProvider.notifier,
              );
              return CartPage(
                cart: cartState.cart,
                onRecoverCheckout:
                    ref.watch(customerCheckoutControllerProvider).isUncertain
                    ? () => unawaited(_pushCheckout(ctx, isRecovery: true))
                    : null,
                onRetry: cartState.syncReviewMessage != null
                    ? cartCtrl.reviewAfterSyncFailure
                    : cartCtrl.loadCart,
                isLoading: cartState.isLoading,
                isMutating: cartState.isMutating,
                hasPendingSync: cartState.hasPendingSync,
                errorMessage: cartState.errorMessage,
                syncReviewMessage: cartState.syncReviewMessage,
                onUpdateQuantity: (id, qty) {
                  final existing = cartState.cart.items
                      .where((e) => e.id == id)
                      .firstOrNull;
                  if (existing == null) return;
                  cartCtrl.adjustCartItemQuantityOptimistic(
                    itemId: id,
                    delta: qty - existing.quantity,
                  );
                },
                onUpdateItemNote: (id, note) {
                  final existing = cartState.cart.items
                      .where((e) => e.id == id)
                      .firstOrNull;
                  if (existing == null) return;
                  cartCtrl.updateItem(
                    itemId: id,
                    quantity: existing.quantity,
                    itemNote: note,
                    includeItemNote: true,
                  );
                },
                onUpdateGeneralNote: cartCtrl.setGeneralNote,
                onAcknowledgePrices: cartCtrl.acknowledgePrices,
                onProceedCheckout: () => unawaited(_pushCheckout(ctx)),
                onBrowseStalls: () => Navigator.of(ctx).pop(),
              );
            },
          ),
        ),
      );
    } finally {
      _isOpeningCart = false;
    }
  }

  Future<void> _pushCheckout(
    BuildContext origin, {
    bool isRecovery = false,
  }) async {
    if (_isOpeningCheckout) return;
    final originRoute = ModalRoute.of(origin);
    final epoch = ref.read(kcSessionEpochProvider);
    final capturedEpoch = epoch.current;
    final navigator = _roleNavigator;
    _isOpeningCheckout = true;
    try {
      final cartCtrl = ref.read(customerCartControllerProvider.notifier);
      if (!isRecovery) {
        final flushed = await cartCtrl.flushPendingSyncs();
        if (!mounted ||
            !epoch.isValid(capturedEpoch) ||
            !flushed ||
            !cartCtrl.canCheckout) {
          return;
        }
      }
      if (!mounted ||
          !origin.mounted ||
          !epoch.isValid(capturedEpoch) ||
          originRoute?.isCurrent != true ||
          navigator == null ||
          navigator != _roleNavigator) {
        return;
      }
      unawaited(
        ref.read(customerCheckoutControllerProvider.notifier).restorePending(),
      );
      await navigator.push<void>(
        MaterialPageRoute<void>(
          builder: (_) => Consumer(
            builder: (ctx, ref, _) {
              final cartState = ref.watch(customerCartControllerProvider);
              final checkoutState = ref.watch(
                customerCheckoutControllerProvider,
              );
              final checkoutCtrl = ref.read(
                customerCheckoutControllerProvider.notifier,
              );
              final offlineAsync = ref.watch(checkoutOfflineProvider);
              final isOffline = offlineAsync.asData?.value ?? false;
              ref.listen<AsyncValue<bool>>(checkoutOfflineProvider, (_, next) {
                final v = next.asData?.value;
                if (v != null) checkoutCtrl.setOffline(v);
              });
              return CheckoutPage(
                cart: cartState.cart,
                checkoutState: checkoutState.copyWith(isOffline: isOffline),
                onBackToCartForReview: () {
                  if (!mounted ||
                      !epoch.isValid(capturedEpoch) ||
                      !ctx.mounted ||
                      ModalRoute.of(ctx)?.isCurrent != true) {
                    return;
                  }
                  unawaited(
                    ref
                        .read(customerCartControllerProvider.notifier)
                        .loadCart(),
                  );
                  Navigator.of(ctx).pop();
                },
                cartReviewMessage:
                    cartState.syncReviewMessage ??
                    (cartState.isLoading ||
                            cartState.hasPendingSync ||
                            cartState.isMutating
                        ? 'Tunggu sampai keranjang selesai diperbarui.'
                        : cartState.errorMessage),
                onSubmitOrder: () async {
                  if (isRecovery ||
                      !mounted ||
                      !epoch.isValid(capturedEpoch) ||
                      !ctx.mounted ||
                      ModalRoute.of(ctx)?.isCurrent != true) {
                    return;
                  }
                  final order = await checkoutCtrl.submitCheckout(
                    cart: cartState.cart,
                  );
                  if (order != null &&
                      mounted &&
                      ctx.mounted &&
                      epoch.isValid(capturedEpoch) &&
                      ModalRoute.of(ctx)?.isCurrent == true) {
                    Navigator.of(ctx).pop();
                    _pushCustomerOrderDetail(order);
                  }
                },
                onCheckUncertainAttempt: () async {
                  if (!mounted ||
                      !epoch.isValid(capturedEpoch) ||
                      !ctx.mounted ||
                      ModalRoute.of(ctx)?.isCurrent != true) {
                    return;
                  }
                  final order = await checkoutCtrl.checkUncertainAttempt();
                  if (mounted &&
                      ctx.mounted &&
                      epoch.isValid(capturedEpoch) &&
                      ModalRoute.of(ctx)?.isCurrent == true) {
                    if (order != null) {
                      Navigator.of(ctx).pop();
                      _pushCustomerOrderDetail(order);
                    } else if (isRecovery &&
                        !ref
                            .read(customerCheckoutControllerProvider)
                            .isUncertain) {
                      Navigator.of(ctx).pop();
                    }
                  }
                },
              );
            },
          ),
        ),
      );
    } finally {
      _isOpeningCheckout = false;
    }
  }

  void _pushCustomerOrderDetailById(String orderId) {
    _roleNavigator?.push<void>(
      customerOrderDetailRoute(
        load: () => ref
            .read(customerRepositoryProvider)
            .getOrderDetail(bearerToken: _bearer, orderId: orderId),
      ),
    );
  }

  void _pushCustomerOrderDetail(CustomerOrderDetailDto detail) {
    _pushCustomerOrderDetailById(detail.summary.id);
  }

  Future<String?> Function(String, String) _scopedCredentialChange(
    AuthAccountDto account,
    Future<String?> Function(String, String) change,
  ) {
    final epoch = ref.read(kcSessionEpochProvider);
    final generation = epoch.current;
    return (currentPassword, value) async {
      if (!mounted ||
          !epoch.isValid(generation, expectedAccountId: account.id)) {
        return 'Sesi akun telah berubah. Masuk kembali.';
      }
      return change(currentPassword, value);
    };
  }

  void _pushEditProfileSettings(
    AuthAccountDto account,
    ProfileSettingsSection section,
  ) {
    final auth = ref.read(authControllerProvider.notifier);
    auth.discardProfileDraft();
    _roleNavigator?.push<void>(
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
                currentAccount,
                auth.changeAccountEmail,
              ),
              onChangePassword: _scopedCredentialChange(
                currentAccount,
                auth.changeAccountPassword,
              ),
              onThemeModeChanged: ref
                  .read(kcThemeModeProvider.notifier)
                  .setThemeMode,
              onRequestPasswordReset: () {
                unawaited(
                  _performFullLogout(targetScreen: AuthScreen.forgotPassword),
                );
              },
            );
          },
        ),
      ),
    );
  }

  void _pushOwnerApplication(AuthAccountDto account) {
    unawaited(
      ref
          .read(customerOwnerApplicationControllerProvider.notifier)
          .ensureLoaded(),
    );
    _roleNavigator?.push<void>(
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
              onEnterOwnerArea: account.role == KcAccountRole.owner
                  ? () {
                      Navigator.of(ctx).pop();
                      ref
                          .read(kcOwnerInCustomerModeProvider.notifier)
                          .enterOwnerMode();
                    }
                  : null,
            );
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Navigasi Subhalaman Owner
  // ---------------------------------------------------------------------------

  void _pushOwnerAccount(AuthAccountDto account) {
    _roleNavigator?.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Consumer(
          builder: (ctx, ref, _) {
            final isLoggingOut = ref.watch(
              authControllerProvider.select((s) => s.isLoggingOut),
            );
            final currentAccount =
                ref.watch(authControllerProvider.select((s) => s.account)) ??
                account;
            return OwnerAccountPage(
              account: currentAccount,
              isLoggingOut: isLoggingOut,
              onOpenAccountInfo: () => _pushEditProfileSettings(
                currentAccount,
                ProfileSettingsSection.editProfile,
              ),
              onOpenSettings: () => _pushEditProfileSettings(
                currentAccount,
                ProfileSettingsSection.settings,
              ),
              onSwitchToCustomer: () {
                Navigator.of(ctx).pop();
                ref
                    .read(kcOwnerInCustomerModeProvider.notifier)
                    .enterCustomerMode();
              },
              onLogout: () {
                unawaited(_performFullLogout());
              },
            );
          },
        ),
      ),
    );
  }

  void _pushOwnerOrderDetailById(String orderId) {
    ref.read(ownerOrdersControllerProvider.notifier).clearError();
    _roleNavigator?.push<void>(
      ownerOrderDetailRoute(
        load: () => ref
            .read(ownerRepositoryProvider)
            .getOrder(bearerToken: _bearer, orderId: orderId),
      ),
    );
  }

  void _pushOwnerOrderScan() {
    ref.read(ownerOrdersControllerProvider.notifier).clearLookup();
    _roleNavigator?.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Consumer(
          builder: (ctx, ref, _) {
            final state = ref.watch(ownerOrdersControllerProvider);
            final ctrl = ref.read(ownerOrdersControllerProvider.notifier);
            return OwnerOrderScanPage(
              lookupResult: state.lookupResult,
              isLookingUp: state.isLookingUp,
              lookupError: state.lookupError,
              onTriggerCameraScan: () => _scanOwnerOrderCode(ctx),
              onLookupCode: (code) => unawaited(ctrl.lookupByCode(code)),
              onClearLookup: ctrl.clearLookup,
              onOpenOrderDetail: (detail) =>
                  _pushOwnerOrderDetailById(detail.summary.id),
            );
          },
        ),
      ),
    );
  }

  Future<String?> _scanOwnerOrderCode(BuildContext context) async {
    final account = ref.read(authControllerProvider).account;
    final epoch = ref.read(kcSessionEpochProvider);
    final generation = epoch.current;
    final route = ModalRoute.of(context);
    if (account == null ||
        account.role != KcAccountRole.owner ||
        !epoch.isValid(generation, expectedAccountId: account.id) ||
        route?.isCurrent != true) {
      return null;
    }

    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const OwnerOrderCameraPage()),
    );
    if (!mounted ||
        !context.mounted ||
        route?.isCurrent != true ||
        !epoch.isValid(generation, expectedAccountId: account.id)) {
      return null;
    }
    return code;
  }

  void _pushOwnerCategories() {
    unawaited(
      ref.read(ownerCategoriesControllerProvider.notifier).ensureLoaded(),
    );
    _roleNavigator?.push<void>(ownerCategoriesRoute());
  }

  void _pushOwnerMenuForm({OwnerMenuDto? existing}) {
    ref.read(ownerMenusControllerProvider.notifier).clearError();
    final photoScope = ownerPhotoDraftProvider(Object());
    var savedMenuId = existing?.id;
    unawaited(
      ref.read(ownerCategoriesControllerProvider.notifier).ensureLoaded(),
    );
    _roleNavigator?.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Consumer(
          builder: (ctx, ref, _) {
            final catState = ref.watch(ownerCategoriesControllerProvider);
            final menuState = ref.watch(ownerMenusControllerProvider);
            final ctrl = ref.read(ownerMenusControllerProvider.notifier);
            final draft = ref.watch(photoScope);
            final photoCtrl = ref.read(photoScope.notifier);
            final currentMenu =
                menuState.activeMenus
                    .where((menu) => menu.id == savedMenuId)
                    .firstOrNull ??
                existing;
            return OwnerMenuFormPage(
              categories: catState.items,
              existingMenu: existing,
              isSaving: menuState.isMutating || draft.uploading,
              errorMessage: menuState.errorMessage,
              onPickPhoto: photoCtrl.pick,
              onDiscardPhoto: () {
                final target = photoCtrl.discard();
                if (target != null) {
                  ref.invalidate(customerPhotoProvider(target));
                  unawaited(ctrl.loadMenus());
                }
              },
              hasPendingPhoto: draft.photo != null,
              isPickingPhoto: draft.picking,
              photoError: draft.error,
              photoProvider: draft.photo != null
                  ? MemoryImage(draft.photo!.bytes)
                  : currentMenu != null && currentMenu.hasPhoto
                  ? ref
                        .watch(
                          ownerPhotoProvider((
                            id: currentMenu.id,
                            stall: false,
                          )),
                        )
                        .asData
                        ?.value
                  : null,
              onSave:
                  ({
                    required name,
                    required categoryId,
                    required price,
                    required isAvailable,
                    required description,
                  }) async {
                    final menu = await ctrl.saveMenu(
                      menuId: savedMenuId,
                      name: name,
                      categoryId: categoryId,
                      price: price,
                      isAvailable: isAvailable,
                      description: description,
                    );
                    if (menu == null || !ctx.mounted) return false;
                    savedMenuId = menu.id;
                    if (ref.read(photoScope).photo != null) {
                      final target = (id: menu.id, stall: false);
                      final uploaded = await photoCtrl.upload(target);
                      if (!uploaded || !ctx.mounted) return false;
                      ref.invalidate(customerPhotoProvider(target));
                      unawaited(ctrl.loadMenus());
                    }
                    if (ctx.mounted) Navigator.of(ctx).pop();
                    return true;
                  },
              onArchive: existing != null && !existing.isArchived
                  ? () async {
                      final ok = await ctrl.archiveMenu(existing.id);
                      if (ok && ctx.mounted) Navigator.of(ctx).pop();
                    }
                  : null,
              onRestore: existing != null && existing.isArchived
                  ? () async {
                      final ok = await ctrl.restoreMenu(existing.id);
                      if (ok && ctx.mounted) Navigator.of(ctx).pop();
                    }
                  : null,
            );
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Navigasi Subhalaman Admin
  // ---------------------------------------------------------------------------

  void _pushAdminAccount(AuthAccountDto account) {
    _roleNavigator?.push<void>(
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
                currentAccount,
                auth.changeAccountEmail,
              ),
              onChangePassword: _scopedCredentialChange(
                currentAccount,
                auth.changeAccountPassword,
              ),
              onThemeModeChanged: ref
                  .read(kcThemeModeProvider.notifier)
                  .setThemeMode,
              onRequestPasswordReset: () {
                unawaited(
                  _performFullLogout(targetScreen: AuthScreen.forgotPassword),
                );
              },
              onLogout: () {
                unawaited(_performFullLogout());
              },
            );
          },
        ),
      ),
    );
  }

  void _pushAdminApplicationDetailById(String applicationId) {
    ref.read(adminApplicationsControllerProvider.notifier).clearMutationError();
    _roleNavigator?.push<void>(
      adminApplicationDetailRoute(
        load: () => ref
            .read(adminRepositoryProvider)
            .getApplication(bearerToken: _bearer, applicationId: applicationId),
      ),
    );
  }

  void _pushAdminUserDetailById(String userId) {
    ref.read(adminUsersControllerProvider.notifier).clearMutationError();
    _roleNavigator?.push<void>(
      adminUserDetailRoute(
        load: () => ref
            .read(adminRepositoryProvider)
            .getUser(bearerToken: _bearer, userId: userId),
      ),
    );
  }

  void _pushAdminStallDetailById(String stallId) {
    _roleNavigator?.push<void>(
      adminStallDetailRoute(
        load: () => ref
            .read(adminRepositoryProvider)
            .getStall(bearerToken: _bearer, stallId: stallId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authControllerProvider, (_, next) {
      unawaited(_syncSessionSideEffects(next));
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
        KcWorkspaceArea.customer => CustomerShellPage(
          key: ValueKey(account.id),
          tabIndex: tab,
          isLoggingOut: auth.isLoggingOut,
          onLogout: () => unawaited(_performFullLogout()),
          account: account,
          onOpenAssistant: _pushFoodAssistant,
          onOpenCart: _pushCart,
          onOpenStall: _pushStallDetail,
          onOpenMenu: (menu) => _pushMenuDetailById(menu.id),
          onOpenOrder: (order) => _pushCustomerOrderDetailById(order.id),
          onOpenEditProfile: () => _pushEditProfileSettings(
            account,
            ProfileSettingsSection.editProfile,
          ),
          onOpenSettings: () => _pushEditProfileSettings(
            account,
            ProfileSettingsSection.settings,
          ),
          onOpenOwnerApplication: () => _pushOwnerApplication(account),
          onEnterOwnerArea: account.role == KcAccountRole.owner
              ? () => ref
                    .read(kcOwnerInCustomerModeProvider.notifier)
                    .enterOwnerMode()
              : null,
        ),
        KcWorkspaceArea.owner => _ownerHome(ref, account),
        KcWorkspaceArea.admin => AdminShellPage(
          key: ValueKey(account.id),
          onOpenAccount: () => _pushAdminAccount(account),
          onOpenApplicationId: _pushAdminApplicationDetailById,
          onOpenApplicationDetail: (app) =>
              _pushAdminApplicationDetailById(app.id),
          onOpenUserDetail: (user) => _pushAdminUserDetailById(user.id),
          onOpenStallDetail: (stall) => _pushAdminStallDetailById(stall.id),
        ),
      };
    },
  );

  Widget _ownerHome(WidgetRef ref, AuthAccountDto account) => buildOwnerShell(
    ref,
    account,
    onOpenAccount: () => _pushOwnerAccount(account),
    onOpenOrderDetail: _pushOwnerOrderDetailById,
    onOpenOrderScan: _pushOwnerOrderScan,
    onOpenCategories: _pushOwnerCategories,
    onOpenAddMenu: () => _pushOwnerMenuForm(),
    onOpenMenuDetail: (menu) => _pushOwnerMenuForm(existing: menu),
    invalidateCustomerPhoto: (target) =>
        ref.invalidate(customerPhotoProvider(target)),
  );
}
