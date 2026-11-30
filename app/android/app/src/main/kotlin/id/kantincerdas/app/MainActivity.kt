package id.kantincerdas.app

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private val notifications by lazy { OrderNotificationChannel(applicationContext) }

    override fun onCreate(savedInstanceState: Bundle?) {
        notifications.captureInitialTap(intent)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        InstallationIdentityChannel.attach(applicationContext, messenger)
        notifications.attach(messenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        notifications.detach()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        notifications.onNewIntent(intent)
    }

    override fun onResume() {
        super.onResume()
        OrderNotifications.foreground = true
    }

    override fun onPause() {
        OrderNotifications.foreground = false
        super.onPause()
    }
}
