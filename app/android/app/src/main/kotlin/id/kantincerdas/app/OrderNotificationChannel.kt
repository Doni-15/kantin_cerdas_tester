package id.kantincerdas.app

import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.IOException
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicReference

internal class OrderNotificationChannel(private val context: Context) : EventChannel.StreamHandler {
    private val pendingTap = AtomicReference<String?>()
    private val main = Handler(Looper.getMainLooper())
    private var events: EventChannel.EventSink? = null
    private var methods: MethodChannel? = null
    private var taps: EventChannel? = null
    private var tapWorker = Executors.newSingleThreadExecutor()
    private var tapInProgress = false

    fun attach(messenger: BinaryMessenger) {
        if (tapWorker.isShutdown) tapWorker = Executors.newSingleThreadExecutor()
        methods = MethodChannel(
            messenger,
            "id.kantincerdas.app/order_notifications",
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "bind" -> {
                            val binding = call.argument<String>("binding_id")
                            val role = call.argument<String>("role")
                            result.success(
                                binding != null && role != null &&
                                    OrderNotifications.bind(context, binding, role),
                            )
                        }
                        "clear" -> {
                            val expected = call.arguments
                            if (expected == null ||
                                expected is String && OrderPushEnvelope.validId(expected)
                            ) {
                                result.success(OrderNotifications.clear(context, expected as String?))
                            } else {
                                result.success(false)
                            }
                        }
                        "getInitialTap" -> result.success(
                            pendingTap.getAndSet(null)?.let(::consume),
                        )
                        "claimForeground" -> {
                            val entries = (call.arguments as? Map<*, *>)?.entries
                            val data = entries?.mapNotNull {
                                val key = it.key as? String ?: return@mapNotNull null
                                val value = it.value as? String ?: return@mapNotNull null
                                key to value
                            }?.toMap()
                            result.success(
                                entries != null && data != null &&
                                    data.size == entries.size &&
                                    OrderNotifications.claimForeground(context, data),
                            )
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: IOException) {
                    result.error("NOTIFICATION_SCOPE_UNAVAILABLE", null, null)
                } catch (_: SecurityException) {
                    result.error("NOTIFICATION_SCOPE_UNAVAILABLE", null, null)
                }
            }
        }
        taps = EventChannel(messenger, "id.kantincerdas.app/order_notification_taps")
            .also { it.setStreamHandler(this) }
    }

    fun captureInitialTap(intent: Intent?) {
        pendingTap.set(OrderNotifications.tapHandle(context, intent))
    }

    fun onNewIntent(intent: Intent) {
        val handle = OrderNotifications.tapHandle(context, intent) ?: return
        val sink = events
        if (sink == null || tapWorker.isShutdown) {
            pendingTap.set(handle)
            return
        }
        if (tapInProgress) return
        tapInProgress = true
        tapWorker.execute {
            val payload = consume(handle)
            main.post {
                tapInProgress = false
                if (payload != null && events === sink) sink.success(payload)
            }
        }
    }

    private fun consume(handle: String): Map<String, String>? = try {
        OrderNotifications.consumeTap(context, handle)
    } catch (_: IOException) {
        null
    } catch (_: SecurityException) {
        null
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        events = sink
    }

    override fun onCancel(arguments: Any?) {
        events = null
    }

    fun detach() {
        events = null
        methods?.setMethodCallHandler(null)
        taps?.setStreamHandler(null)
        methods = null
        taps = null
        tapWorker.shutdownNow()
        tapInProgress = false
    }
}
