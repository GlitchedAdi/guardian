package io.github.empi69.guardian.background

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock

/**
 * A sample alert and a sample message, shown the way real ones are, a few
 * seconds after the person leaves Guardian. Nothing is sent or stored, and
 * both say that they are a test. Main thread only.
 */
object TestNotice {
    /** Not a Firestore id anyone can have: those have no spaces. */
    const val CONNECTION = "a test"
    const val TARGET = "test"
    const val MESSAGE_TITLE = "Test message"
    const val MESSAGE_TEXT = "Messages arrive like this."

    private const val ALERT_AFTER_MS = 4_000L
    private const val MESSAGE_AFTER_MS = 6_000L
    /** Later than this they have forgotten that they asked for it. */
    private const val EXPIRES_MS = 5 * 60_000L

    private val main = Handler(Looper.getMainLooper())
    private var uid: String? = null
    private var armedAt = 0L
    private var shown = false

    /** Both came since [arm]; stays true after they return. */
    var delivered = false
        private set

    /** Waits for them to leave. False when nothing could be shown. */
    fun arm(context: Context, uid: String): Boolean {
        if (!BackgroundAlerts.canNotify(context) || !BackgroundAlerts.shouldRun(context)) return false
        clear(context)
        this.uid = uid
        delivered = false
        armedAt = SystemClock.elapsedRealtime()
        return true
    }

    fun onAppVisible(context: Context, visible: Boolean) {
        val app = context.applicationContext
        if (visible) {
            // Back before it came: it waits until they leave again.
            main.removeCallbacksAndMessages(null)
            if (delivered) clear(app) else if (shown) remove(app)
            return
        }
        val me = uid ?: return
        if (delivered || SystemClock.elapsedRealtime() - armedAt > EXPIRES_MS) return
        // The screen may go off in between.
        app.getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "guardian:test")
            .acquire(MESSAGE_AFTER_MS + 2_000)
        main.removeCallbacksAndMessages(null)
        main.postDelayed({ show(app, me, NoticeKind.ALERT) }, ALERT_AFTER_MS)
        main.postDelayed({ show(app, me, NoticeKind.MESSAGE) }, MESSAGE_AFTER_MS)
    }

    private fun show(context: Context, me: String, kind: NoticeKind) {
        if (BackgroundAlerts.inApp || BackgroundAlerts.currentUid() != me) return
        shown = true
        if (kind == NoticeKind.MESSAGE) delivered = true
        BackgroundAlerts.show(
            context, me, Connection(CONNECTION, "Test alert", protectsMe = false),
            when (kind) {
                NoticeKind.ALERT -> Notice(
                    kind, NoticeLogic.alertTag(CONNECTION), Loudness.URGENT,
                    AlertItem(
                        id = CONNECTION, senderUid = "", acknowledged = false,
                        message = "Alerts appear like this when Guardian is closed. Nobody sent this one.",
                        at = System.currentTimeMillis() * 1000,
                    ),
                )
                else -> Notice(kind, NoticeLogic.messageTag(CONNECTION), Loudness.NORMAL)
            },
        )
    }

    /** Also when the account changes. */
    fun clear(context: Context) {
        main.removeCallbacksAndMessages(null)
        uid = null
        remove(context)
    }

    private fun remove(context: Context) {
        shown = false
        AlertCenter.remove(CONNECTION)
        BackgroundAlerts.cancel(context, NoticeLogic.alertTag(CONNECTION))
        BackgroundAlerts.cancel(context, NoticeLogic.messageTag(CONNECTION))
    }
}
