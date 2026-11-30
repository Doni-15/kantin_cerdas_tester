import 'package:kantin_cerdas_backend/src/app/bootstrap.dart'
    show buildAppHandler;
import 'package:kantin_cerdas_backend/src/core/config/app_config.dart';
import 'package:kantin_cerdas_backend/src/core/config/env_config.dart';
import 'package:kantin_cerdas_backend/src/modules/admin/domain/admin_store.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_provider.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_provider_config.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_store.dart';
import 'package:kantin_cerdas_backend/src/modules/auth/domain/auth_gateway.dart';
import 'package:kantin_cerdas_backend/src/modules/auth/domain/avatar_store.dart';
import 'package:kantin_cerdas_backend/src/modules/catalog/domain/catalog_store.dart';
import 'package:kantin_cerdas_backend/src/modules/customer/domain/customer_store.dart';
import 'package:kantin_cerdas_backend/src/modules/notifications/domain/fcm_transport.dart';
import 'package:kantin_cerdas_backend/src/modules/notifications/domain/notification_store.dart';
import 'package:kantin_cerdas_backend/src/modules/notifications/domain/notifications_config.dart';
import 'package:kantin_cerdas_backend/src/modules/notifications/domain/realtime_broadcaster.dart';
import 'package:kantin_cerdas_backend/src/modules/owner/domain/owner_store.dart';
import 'package:shelf/shelf.dart';

Handler buildAppHandlerWithAllModulesAndAi(
  AppConfig config, {
  EnvConfig? env,
  AiProviderConfig? aiConfig,
  NotificationsConfig? notificationsConfig,
  AuthGateway? authGateway,
  AvatarStore? avatarStore,
  CatalogStore? catalogStore,
  OwnerStore? ownerStore,
  OwnerMediaStore? ownerMediaStore,
  CustomerStore? customerStore,
  AdminStore? adminStore,
  AiStore? aiStore,
  AiProvider? aiProvider,
  NotificationStore? notificationStore,
  FcmTransport? fcmTransport,
  RealtimeBroadcaster? realtimeBroadcaster,
}) => buildAppHandler(
  config,
  env: env,
  aiConfig: aiConfig,
  notificationsConfig: notificationsConfig,
  authGateway: authGateway,
  avatarStore: avatarStore,
  catalogStore: catalogStore,
  ownerStore: ownerStore,
  ownerMediaStore: ownerMediaStore,
  customerStore: customerStore,
  adminStore: adminStore,
  aiStore: aiStore,
  aiProvider: aiProvider,
  notificationStore: notificationStore,
  fcmTransport: fcmTransport,
  realtimeBroadcaster: realtimeBroadcaster,
);

Handler buildAppHandlerWithOwner(
  AppConfig config, {
  AuthGateway? authGateway,
  AvatarStore? avatarStore,
  CatalogStore? catalogStore,
  OwnerStore? ownerStore,
  OwnerMediaStore? ownerMediaStore,
}) => buildAppHandler(
  config,
  authGateway: authGateway,
  avatarStore: avatarStore,
  catalogStore: catalogStore,
  ownerStore: ownerStore,
  ownerMediaStore: ownerMediaStore,
);

Handler buildAppHandlerWithCustomer(
  AppConfig config, {
  AuthGateway? authGateway,
  AvatarStore? avatarStore,
  CatalogStore? catalogStore,
  OwnerStore? ownerStore,
  OwnerMediaStore? ownerMediaStore,
  CustomerStore? customerStore,
}) => buildAppHandler(
  config,
  authGateway: authGateway,
  avatarStore: avatarStore,
  catalogStore: catalogStore,
  ownerStore: ownerStore,
  ownerMediaStore: ownerMediaStore,
  customerStore: customerStore,
);

Handler buildAppHandlerWithCustomerAndOwner(
  AppConfig config, {
  AuthGateway? authGateway,
  AvatarStore? avatarStore,
  CatalogStore? catalogStore,
  OwnerStore? ownerStore,
  OwnerMediaStore? ownerMediaStore,
  CustomerStore? customerStore,
}) => buildAppHandler(
  config,
  authGateway: authGateway,
  avatarStore: avatarStore,
  catalogStore: catalogStore,
  ownerStore: ownerStore,
  ownerMediaStore: ownerMediaStore,
  customerStore: customerStore,
);

Handler buildAppHandlerWithAdmin(
  AppConfig config, {
  AuthGateway? authGateway,
  AvatarStore? avatarStore,
  CatalogStore? catalogStore,
  OwnerStore? ownerStore,
  OwnerMediaStore? ownerMediaStore,
  CustomerStore? customerStore,
  AdminStore? adminStore,
}) => buildAppHandler(
  config,
  authGateway: authGateway,
  avatarStore: avatarStore,
  catalogStore: catalogStore,
  ownerStore: ownerStore,
  ownerMediaStore: ownerMediaStore,
  customerStore: customerStore,
  adminStore: adminStore,
);

Handler buildAppHandlerWithAllModules(
  AppConfig config, {
  AuthGateway? authGateway,
  AvatarStore? avatarStore,
  CatalogStore? catalogStore,
  OwnerStore? ownerStore,
  OwnerMediaStore? ownerMediaStore,
  CustomerStore? customerStore,
  AdminStore? adminStore,
}) => buildAppHandler(
  config,
  authGateway: authGateway,
  avatarStore: avatarStore,
  catalogStore: catalogStore,
  ownerStore: ownerStore,
  ownerMediaStore: ownerMediaStore,
  customerStore: customerStore,
  adminStore: adminStore,
);
