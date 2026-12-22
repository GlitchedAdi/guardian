package io.github.empi69.guardian.background

import android.annotation.SuppressLint
import android.content.Context
import android.content.SharedPreferences
import android.provider.Settings

/**
 * What this phone remembers, per account: whether they turned this on, and
 * what they have already been told about. Never message or alert text.
 */
@SuppressLint("HardwareIds")
class BackgroundAlertsStore(context: Context) {
    private val prefs: SharedPreferences =
        context.applicationContext.getSharedPreferences("background_alerts", Context.MODE_PRIVATE)

    init {
        // A backup restored on a new phone must not turn this on there. The
        // id is only compared here; it never leaves the phone.
        val device = Settings.Secure.getString(context.contentResolver, Settings.Secure.ANDROID_ID)
        if (prefs.getString(DEVICE, null) != device) {
            prefs.edit().clear().putString(DEVICE, device).apply()
        }
    }

    fun isOn(uid: String) = prefs.getBoolean("on/$uid", false)

    /** Turning it on starts from now: nothing older is announced. */
    fun setOn(uid: String, on: Boolean) {
        val edit = prefs.edit()
        prefs.all.keys.filter { it.startsWith("markers/$uid/") }.forEach(edit::remove)
        edit.remove("baselined/$uid").putBoolean("on/$uid", on)
            .putLong("since/$uid", System.currentTimeMillis() * 1000).apply()
    }

    /** When it was turned on, by this phone's clock, in microseconds. */
    fun since(uid: String) = prefs.getLong("since/$uid", Long.MAX_VALUE)

    /**
     * The setup screen no longer opens by itself. Not the older "dismissed":
     * that only put a card away, before anything said what it meant.
     */
    fun isDismissed(uid: String) = prefs.getBoolean("declined/$uid", false)
    fun setDismissed(uid: String, value: Boolean) =
        prefs.edit().putBoolean("declined/$uid", value).apply()

    /** Whether the connections that existed at the start all have markers. */
    fun isBaselined(uid: String) = prefs.getBoolean("baselined/$uid", false)
    fun setBaselined(uid: String) = prefs.edit().putBoolean("baselined/$uid", true).apply()

    fun markers(uid: String, connectionId: String): Markers? =
        Markers.decode(prefs.getString("markers/$uid/$connectionId", null))

    fun setMarkers(uid: String, connectionId: String, markers: Markers) =
        prefs.edit().putString("markers/$uid/$connectionId", markers.encode()).apply()

    fun forget(uid: String, connectionId: String) =
        prefs.edit().remove("markers/$uid/$connectionId").apply()

    /** Settings the phone won't report back, which the person says are done. */
    fun isConfirmed(step: String) = prefs.getBoolean("confirmed/$step", false)
    fun confirm(step: String) = prefs.edit().putBoolean("confirmed/$step", true).apply()

    /**
     * This phone has said that [step] is allowed, so it can be believed when
     * it later says it isn't: what the person said no longer counts.
     */
    fun isReported(step: String) = prefs.getBoolean("reported/$step", false)
    fun setReported(step: String) {
        if (!isReported(step)) prefs.edit().putBoolean("reported/$step", true).apply()
    }

    /** FCM delivers in this build, so this must not as well. */
    var pushDelivers: Boolean
        get() = prefs.getBoolean(PUSH, false)
        set(value) = prefs.edit().putBoolean(PUSH, value).apply()

    private companion object {
        const val DEVICE = "device"
        const val PUSH = "push"
    }
}
