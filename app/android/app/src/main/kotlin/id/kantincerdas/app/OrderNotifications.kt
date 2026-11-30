package id.kantincerdas.app

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.util.AtomicFile
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.util.UUID
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/** The Android notification and tap boundary. All records are installation-private. */
internal object OrderNotifications {
    private const val metadataEnabled = "id.kantincerdas.app.FCM_ENABLED"
    private const val fileName = "kc_order_notification_scope"
    private const val maxRecords = 64
    private const val maxSeen = 128
    private const val maxFileBytes = 64 * 1024

    @Volatile
    var foreground = false
    private var accepting = true

    private data class Tap(
        val handle: String,
        val envelope: OrderPushEnvelope,
        val consumed: Boolean = false,
    )

    private data class Scope(
        val bindingId: String,
        val role: String,
        val taps: List<Tap> = emptyList(),
        val seen: List<String> = emptyList(),
    )

    @Suppress("DEPRECATION")
    fun isEnabled(context: Context): Boolean =
        try {
            context.packageManager
                .getApplicationInfo(context.packageName, PackageManager.GET_META_DATA)
                .metaData?.getBoolean(metadataEnabled) == true
        } catch (_: PackageManager.NameNotFoundException) {
            false
        }

    @Synchronized
    fun bind(context: Context, bindingId: String, role: String): Boolean {
        if (!isEnabled(context) ||
            !OrderPushEnvelope.validId(bindingId) ||
            (role != "owner" && role != "customer")
        ) return false
        val wasAccepting = accepting
        accepting = false
        try {
            val old = readScope(context, System.currentTimeMillis())
            if (old?.bindingId != bindingId || old.role != role || !wasAccepting) {
                writeScope(context, Scope(bindingId, role))
                OrderNotificationAlerts.cancelOrderAlerts(context)
            }
            OrderNotificationAlerts.ensureChannel(OrderNotificationAlerts.manager(context))
            accepting = true
            return true
        } catch (error: IOException) {
            discardScope(context)
            throw error
        } catch (error: SecurityException) {
            discardScope(context)
            throw error
        }
    }

    @Synchronized
    fun clear(context: Context, expectedBindingId: String?): Boolean {
        val scope = try {
            readScope(context, System.currentTimeMillis())
        } catch (error: IOException) {
            discardScope(context)
            throw error
        } catch (error: SecurityException) {
            discardScope(context)
            throw error
        }
        if (expectedBindingId != null &&
            scope != null &&
            scope.bindingId != expectedBindingId
        ) return false
        accepting = false
        // Stop acceptance on disk before clearing visible alerts. The finally
        // also clears displayed notifications if disk cleanup is unavailable.
        try {
            writeScope(context, null)
        } catch (error: IOException) {
            deleteScope(context)
            throw error
        } catch (error: SecurityException) {
            deleteScope(context)
            throw error
        } finally {
            OrderNotificationAlerts.cancelOrderAlerts(context)
        }
        return true
    }

    @Synchronized
    fun claimForeground(context: Context, data: Map<String, String>): Boolean {
        if (!foreground || !accepting || !isEnabled(context)) return false
        val now = System.currentTimeMillis()
        val envelope = OrderPushEnvelope.parse(data, now) ?: return false
        val scope = readScope(context, now) ?: return false
        if (!envelope.matches(scope.bindingId, scope.role) ||
            envelope.eventId in scope.seen ||
            !foreground
        ) return false
        writeScope(context, scope.withSeen(envelope.eventId))
        if (!foreground) {
            // Don't consume an event if the Activity lost focus during the disk commit.
            writeScope(context, scope)
            return false
        }
        return true
    }

