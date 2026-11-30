package id.kantincerdas.app

import android.content.Intent
import com.google.firebase.messaging.RemoteMessage
import io.flutter.plugins.firebase.messaging.FlutterFirebaseMessagingService

class KcFirebaseMessagingService : FlutterFirebaseMessagingService() {
    override fun handleIntent(intent: Intent) {
        if (!OrderNotifications.isEnabled(this)) return
        // FlutterFire 17.1.0 uses Firebase Messaging 26.0.2. Reject the OS auto-display
        // envelope here, before FirebaseMessagingService handles the message.
        if (intent.extras?.keySet()?.any {
                it.startsWith("gcm.n.") || it.startsWith("gcm.notification.")
            } == true
        ) return
        super.handleIntent(intent)
    }

    override fun onMessageReceived(message: RemoteMessage) {
        if (message.notification != null) return
        OrderNotifications.displayInBackground(applicationContext, message.data)
    }
}
