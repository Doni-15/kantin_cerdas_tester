import 'dart:async';

import 'package:kantin_cerdas_backend/src/core/config/app_config.dart';
import 'package:kantin_cerdas_backend/src/core/config/env_config.dart';
import 'package:kantin_cerdas_backend/src/infrastructure/supabase/supabase_client_factory.dart';
import 'package:kantin_cerdas_backend/src/modules/notifications/application/notifications_service.dart';
import 'package:kantin_cerdas_backend/src/modules/notifications/data/http_fcm_transport.dart';
import 'package:kantin_cerdas_backend/src/modules/notifications/data/supabase_notification_store.dart';
import 'package:kantin_cerdas_backend/src/modules/notifications/data/supabase_realtime_broadcaster.dart'
    show SupabaseHttpRealtimeBroadcaster;
import 'package:kantin_cerdas_backend/src/modules/notifications/domain/fcm_transport.dart';
import 'package:kantin_cerdas_backend/src/modules/notifications/domain/notification_store.dart';
import 'package:kantin_cerdas_backend/src/modules/notifications/domain/notifications_config.dart';
import 'package:kantin_cerdas_backend/src/modules/notifications/domain/realtime_broadcaster.dart';
import 'package:shelf/shelf.dart';

NotificationsService buildNotificationsService(
  AppConfig config, {
  required SupabaseClientFactory factory,
  EnvConfig? env,
  NotificationsConfig? notificationsConfig,
  NotificationStore? notificationStore,
  FcmTransport? fcmTransport,
  RealtimeBroadcaster? realtimeBroadcaster,
}) {
  final resolvedNotifConfig =
      notificationsConfig ??
      (env != null
          ? NotificationsConfig.fromEnv(env)
          : const NotificationsConfig.defaults());
  final resolvedNotifStore =
      notificationStore ?? SupabaseNotificationStore(factory);
  final resolvedFcmTransport =
      fcmTransport ??
      (resolvedNotifConfig.isFcmActive
          ? HttpFcmTransport(config: resolvedNotifConfig)
          : const DisabledFcmTransport());
  final resolvedBroadcaster =
      realtimeBroadcaster ??
      (resolvedNotifConfig.supabaseBroadcastEnabled
          ? SupabaseHttpRealtimeBroadcaster(
              supabaseConfig: config.supabase,
              enabled: true,
            )
          : const NoopRealtimeBroadcaster());
  return NotificationsService(
    store: resolvedNotifStore,
    fcmTransport: resolvedFcmTransport,
    broadcaster: resolvedBroadcaster,
    config: resolvedNotifConfig,
  );
}

Handler withBestEffortNotificationDispatch(
  Handler inner,
  NotificationsService service,
) {
  return (Request request) async {
    final response = await inner(request);
    final isMutation =
        request.method == 'POST' ||
        request.method == 'PUT' ||
        request.method == 'PATCH' ||
        request.method == 'DELETE';
    if (isMutation && response.statusCode >= 200 && response.statusCode < 300) {
      final hasLiveTarget =
          service.broker.subscriberCount > 0 ||
          service.pushWorker.isEnabled ||
          service.config.supabaseBroadcastEnabled;
      if (hasLiveTarget) {
        unawaited(service.dispatchPendingBestEffort());
      }
    }
    return response;
  };
}
