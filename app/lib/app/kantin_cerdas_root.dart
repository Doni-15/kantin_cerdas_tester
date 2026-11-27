import 'dart:async';
import 'dart:io';

import 'package:app_links/app_links.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/router/kc_app_router.dart';
import 'package:kantin_cerdas/core/router/kc_role_router.dart';
import 'package:kantin_cerdas/features/admin/application/admin_controllers.dart';
import 'package:kantin_cerdas/features/admin/application/admin_state.dart';
import 'package:kantin_cerdas/features/admin/data/repositories/admin_repository.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_account_page.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_application_detail_page.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_shell_page.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_stall_detail_page.dart';
import 'package:kantin_cerdas/features/admin/presentation/pages/admin_user_detail_page.dart';
import 'package:kantin_cerdas/features/ai/application/ai_controller.dart';
import 'package:kantin_cerdas/features/ai/presentation/pages/food_assistant_page.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/auth/application/auth_state.dart';
import 'package:kantin_cerdas/features/auth/data/auth_platform.dart';
import 'package:kantin_cerdas/features/customer/application/customer_controllers.dart';
import 'package:kantin_cerdas/features/customer/application/customer_state.dart';
import 'package:kantin_cerdas/features/customer/application/customer_media.dart';
import 'package:kantin_cerdas/features/customer/data/repositories/checkout_attempt_store.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';
import 'package:kantin_cerdas/features/customer/data/repositories/customer_repository.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/cart_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/checkout_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/customer_order_detail_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/customer_shell_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/edit_profile_settings_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/menu_detail_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/owner_application_page.dart';
import 'package:kantin_cerdas/features/customer/presentation/pages/stall_detail_page.dart';
import 'package:kantin_cerdas/features/notifications/application/push_notification_coordinator.dart';
import 'package:kantin_cerdas/features/notifications/application/realtime_order_sync_controller.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/push_messaging_client.dart';
import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';
import 'package:kantin_cerdas/features/owner/application/owner_controllers.dart';
import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/features/owner/data/repositories/owner_repository.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_account_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_categories_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_menu_form_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_order_detail_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_order_scan_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_shell_page.dart';
import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';

/// Composition root produksi yang menyambungkan:
/// Splash/Session Restore -> Auth Flow -> Role Router otoritatif
/// (`CustomerShellPage` / `OwnerShellPage` / `AdminShellPage`) -> Subhalaman ->
/// Deep Link & Realtime/Push Coordinator (`ORDER-017A`, `ADMIN-005`, `R2`).
class KantinCerdasRoot extends ConsumerStatefulWidget {
  const KantinCerdasRoot({
    super.key,
    required this.child,
    this.autoRestoreSession = true,
    this.initialDeepLink,
    this.deviceId = 'android-local-device',
  });

  final bool autoRestoreSession;
  final Uri? initialDeepLink;
  final String deviceId;
  final Widget child;

  static Widget roleHome(BuildContext context, KcWorkspaceArea area, int tab) => context
      .findAncestorStateOfType<_KantinCerdasRootState>()!
      ._roleHome(area, tab);

  @override
  ConsumerState<KantinCerdasRoot> createState() => _KantinCerdasRootState();
}

class _KantinCerdasRootState extends ConsumerState<KantinCerdasRoot> {
  StreamSubscription<IncomingPushMessage>? _foregroundSub;
  StreamSubscription<IncomingPushMessage>? _openedAppSub;
  PushNotificationCoordinator? _pushCoordinator;
  StreamSubscription<void>? _authLinkSubscription;
  String? _syncedUserId;
  bool _initialPushChecked = false;

