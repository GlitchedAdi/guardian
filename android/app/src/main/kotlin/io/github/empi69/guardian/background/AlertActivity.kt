package io.github.empi69.guardian.background

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import java.lang.ref.WeakReference

/** [AlertView] over the lock screen, turning the screen on. */
class AlertActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Started again from an old task: nothing to show.
        if (AlertCenter.alerts.isEmpty() || BackgroundAlerts.inApp) return finish()
        current = WeakReference(this)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
            )
        }
        setContentView(AlertView(this, opaque = true, onOpen = ::open, onSeen = ::seen, onClose = ::finish))
    }

    /** Guardian itself stays behind the lock. */
    private fun open(alert: UrgentAlert) = unlocked {
        startActivity(BackgroundAlerts.openIntent(this, alert.uid, alert.target))
        finish()
    }

    /** Can't be undone, so never from a pocket or by someone else. */
    private fun seen(alert: UrgentAlert) {
        // Before Android 8 there is no asking first: Guardian opens behind the
        // lock, with the same button.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O && isLocked()) return open(alert)
        unlocked { AlertCenter.acknowledge(alert) }
    }

    private fun isLocked() = getSystemService(KeyguardManager::class.java).isKeyguardLocked

    private fun unlocked(then: () -> Unit) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || !isLocked()) return then()
        getSystemService(KeyguardManager::class.java).requestDismissKeyguard(
            this,
            object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissSucceeded() = then()
            },
        )
    }

    override fun onDestroy() {
        if (current?.get() === this) current = null
        super.onDestroy()
    }

    companion object {
        private var current: WeakReference<AlertActivity>? = null

        fun close() {
            current?.get()?.finish()
        }

        fun intent(context: Context): Intent = Intent(context, AlertActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION)
    }
}
