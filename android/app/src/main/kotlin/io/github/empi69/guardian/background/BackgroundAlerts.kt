package io.github.empi69.guardian.background

import android.annotation.SuppressLint
import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import com.google.firebase.auth.FirebaseAuth
import io.github.empi69.guardian.BuildConfig
import io.github.empi69.guardian.MainActivity
import io.github.empi69.guardian.R

/**
 * Alerts and messages while Guardian is closed: when the service may run, and
 * how each notice is shown. Main thread only.
 */
object BackgroundAlerts {
    /** The id functions/notify.js sends to. */
    const val ALERTS_CHANNEL = "guardian_alerts"

    /**
     * The same alert while the overlay shows it: the sound, without a banner
     * covering it. The phone plays it, because an app in the background may
     * be silenced.
     */
    private const val OVERLAY_CHANNEL = "guardian_alerts_overlay"
    private const val MESSAGES_CHANNEL = "guardian_messages_2"
    private const val PHOTOS_CHANNEL = "guardian_photos"

    /** Replaced: a channel can't be made more important later. */
    private const val OLD_MESSAGES_CHANNEL = "guardian_messages"
    const val SERVICE_CHANNEL = "guardian_service"

    /** Every notice uses id 0 and its own tag, as FCM does. */
    private const val NOTICE_ID = 0
    private const val EXTRA_CONNECTION = "guardian.connection"

    const val EXTRA_OPEN = "guardian.open"
    const val EXTRA_UID = "guardian.uid"

    /** For [openIntent]: where an alert is sent from. Nothing is sent yet. */
    const val SEND_ALERT = "send-alert"

    /** Guardian's own screens are in front. */
    var inApp = false
        private set

    private var watching = false
    private var lastUid: String? = null

    fun log(what: String, error: Throwable? = null) {
        if (BuildConfig.DEBUG) Log.d("BackgroundAlerts", what, error)
    }

    // ── When it runs ─────────────────────────────────────────────────────────

    fun currentUid(): String? = FirebaseAuth.getInstance().currentUser?.uid

    fun shouldRun(context: Context): Boolean {
        val uid = currentUid() ?: return false
        val store = BackgroundAlertsStore(context)
        return store.isOn(uid) && !store.pushDelivers
    }