    @Synchronized
    fun displayInBackground(context: Context, data: Map<String, String>) {
        if (foreground || !accepting || !isEnabled(context)) return
        val now = System.currentTimeMillis()
        val envelope = OrderPushEnvelope.parse(data, now) ?: return
        try {
            val scope = readScope(context, now) ?: return
            if (!envelope.matches(scope.bindingId, scope.role) ||
                envelope.eventId in scope.seen
            ) return
            val notifications = OrderNotificationAlerts.manager(context)
            if (!notifications.areNotificationsEnabled()) return
            OrderNotificationAlerts.ensureChannel(notifications)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                notifications.getNotificationChannel(OrderNotificationAlerts.channelId)?.importance ==
                NotificationManager.IMPORTANCE_NONE
            ) return

            val tap = Tap(UUID.randomUUID().toString(), envelope)
            val recorded = (scope.taps + tap).takeLast(maxRecords)
            writeScope(context, scope.withSeen(envelope.eventId).copy(taps = recorded))
            val notification = OrderNotificationAlerts.buildAlert(
                context, tap.handle, envelope.expiryMillis - now,
            )
            notifications.notify(
                OrderNotificationAlerts.tagPrefix + envelope.eventId,
                OrderNotificationAlerts.notificationId,
                notification,
            )
            if (scope.taps.size == maxRecords) {
                notifications.cancel(
                    OrderNotificationAlerts.tagPrefix + scope.taps.first().envelope.eventId,
                    OrderNotificationAlerts.notificationId,
                )
            }
        } catch (_: IOException) {
            // An alert without a durable, scope-bound tap record must never be posted.
        } catch (_: SecurityException) {
            // Permission or OS restrictions can change between validation and post.
        }
    }

    fun tapHandle(context: Context, intent: Intent?): String? =
        OrderNotificationAlerts.tapHandle(context, intent)

    @Synchronized
    fun consumeTap(context: Context, handle: String): Map<String, String>? {
        if (!accepting || !isEnabled(context)) return null
        val scope = readScope(context, System.currentTimeMillis()) ?: return null
        val tap = scope.taps.firstOrNull { it.handle == handle && !it.consumed } ?: return null
        if (!tap.envelope.matches(scope.bindingId, scope.role)) return null
        writeScope(context, scope.copy(taps = scope.taps.map {
            if (it.handle == handle) it.copy(consumed = true) else it
        }))
        return tap.envelope.asData()
    }

    private fun Scope.withSeen(eventId: String): Scope =
        copy(seen = (seen + eventId).takeLast(maxSeen))

    private fun scopeFile(context: Context) =
        AtomicFile(File(context.noBackupFilesDir, fileName))

    private fun deleteScope(context: Context) {
        try {
            scopeFile(context).delete()
        } catch (_: SecurityException) {
            // This process still rejects further messages until the next confirmed bind.
        }
    }

    private fun discardScope(context: Context) {
        accepting = false
        deleteScope(context)
        OrderNotificationAlerts.cancelOrderAlerts(context)
    }

    private fun readScope(context: Context, now: Long): Scope? {
        try {
            return scopeFile(context).openRead().use { input ->
                if (input.available() > maxFileBytes) return null
                val root = JSONObject(input.bufferedReader(Charsets.UTF_8).readText())
                val binding = root.optString("binding_id")
                val role = root.optString("role")
                if (!OrderPushEnvelope.validId(binding) ||
                    (role != "owner" && role != "customer")
                ) return null
                val taps = root.optJSONArray("taps") ?: return null
                if (taps.length() > maxRecords) return null
                val history = root.optJSONArray("seen") ?: return null
                if (history.length() > maxSeen) return null
                val seen = (0 until history.length()).map(history::getString)
                    .filter(OrderPushEnvelope::validId)
                val records = buildList {
                    for (index in 0 until taps.length()) {
                        val item = taps.getJSONObject(index)
                        val handle = item.getString("handle")
                        if (!OrderPushEnvelope.validId(handle)) continue
                        val data = item.getJSONObject("data")
                        val envelope = OrderPushEnvelope.parse(
                            data.keys().asSequence().associateWith(data::getString),
                            now,
                        ) ?: continue
                        if (envelope.matches(binding, role)) {
                            add(Tap(handle, envelope, item.getBoolean("consumed")))
                        }
                    }
                }
                Scope(binding, role, records, seen)
            }
        } catch (error: FileNotFoundException) {
            if (scopeFile(context).baseFile.exists()) throw error
            return null
        } catch (_: JSONException) {
            return null
        }
    }

    private fun writeScope(context: Context, scope: Scope?) {
        val content = JSONObject()
        if (scope != null) {
            content.put("binding_id", scope.bindingId)
            content.put("role", scope.role)
            content.put("seen", JSONArray(scope.seen))
            val taps = JSONArray()
            for (tap in scope.taps) {
                taps.put(
                    JSONObject()
                        .put("handle", tap.handle)
                        .put("consumed", tap.consumed)
                        .put("data", JSONObject(tap.envelope.asData())),
                )
            }
            content.put("taps", taps)
        }
        val file = scopeFile(context)
        val data = content.toString().toByteArray(Charsets.UTF_8)
        val output = file.startWrite()
        try {
            output.write(data)
            file.finishWrite(output)
        } catch (error: IOException) {
            file.failWrite(output)
            throw error
        }
        if (!file.openRead().use { it.available() <= maxFileBytes && it.readBytes().contentEquals(data) }) {
            throw IOException("Notification scope update could not be verified.")
        }
    }
}
