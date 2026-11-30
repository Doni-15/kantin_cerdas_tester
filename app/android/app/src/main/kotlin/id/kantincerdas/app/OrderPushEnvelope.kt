package id.kantincerdas.app

import java.text.SimpleDateFormat
import java.util.Locale
import java.util.TimeZone

internal data class OrderPushEnvelope(
    val bindingId: String,
    val eventId: String,
    val eventType: String,
    val orderId: String,
    val recipientRole: String,
    val expiresAt: String,
    val expiryMillis: Long,
) {
    fun matches(binding: String, accountRole: String): Boolean =
        bindingId == binding &&
            (accountRole == "owner" || accountRole == "customer" && recipientRole == "customer")

    fun asData(): Map<String, String> = mapOf(
        "binding_id" to bindingId,
        "event_id" to eventId,
        "event_type" to eventType,
        "order_id" to orderId,
        "recipient_role" to recipientRole,
        "expires_at" to expiresAt,
    )

    companion object {
        private const val maxWindowMillis = 5 * 60 * 1000L
        private val fields = setOf(
            "binding_id", "event_id", "event_type", "order_id", "recipient_role", "expires_at",
        )
        private val uuidPattern = Regex("[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}")
        private val utcPattern = Regex(
            """(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2})(?:\.(\d{1,6}))?Z""",
        )
        private val rolesByEvent = mapOf(
            "order_created" to "owner",
            "order_cancelled" to "owner",
            "order_accepted" to "customer",
            "order_rejected" to "customer",
            "order_ready" to "customer",
            "order_failed_fulfill" to "customer",
            "order_not_picked_up" to "customer",
        )

        fun validId(value: String): Boolean = uuidPattern.matches(value)

        fun parse(data: Map<String, String>, now: Long): OrderPushEnvelope? {
            if (data.keys != fields) return null
            val binding = data["binding_id"]?.takeIf(::validId) ?: return null
            val event = data["event_id"]?.takeIf(::validId) ?: return null
            val order = data["order_id"]?.takeIf(::validId) ?: return null
            val eventType = data["event_type"] ?: return null
            val role = data["recipient_role"] ?: return null
            if (rolesByEvent[eventType] != role) return null
            val expires = data["expires_at"] ?: return null
            val match = utcPattern.matchEntire(expires) ?: return null
            val millis = match.groupValues[2].padEnd(3, '0').take(3)
            val expiry = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS", Locale.ROOT)
                .apply {
                    isLenient = false
                    timeZone = TimeZone.getTimeZone("UTC")
                }
                .let { format ->
                    try {
                        format.parse("${match.groupValues[1]}.$millis")?.time
                    } catch (_: java.text.ParseException) {
                        null
                    }
                } ?: return null
            if (expiry <= now || expiry - now > maxWindowMillis) return null
            return OrderPushEnvelope(binding, event, eventType, order, role, expires, expiry)
        }
    }
}