    /** Starts, checks or stops the service, whichever is right now. */
    fun sync(context: Context) {
        watchAccount(context)
        val intent = Intent(context, BackgroundAlertsService::class.java)
        if (!shouldRun(context)) {
            context.stopService(intent)
            return
        }
        // Already running: starting it again could be refused from here.
        BackgroundAlertsService.running?.let { return it.check() }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(intent)
            else context.startService(intent)
        } catch (error: IllegalStateException) {
            // Not allowed from the background right now. Opening Guardian, a
            // restart or the next check starts it.
            log("Couldn't start", error)
        }
    }

    /** Nothing of one account may reach the next. */
    fun watchAccount(context: Context) {
        if (watching) return
        watching = true
        val app = context.applicationContext
        lastUid = currentUid()
        AlertCenter.onAnswer = { alert, answer ->
            when (answer) {
                Answer.CONFIRMED -> cancel(app, NoticeLogic.alertTag(alert.id))
                else -> postAlert(app, alert, quiet = true)
            }
        }
        FirebaseAuth.getInstance().addAuthStateListener { auth ->
            val uid = auth.currentUser?.uid
            if (uid == lastUid) return@addAuthStateListener
            lastUid = uid
            clearAll(app)
            offerShortcut(app)
            sync(app)
        }
        offerShortcut(app)
    }

    /** "Send an alert" when Guardian's icon is held down, while signed in. */
    private fun offerShortcut(context: Context) {
        val uid = lastUid
        try {
            if (uid == null) return ShortcutManagerCompat.removeAllDynamicShortcuts(context)
            ShortcutManagerCompat.setDynamicShortcuts(
                context,
                listOf(
                    ShortcutInfoCompat.Builder(context, SEND_ALERT)
                        .setShortLabel("Send an alert")
                        .setIcon(IconCompat.createWithResource(context, R.drawable.ic_shortcut_alert))
                        .setIntent(openIntent(context, uid, SEND_ALERT))
                        .build(),
                ),
            )
        } catch (error: RuntimeException) {
            log("No shortcut", error)
        }
    }

    fun clearAll(context: Context) {
        TestNotice.clear(context)
        AlertOverlay.hide()
        AlertCenter.clear()
        // The service's own notification goes when the service does.
        for (n in manager(context).activeNotifications) {
            if (n.tag != null) manager(context).cancel(n.tag, n.id)
        }
    }

    fun onAppVisible(context: Context, visible: Boolean) {
        inApp = visible
        // The alert is on Guardian's own screen now.
        if (visible) {
            AlertOverlay.hide()
            AlertActivity.close()
        }
        TestNotice.onAppVisible(context, visible)
        BackgroundAlertsService.running?.onAppVisible()
        sync(context)
    }

    // ── What is shown ────────────────────────────────────────────────────────

    private fun manager(context: Context) =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    fun createChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        manager(context).createNotificationChannels(
            listOf(
                // Alerts must be able to appear on top of other apps.
                NotificationChannel(ALERTS_CHANNEL, "Alerts", NotificationManager.IMPORTANCE_HIGH),
                NotificationChannel(
                    OVERLAY_CHANNEL, "Alerts on top of other apps: sound", NotificationManager.IMPORTANCE_DEFAULT,
                ),
                NotificationChannel(MESSAGES_CHANNEL, "Messages", NotificationManager.IMPORTANCE_HIGH),
                NotificationChannel(PHOTOS_CHANNEL, "Photo requests", NotificationManager.IMPORTANCE_DEFAULT),
                NotificationChannel(
                    SERVICE_CHANNEL, "Alerts while closed: status", NotificationManager.IMPORTANCE_LOW,
                ).apply { setShowBadge(false) },
            ),
        )
        manager(context).deleteNotificationChannel(OLD_MESSAGES_CHANNEL)
    }

    /** Notifications are allowed, and alerts among them. */
    fun canNotify(context: Context): Boolean {
        if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return true
        val channel = manager(context).getNotificationChannel(ALERTS_CHANNEL)
        return channel == null || channel.importance != NotificationManager.IMPORTANCE_NONE
    }

    fun canOverlay(context: Context) = Settings.canDrawOverlays(context)

    fun canFillLockScreen(context: Context) =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE ||
            manager(context).canUseFullScreenIntent()

    /** Guardian, at the right place. [target] is alert, conversation:id, photo:id or [SEND_ALERT]. */
    fun openIntent(context: Context, uid: String, target: String): Intent =
        Intent(context, MainActivity::class.java)
            .setAction("guardian.open.$target")
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra(EXTRA_OPEN, target)
            .putExtra(EXTRA_UID, uid)

    fun openPending(context: Context, uid: String, target: String): PendingIntent =
        PendingIntent.getActivity(context, 0, openIntent(context, uid, target), PENDING)

    private const val PENDING = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

    private fun builder(context: Context, channel: String, connectionId: String?) =
        NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_stat_guardian)
            .setColor(0xFF88D0FF.toInt())
            .setAutoCancel(true)
            .addExtras(Bundle().apply { putString(EXTRA_CONNECTION, connectionId) })

    @SuppressLint("MissingPermission") // Checked by canNotify.
    private fun post(context: Context, tag: String, notification: Notification) {
        if (canNotify(context)) manager(context).notify(tag, NOTICE_ID, notification)
    }

    /** [last]: of several missed alerts, only the newest takes over the screen. */
    fun show(context: Context, uid: String, connection: Connection, notice: Notice, last: Boolean = true) {
        val quiet = notice.loudness == Loudness.QUIET
        when (notice.kind) {
            NoticeKind.ALERT -> {
                val item = notice.alert ?: return
                val alert = UrgentAlert(uid, connection.id, item.id, connection.name, item.message, item.at, item.hasLocation)
                when {
                    quiet -> postAlert(context, alert, quiet = true)
                    last -> present(context, alert)
                    else -> {
                        AlertCenter.add(alert)
                        postAlert(context, alert, quiet = true)
                    }
                }
            }
            // Who wrote, never what: this shows on a locked screen.
            NoticeKind.MESSAGE -> post(
                context, notice.tag,
                builder(context, MESSAGES_CHANNEL, connection.id)
                    .setContentTitle(
                        if (connection.isTest) TestNotice.MESSAGE_TITLE
                        else "New message from ${lowerYour(connection.name)}",
                    )
                    .setContentText(if (connection.isTest) TestNotice.MESSAGE_TEXT else null)
                    .setCategory(NotificationCompat.CATEGORY_MESSAGE)
                    .setPriority(NotificationCompat.PRIORITY_HIGH)
                    .setContentIntent(openPending(
                            context, uid, if (connection.isTest) TestNotice.TARGET else "conversation:${connection.id}",
                        ))
                    .setSilent(quiet)
                    .build(),
            )
            NoticeKind.PHOTO -> post(
                context, notice.tag,
                builder(context, PHOTOS_CHANNEL, connection.id)
                    .setContentTitle("${connection.name} asked for a photo")
                    .setContentText("You choose whether to take and send one.")
                    .setContentIntent(openPending(context, uid, "photo:${connection.id}"))
                    .setSilent(quiet)
                    .build(),
            )
        }
    }

    private fun lowerYour(name: String) = when (name) {
        "Your guardian", "Someone you protect" -> name.replaceFirstChar(Char::lowercase)
        else -> name
    }

    /** In front of whatever is open, or over the lock screen. */
    private fun present(context: Context, alert: UrgentAlert) {
        AlertCenter.add(alert)
        vibrate(context)
        val locked = context.getSystemService(KeyguardManager::class.java).isKeyguardLocked ||
            !context.getSystemService(PowerManager::class.java).isInteractive
        // Where it stays hidden, the notification has to come forward instead.
        val onHidden = {
            if (AlertCenter.alerts.any { it.id == alert.id } && AlertCenter.answer(alert.id) == Answer.NONE) {
                postAlert(context, alert, quiet = false)
            }
        }
        if (!locked && canOverlay(context) && AlertOverlay.show(context, onHidden)) {
            // The notification makes the sound, and is what stays if they
            // close the overlay.
            postAlert(context, alert, quiet = false, onOverlay = true)
            return
        }
        postAlert(context, alert, quiet = false)
        if (locked && !canFillLockScreen(context) && canOverlay(context)) {
            try {
                context.startActivity(AlertActivity.intent(context))
            } catch (error: RuntimeException) {
                log("Couldn't show over the lock screen", error)
            }
        }
    }

    private fun postAlert(context: Context, alert: UrgentAlert, quiet: Boolean, onOverlay: Boolean = false) {
        val answer = AlertCenter.answer(alert.id)
        val text = when (answer) {
            Answer.FAILED -> "Couldn't tell them you've seen it. Open Guardian to try again."
            Answer.UNCONFIRMED -> "Not confirmed yet that you've seen it. ${alert.message}"
            else -> alert.message
        }
        val builder = builder(context, if (onOverlay) OVERLAY_CHANNEL else ALERTS_CHANNEL, alert.connectionId)
            .setContentTitle(if (alert.isTest) alert.name else "Alert from ${lowerYour(alert.name)}")
            .setContentText(text)
            .setSubText(if (alert.hasLocation) "Location included" else null)
            .setStyle(
                NotificationCompat.BigTextStyle()
                    .bigText(if (alert.hasLocation) "$text\n$LOCATION_INCLUDED" else text),
            )
            .setWhen(alert.at / 1000)
            .setShowWhen(true)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setAutoCancel(false) // It goes once it's answered.
            .setSilent(quiet)
            .setContentIntent(openPending(context, alert.uid, alert.target))
        if (answer == Answer.NONE || answer == Answer.FAILED) {
            builder.addAction(
                NotificationCompat.Action.Builder(
                    0, "I've seen it",
                    PendingIntent.getBroadcast(
                        context, alert.id.hashCode(),
                        BackgroundAlertsReceiver.acknowledge(context, alert), PENDING,
                    ),
                ).setAuthenticationRequired(true).build(),
            )
        }
        if (!quiet && !onOverlay) {
            builder.setFullScreenIntent(
                PendingIntent.getActivity(context, 1, AlertActivity.intent(context), PENDING), true,
            )
        }
        post(context, NoticeLogic.alertTag(alert.id), builder.build())
    }

    /** Tags of what is on the phone now. */
    fun showing(context: Context): Set<String> =
        manager(context).activeNotifications.mapNotNullTo(mutableSetOf()) { it.tag }

    fun cancel(context: Context, tag: String) = manager(context).cancel(tag, NOTICE_ID)

    /** Takes back what no longer needs the person; [open] stays. */
    fun cancelAllBut(context: Context, connectionId: String, open: Set<String>) {
        for (n in manager(context).activeNotifications) {
            if (n.tag == null || n.tag in open) continue
            if (n.notification.extras.getString(EXTRA_CONNECTION) == connectionId) {
                manager(context).cancel(n.tag, n.id)
            }
        }
    }

    /** Longer than a notification's own. Follows the ringer and Do not disturb. */
    @Suppress("DEPRECATION")
    private fun vibrate(context: Context) {
        if (!canNotify(context)) return
        val vibrator = context.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        val pattern = longArrayOf(0, 400, 200, 400, 200, 400)
        val usage = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION_EVENT).build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(VibrationEffect.createWaveform(pattern, -1), usage)
        } else {
            vibrator.vibrate(pattern, -1, usage)
        }
    }
}
