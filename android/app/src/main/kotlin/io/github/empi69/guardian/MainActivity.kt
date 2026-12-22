package io.github.empi69.guardian

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.github.empi69.guardian.background.BackgroundAlerts
import io.github.empi69.guardian.background.BackgroundAlertsChannel

class MainActivity : FlutterActivity() {
    private var backgroundAlerts: BackgroundAlertsChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        BackgroundAlerts.createChannels(this)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        backgroundAlerts = BackgroundAlertsChannel(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        backgroundAlerts?.close()
        backgroundAlerts = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onResume() {
        super.onResume()
        BackgroundAlerts.onAppVisible(this, true)
    }

    override fun onPause() {
        BackgroundAlerts.onAppVisible(this, false)
        super.onPause()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        backgroundAlerts?.onNewIntent(intent)
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        backgroundAlerts?.onPermissionResult(code)
    }
}
