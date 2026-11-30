package id.kantincerdas.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build

internal object OrderNotificationAlerts {
    const val channelId = "kantin_order_updates"
    private const val actionTap = "id.kantincerdas.app.NOTIFICATION_TAP"
    const val tagPrefix = "kc_order_push:"
    const val notificationId = 1

    fun tapHandle(context: Context, intent: Intent?): String? {
        if (intent?.action != actionTap) return null
        val uri = intent.data ?: return null
        if (uri.scheme != context.packageName || uri.host != "order-push" ||
            uri.pathSegments.size != 1
        ) return null
        return uri.pathSegments.single().takeIf(OrderPushEnvelope::validId)
    }

    fun manager(context: Context): NotificationManager =
        context.getSystemService(NotificationManager::class.java)

    fun ensureChannel(manager: NotificationManager) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(channelId, "Pembaruan Pesanan", NotificationManager.IMPORTANCE_HIGH)
                    .apply { lockscreenVisibility = Notification.VISIBILITY_SECRET },
            )
        }
    }

    @Suppress("DEPRECATION")
    fun buildAlert(context: Context, handle: String, ttlMillis: Long): Notification {
        val intent = Intent(context, MainActivity::class.java).apply {
            action = actionTap
            data = Uri.Builder().scheme(context.packageName).authority("order-push")
                .appendPath(handle).build()
            flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val pending = PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, channelId).setTimeoutAfter(ttlMillis)
        } else {
            Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH)
        }
        return builder
            .setSmallIcon(android.R.drawable.ic_popup_reminder)
            .setContentTitle("Kantin Cerdas")
            .setContentText("Buka aplikasi untuk melihat pembaruan pesanan.")
            .setCategory(Notification.CATEGORY_STATUS)
            .setVisibility(Notification.VISIBILITY_SECRET)
            .setAutoCancel(true)
            .setContentIntent(pending)
            .build()
    }

    fun cancelOrderAlerts(context: Context) {
        try {
            val notifications = manager(context)
            for (alert in notifications.activeNotifications) {
                if (alert.tag?.startsWith(tagPrefix) == true) {
                    notifications.cancel(alert.tag, alert.id)
                }
            }
        } catch (_: SecurityException) {
            // The scope is already disabled when the app can't access its alerts.
        }
    }
}