  @override
  void initState() {
    super.initState();
    _pushCoordinator = PushNotificationCoordinator(
      onAuthoritativeRefresh: _handleAuthoritativeRefresh,
      onNavigateToDestination: _navigateToPushDestination,
      onForegroundBanner: _showForegroundBanner,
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
      unawaited(
        _pushCoordinator?.handleIncoming(
          message: message,
          account: ref.read(authControllerProvider).account,
        ),
      );
    });
    _openedAppSub = pushClient.onMessageOpenedApp.listen((message) {
      unawaited(
        _pushCoordinator?.handleIncoming(
          message: message,
          account: ref.read(authControllerProvider).account,
        ),
      );
    });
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
  }

  Future<void> _handleInitialLink(Uri? initial) async {
    if (initial != null && await _handleDeepLink(initial)) return;
    if (mounted && widget.autoRestoreSession) {
      await ref.read(authControllerProvider.notifier).restoreSession();
    }
  }

  Future<bool> _handleDeepLink(Uri uri) async {
    final auth = ref.read(authControllerProvider.notifier);
    if (AuthPlatform.isGoogleCallback(uri)) {
      await auth.handleGoogleCallback(uri);
      return true;
    }
    final intent = parseAppDeepLink(
      uri,
      emailHost: ref.read(kcAppConfigProvider).authEmailLinkHost,
    );
    if (intent == null) return false;
    switch (intent.type) {
      case KcDeepLinkType.passwordReset:
        await auth.openPasswordResetLink(intent.tokenHash ?? '');
      case KcDeepLinkType.emailVerification:
        auth.openVerificationLink(intent.tokenHash);
    }
    return true;
  }

  Future<void> _handleAuthoritativeRefresh(String reason) async {
    final auth = ref.read(authControllerProvider);
    final account = auth.account;
    if (account == null || !account.profileComplete) return;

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
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message.body.isNotEmpty
                ? message.body
                : (message.title.isNotEmpty
                      ? message.title
                      : 'Pembaruan pesanan tersedia.'),
          ),
          action: SnackBarAction(
            label: 'Lihat',
            onPressed: () => _navigateToPushDestination(destination),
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
        ref.read(kcOwnerInCustomerModeProvider.notifier).enterOwnerMode();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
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
        account.profileComplete;

    if (!isAuth) {
      if (_syncedUserId != null) {
        _syncedUserId = null;
        _initialPushChecked = false;
        _pushCoordinator?.clearDeduplicationCache();
        ref.read(kcOwnerInCustomerModeProvider.notifier).reset();
        await ref
            .read(realtimeOrderSyncControllerProvider.notifier)
            .cleanupOnLogout();
      }
      return;
    }

    if (_syncedUserId == account.id) return;
    _syncedUserId = account.id;

    // Muat data awal sesuai role otoritatif backend.
    switch (account.role) {
      case KcAccountRole.customer:
        unawaited(
          ref.read(customerHomeControllerProvider.notifier).loadStalls(),
        );
        unawaited(ref.read(customerCartControllerProvider.notifier).loadCart());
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

    // Admin dikecualikan dari realtime/push (ADMIN-005).
    if (account.role != KcAccountRole.admin) {
      await ref
          .read(realtimeOrderSyncControllerProvider.notifier)
          .startForSession(
            session: session,
            deviceId: widget.deviceId,
            onAuthoritativeRefresh: _handleAuthoritativeRefresh,
          );

      if (!_initialPushChecked) {
        _initialPushChecked = true;
        final initialMsg = await ref
            .read(pushMessagingClientProvider)
            .getInitialMessage();
        if (initialMsg != null && mounted) {
          await _pushCoordinator?.handleIncoming(
            message: initialMsg,
            account: account,
          );
        }
      }
    }
  }

  Future<void> _performFullLogout() async {
    final token = ref.read(authControllerProvider).session?.accessToken;
    await ref
        .read(realtimeOrderSyncControllerProvider.notifier)
        .cleanupOnLogout(bearerToken: token);
    ref.read(kcOwnerInCustomerModeProvider.notifier).reset();
    _pushCoordinator?.clearDeduplicationCache();
    _syncedUserId = null;
    await ref.read(authControllerProvider.notifier).logout();
  }

  String get _bearer =>
      ref.read(authControllerProvider).session?.accessToken ?? '';

  // ---------------------------------------------------------------------------
  // Navigasi Subhalaman Customer & AI
  // ---------------------------------------------------------------------------

  void _pushFoodAssistant() {
    unawaited(ref.read(aiAssistantControllerProvider.notifier).loadStatus());
    _roleNavigator?.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Consumer(
          builder: (ctx, ref, _) {
            final aiState = ref.watch(aiAssistantControllerProvider);
            final aiCtrl = ref.read(aiAssistantControllerProvider.notifier);
            return FoodAssistantPage(
              aiState: aiState,
              onSendMessage: (text) => aiCtrl.sendMessage(text),
              onSearchCatalogFallback: (q) => aiCtrl.searchCatalogFallback(q),
              onOpenMenuDetail: (rec) => _pushMenuDetailById(rec.id),
            );
          },
        ),
      ),
    );
  }

  void _pushStallDetail(CatalogStallDto stall) {
    _roleNavigator?.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _AsyncRouteLoader<CustomerStallDetailDto>(
          load: () => ref
              .read(customerRepositoryProvider)
              .getStallDetail(bearerToken: _bearer, stallId: stall.id),
          loadingMessage: 'Memuat detail kantin...',
          builder: (ctx, detail, reload) => Consumer(
            builder: (_, ref, _) {
              final cartState = ref.watch(customerCartControllerProvider);
              return StallDetailPage(
                detail: detail,
                stallPhotoProvider: detail.stall.hasPhoto ? ref.watch(customerPhotoProvider((id: detail.stall.id, stall: true))).asData?.value : null,
                cartItemCount: cartState.cart.itemCount,
                onOpenCart: _pushCart,
                onOpenMenu: (menu) => _pushMenuDetailById(menu.id),
                onAddMenu: (menu) => _addCustomerItem(ctx, menu.id, 1, null, false),
                onRetry: reload,
              );
            },
          ),
        ),
      ),
    );
  }

  void _pushMenuDetailById(String menuId) {
    _roleNavigator?.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _AsyncRouteLoader<CustomerMenuDetailDto>(
          load: () => ref
              .read(customerRepositoryProvider)
              .getMenuDetail(bearerToken: _bearer, menuId: menuId),
          loadingMessage: 'Memuat detail menu...',
          builder: (ctx, detail, _) => Consumer(
            builder: (innerCtx, ref, _) {
              final cartState = ref.watch(customerCartControllerProvider);
              return MenuDetailPage(
                detail: detail,
                photoProvider: detail.menu.hasPhoto ? ref.watch(customerPhotoProvider((id: menuId, stall: false))).asData?.value : null,
                currentCartStallId: cartState.cart.stall?.id,
                currentCartStallName: cartState.cart.stall?.name,
                cartItemCount: cartState.cart.itemCount,
                isSubmitting: cartState.isMutating,
                onOpenCart: _pushCart,
                onAddToCart: (qty, note, replace) async {
                  final added = await _addCustomerItem(innerCtx, menuId, qty, note, replace);
                  if (added && innerCtx.mounted) Navigator.of(innerCtx).pop();

                },
              );
            },
          ),
        ),
      ),
    );
  }

  Future<bool> _addCustomerItem(BuildContext context, String menuId, int qty, String? note, bool replace) async {
    final cart = ref.read(customerCartControllerProvider.notifier);
    Future<CartAddOutcome> add(bool confirmed) =>
        cart.addItem(menuItemId: menuId, quantity: qty, itemNote: note, replaceStall: confirmed);
    var result = await add(replace);
    if (!context.mounted) return false;
    if (result.status == CartAddStatus.requiresReplaceConfirmation && !replace) {
      final confirmed = await KcConfirmSheet.show(context, title: 'Ganti isi keranjang?',
        description: 'Keranjang berisi menu dari kantin lain. Ganti dengan menu yang dipilih?',
        confirmLabel: 'Ganti Keranjang', isDestructive: true);
      if (confirmed != true || !context.mounted) return false;
      result = await add(true);
    }
    if (context.mounted && result.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.errorMessage!)));
    }
    return result.status == CartAddStatus.added;
  }

  void _pushCart() {
    unawaited(ref.read(customerCheckoutControllerProvider.notifier).restorePending());
    unawaited(ref.read(customerCartControllerProvider.notifier).loadCart());
    _roleNavigator?.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Consumer(
          builder: (ctx, ref, _) {
            final cartState = ref.watch(customerCartControllerProvider);
            final cartCtrl = ref.read(customerCartControllerProvider.notifier);
            return CartPage(
              cart: cartState.cart,
              onRecoverCheckout: ref.watch(customerCheckoutControllerProvider).isUncertain ? _pushCheckout : null,
              onRetry: () => cartCtrl.loadCart(),
              isLoading: cartState.isLoading,
              isMutating: cartState.isMutating,
              errorMessage: cartState.errorMessage,
              onUpdateQuantity: (id, qty) =>
                  cartCtrl.updateItem(itemId: id, quantity: qty),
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
              onProceedCheckout: _pushCheckout,
              onBrowseStalls: () => Navigator.of(ctx).pop(),
            );
          },
        ),
      ),
    );
  }

  void _pushCheckout() {
    unawaited(ref.read(customerCheckoutControllerProvider.notifier).restorePending());
    _roleNavigator?.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Consumer(
          builder: (ctx, ref, _) {
            final cartState = ref.watch(customerCartControllerProvider);
            final checkoutState = ref.watch(customerCheckoutControllerProvider);
            final checkoutCtrl = ref.read(
              customerCheckoutControllerProvider.notifier,
            );
            return CheckoutPage(
              cart: cartState.cart,
              checkoutState: checkoutState.copyWith(isOffline: ref.watch(checkoutOfflineProvider).asData?.value ?? true),
              onBackToCartForReview: () { unawaited(ref.read(customerCartControllerProvider.notifier).loadCart()); Navigator.of(ctx).pop(); },
              onSubmitOrder: () async {
                final order = await checkoutCtrl.submitCheckout(
                  cart: cartState.cart,
                );
                if (order != null && ctx.mounted) {
                  Navigator.of(ctx).pop();
                  _pushCustomerOrderDetail(order);
                }
              },
              onCheckUncertainAttempt: () async {
                final order = await checkoutCtrl.checkUncertainAttempt();
                if (order != null && ctx.mounted) {
                  Navigator.of(ctx).pop();
                  _pushCustomerOrderDetail(order);
                }
              },
            );
          },
        ),
      ),
    );
  }

  void _pushCustomerOrderDetailById(String orderId) {
    _roleNavigator?.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _AsyncRouteLoader<CustomerOrderDetailDto>(
          load: () => ref
              .read(customerRepositoryProvider)
              .getOrderDetail(bearerToken: _bearer, orderId: orderId),
          loadingMessage: 'Memuat detail pesanan...',
          builder: (ctx, detail, reload) => CustomerOrderDetailPage(
            order: detail,
            onCancelOrder: () async {
              final updated = await ref
                  .read(customerOrdersControllerProvider.notifier)
                  .cancelOrder(detail.summary.id);
              if (updated != null) reload();
            },
          ),
        ),
      ),
    );
  }

  void _pushCustomerOrderDetail(CustomerOrderDetailDto detail) {
    _pushCustomerOrderDetailById(detail.summary.id);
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
            return EditProfileSettingsPage(
              account: authState.account ?? account,
              themeMode: themeMode,
              initialSection: section,
              photoProvider: ref.watch(authPhotoPreviewProvider) ?? ref.watch(savedProfilePhotoProvider).asData?.value,
              hasPendingPhoto: authState.pendingPhotoBytes != null,
              isGooglePhoto: account.googlePhoto != null && authState.pendingPhotoBytes == null,
              isSaving: authState.isUploadingPhoto || authState.isPickingPhoto,
              errorMessage: authState.errorMessage,
              onChangePhotoPressed: auth.pickProfilePhoto,
              onSaveName: auth.saveEditedProfile,
              onThemeModeChanged: ref
                  .read(kcThemeModeProvider.notifier)
                  .setThemeMode,
              onRequestPasswordReset: () {
                Navigator.of(ctx).pop();
                ref.read(authControllerProvider.notifier).goToForgotPassword();
              },
            );
          },
        ),
      ),
    );
  }

  void _pushOwnerApplication(AuthAccountDto account) {
    unawaited(
      ref.read(customerOwnerApplicationControllerProvider.notifier).loadState(),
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
        builder: (ctx) => OwnerAccountPage(
          account: account,
          onOpenAccountInfo: () => _pushEditProfileSettings(
            account,
            ProfileSettingsSection.editProfile,
          ),
          onOpenSettings: () => _pushEditProfileSettings(
            account,
            ProfileSettingsSection.settings,
          ),
          onSwitchToCustomer: () {
            Navigator.of(ctx).pop();
            ref
                .read(kcOwnerInCustomerModeProvider.notifier)
                .enterCustomerMode();
          },
          onLogout: () {
            Navigator.of(ctx).pop();
            unawaited(_performFullLogout());
          },
        ),
      ),
    );
  }

  void _pushOwnerOrderDetailById(String orderId) {
    _roleNavigator?.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _AsyncRouteLoader<OwnerOrderDetailDto>(
          load: () => ref
              .read(ownerRepositoryProvider)
              .getOrder(bearerToken: _bearer, orderId: orderId),
          loadingMessage: 'Memuat detail pesanan...',
          builder: (ctx, detail, reload) => Consumer(
            builder: (_, ref, _) {
              final ordersState = ref.watch(ownerOrdersControllerProvider);
              final ctrl = ref.read(ownerOrdersControllerProvider.notifier);
              Future<void> run(Future<OwnerOrderDetailDto?> action) async {
                final updated = await action;
                if (updated != null) {
                  unawaited(ctrl.loadOrders());
                  reload();
                }
              }

              return OwnerOrderDetailPage(
                detail: detail,
                isTransitioning: ordersState.isTransitioning,
                errorMessage: ordersState.errorMessage,
                onAccept: () => run(ctrl.accept(detail.summary.id)),
                onReject: (r) => run(ctrl.reject(detail.summary.id, r)),
                onMarkReady: () => run(ctrl.markReady(detail.summary.id)),
                onFailFulfillment: (r) =>
                    run(ctrl.failFulfillment(detail.summary.id, r)),
                onComplete: () => run(ctrl.complete(detail.summary.id)),
                onMarkNotPickedUp: () =>
                    run(ctrl.markNotPickedUp(detail.summary.id)),
                onFailPickup: (r) => run(ctrl.failPickup(detail.summary.id, r)),
              );
            },
          ),
        ),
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

  void _pushOwnerCategories() {
    unawaited(
      ref.read(ownerCategoriesControllerProvider.notifier).loadCategories(),
    );
    _roleNavigator?.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Consumer(
          builder: (_, ref, _) {
            final state = ref.watch(ownerCategoriesControllerProvider);
            final ctrl = ref.read(ownerCategoriesControllerProvider.notifier);
            return OwnerCategoriesPage(
              categoriesState: state,
              onCreateCategory: ctrl.createCategory,
              onRenameCategory: ctrl.renameCategory,
              onDeleteCategory: ctrl.deleteCategory,
            );
          },
        ),
      ),
    );
  }

  void _pushOwnerMenuForm({OwnerMenuDto? existing}) {
    unawaited(
      ref.read(ownerCategoriesControllerProvider.notifier).loadCategories(),
    );
    _roleNavigator?.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Consumer(
          builder: (ctx, ref, _) {
            final catState = ref.watch(ownerCategoriesControllerProvider);
            final menuState = ref.watch(ownerMenusControllerProvider);
            final ctrl = ref.read(ownerMenusControllerProvider.notifier);
            return OwnerMenuFormPage(
              categories: catState.items,
              existingMenu: existing,
              isSaving: menuState.isMutating,
              errorMessage: menuState.errorMessage,
              onSave:
                  ({
                    required name,
                    required categoryId,
                    required price,
                    required isAvailable,
                    required description,
                  }) async {
                    final ok = await ctrl.saveMenu(
                      menuId: existing?.id,
                      name: name,
                      categoryId: categoryId,
                      price: price,
                      isAvailable: isAvailable,
                      description: description,
                    );
                    if (ok && ctx.mounted) Navigator.of(ctx).pop();
                    return ok;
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
            return AdminAccountPage(
              account: account,
              themeMode: themeMode,
              onThemeModeChanged: ref
                  .read(kcThemeModeProvider.notifier)
                  .setThemeMode,
              onRequestPasswordReset: () {
                Navigator.of(ctx).pop();
                ref.read(authControllerProvider.notifier).goToForgotPassword();
              },
              onLogout: () {
                Navigator.of(ctx).pop();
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
      MaterialPageRoute<void>(
        builder: (_) => _AsyncRouteLoader<AdminApplicationDto>(
          load: () => ref
              .read(adminRepositoryProvider)
              .getApplication(
                bearerToken: _bearer,
                applicationId: applicationId,
              ),
          loadingMessage: 'Memuat detail pengajuan...',
          builder: (ctx, application, reload) => Consumer(
            builder: (_, ref, _) {
              final appState = ref.watch(adminApplicationsControllerProvider);
              final ctrl = ref.read(
                adminApplicationsControllerProvider.notifier,
              );
              return AdminApplicationDetailPage(
                application: application,
                isMutating: appState.isMutating,
                errorMessage: appState.mutationErrorMessage,
                onApprove: () async {
                  final updated = await ctrl.approveApplication(application.id);
                  if (updated != null) {
                    unawaited(
                      ref
                          .read(adminDashboardControllerProvider.notifier)
                          .loadDashboard(),
                    );
                    reload();
                  }
                },
                onReject: (reason) async {
                  final updated = await ctrl.rejectApplication(
                    application.id,
                    reason,
                  );
                  if (updated != null) {
                    unawaited(
                      ref
                          .read(adminDashboardControllerProvider.notifier)
                          .loadDashboard(),
                    );
                    reload();
                  }
                },
              );
            },
          ),
        ),
      ),
    );
  }

  void _pushAdminUserDetailById(String userId) {
    ref.read(adminUsersControllerProvider.notifier).clearMutationError();
    _roleNavigator?.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _AsyncRouteLoader<AdminUserDto>(
          load: () => ref
              .read(adminRepositoryProvider)
              .getUser(bearerToken: _bearer, userId: userId),
          loadingMessage: 'Memuat detail pengguna...',
          builder: (ctx, user, reload) => Consumer(
            builder: (_, ref, _) {
              final usersState = ref.watch(adminUsersControllerProvider);
              final ctrl = ref.read(adminUsersControllerProvider.notifier);
              return AdminUserDetailPage(
                user: user,
                isMutating: usersState.isMutating,
                errorMessage: usersState.mutationErrorMessage,
                onDeactivate: (reason) async {
                  final updated = await ctrl.deactivateUser(user.id, reason);
                  if (updated != null) reload();
                },
                onReactivate: () async {
                  final updated = await ctrl.reactivateUser(user.id);
                  if (updated != null) reload();
                },
              );
            },
          ),
        ),
      ),
    );
  }

  void _pushAdminStallDetailById(String stallId) {
    _roleNavigator?.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _AsyncRouteLoader<AdminStallDto>(
          load: () => ref
              .read(adminRepositoryProvider)
              .getStall(bearerToken: _bearer, stallId: stallId),
          loadingMessage: 'Memuat detail kantin...',
          builder: (_, stall, _) => AdminStallDetailPage(stall: stall),
        ),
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
          tabIndex: tab,
          onLogout: _performFullLogout,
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
        KcWorkspaceArea.owner => OwnerShellPage(
          onOpenAccount: () => _pushOwnerAccount(account),
          onOpenOrderDetail: (order) => _pushOwnerOrderDetailById(order.id),
          onOpenOrderScan: _pushOwnerOrderScan,
          onOpenCategories: _pushOwnerCategories,
          onOpenAddMenu: () => _pushOwnerMenuForm(),
          onOpenMenuDetail: (menu) => _pushOwnerMenuForm(existing: menu),
        ),
        KcWorkspaceArea.admin => AdminShellPage(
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
}

class _AsyncRouteLoader<T> extends StatefulWidget {
  const _AsyncRouteLoader({
    required this.load,
    required this.loadingMessage,
    required this.builder,
  });

  final Future<T> Function() load;
  final String loadingMessage;
  final Widget Function(BuildContext context, T data, VoidCallback reload)
  builder;

  @override
  State<_AsyncRouteLoader<T>> createState() => _AsyncRouteLoaderState<T>();
}

class _AsyncRouteLoaderState<T> extends State<_AsyncRouteLoader<T>> {
  T? _data;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_fetch());
  }

  Future<void> _fetch() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.load();
      if (!mounted) return;
      setState(() {
        _data = result;
        _loading = false;
      });
    } on KcApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.safeUserMessage;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Gagal memuat data. Coba lagi.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) {
      return Scaffold(
        appBar: AppBar(),
        body: KcLoadingState(message: widget.loadingMessage),
      );
    }
    if (_error != null && _data == null) {
      return Scaffold(
        appBar: AppBar(),
        body: KcEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Gagal memuat halaman',
          description: _error,
          actionLabel: 'Coba Lagi',
          onAction: _fetch,
        ),
      );
    }
    return widget.builder(context, _data as T, _fetch);
  }
}
