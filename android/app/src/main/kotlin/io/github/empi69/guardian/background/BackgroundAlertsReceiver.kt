package io.github.empi69.guardian.background

import android.app.AlarmManager
import android.app.KeyguardManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.SystemClock

/**
 * Starts the service again after a restart, an update or the phone stopping
 * it, and answers "I've seen it" from a notification.
 */
class BackgroundAlertsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        BackgroundAlerts.sync(context)
        if (intent.action != ACKNOWLEDGE) return
        val alert = UrgentAlert(
            uid = intent.getStringExtra("uid") ?: return,
            connectionId = intent.getStringExtra("connection") ?: return,
            id = intent.getStringExtra("alert") ?: return,
            name = intent.getStringExtra("name").orEmpty(),
            message = intent.getStringExtra("message").orEmpty(),
            at = intent.getLongExtra("at", 0),
            hasLocation = intent.getBooleanExtra("hasLocation", false),
        )
        // Before Android 12 the notification can't ask for an unlock first, and
        // a touch in a pocket must never tell the sender it was seen.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S &&
            context.getSystemService(KeyguardManager::class.java).isKeyguardLocked
        ) return
        AlertCenter.acknowledge(alert)
    }

    companion object {
        private const val ACKNOWLEDGE = "guardian.acknowledge"
        private const val CHECK = "guardian.check"

        fun acknowledge(context: Context, alert: UrgentAlert): Intent =
            Intent(context, BackgroundAlertsReceiver::class.java)
                .setAction(ACKNOWLEDGE)
                .putExtra("uid", alert.uid)
                .putExtra("connection", alert.connectionId)
                .putExtra("alert", alert.id)
                .putExtra("name", alert.name)
                .putExtra("message", alert.message)
                .putExtra("at", alert.at)
                .putExtra("hasLocation", alert.hasLocation)

        private fun check(context: Context) = PendingIntent.getBroadcast(
            context, 0,
            Intent(context, BackgroundAlertsReceiver::class.java).setAction(CHECK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        /** Now and then, in case the phone stopped the service. */
        fun scheduleChecks(context: Context) {
            context.getSystemService(AlarmManager::class.java).setInexactRepeating(
                AlarmManager.ELAPSED_REALTIME_WAKEUP,
                SystemClock.elapsedRealtime() + AlarmManager.INTERVAL_FIFTEEN_MINUTES,
                AlarmManager.INTERVAL_FIFTEEN_MINUTES,
                check(context),
            )
        }

        fun cancelChecks(context: Context) =
            context.getSystemService(AlarmManager::class.java).cancel(check(context))
    }
}
