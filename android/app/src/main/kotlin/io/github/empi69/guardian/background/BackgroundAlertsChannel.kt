package io.github.empi69.guardian.background

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.AppOpsManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.os.Process
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** The Dart side of this: lib/features/background_alerts. */
class BackgroundAlertsChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "io.github.empi69.guardian/background_alerts")
    private val store = BackgroundAlertsStore(activity)
    private var asking: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler(this)
    }

    fun close() = channel.setMethodCallHandler(null)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val uid = BackgroundAlerts.currentUid()
        when (call.method) {
            "status" -> {
                store.pushDelivers = call.argument<Boolean>("push") == true
                // Also lets the service notice that the plugin restarted.
                BackgroundAlerts.sync(activity)
                result.success(status(uid))
            }
            "turnOn", "turnOff" -> {
                if (uid == null) return result.success(status(null))
                val on = call.method == "turnOn"
                if (store.isOn(uid) != on) store.setOn(uid, on)
                // Whoever turns it off has decided: home doesn't ask again.
                store.setDismissed(uid, !on)
                BackgroundAlerts.sync(activity)
                result.success(status(uid))
            }
            "dismiss" -> {
                if (uid != null) store.setDismissed(uid, true)
                result.success(null)
            }
            "request" -> request(call.arguments as? String, result)
            "test" -> result.success(uid != null && TestNotice.arm(activity, uid))
            "testShown" -> result.success(TestNotice.delivered)
            "cancelTest" -> {
                TestNotice.clear(activity)
                result.success(null)
            }
            "confirm" -> {
                (call.arguments as? String)?.let(store::confirm)
                result.success(null)
            }
            "takeOpen" -> result.success(takeOpen(uid))
            else -> result.notImplemented()
        }
    }

    private fun status(uid: String?): Map<String, Any> = mapOf(
        "on" to (uid != null && store.isOn(uid)),
        "dismissed" to (uid == null || store.isDismissed(uid)),
        "steps" to buildList {
            add(NOTIFICATIONS)
            add(OVERLAY)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) add(LOCK_SCREEN)
            add(BATTERY)
            if (isXiaomi()) {
                add(AUTOSTART)
                add(POPUPS)
            }
        },
        "missing" to buildList {
            if (!BackgroundAlerts.canNotify(activity)) add(NOTIFICATIONS)
            if (!BackgroundAlerts.canOverlay(activity)) add(OVERLAY)
            if (!BackgroundAlerts.canFillLockScreen(activity)) add(LOCK_SCREEN)
            if (!ignoresBatteryLimits()) add(BATTERY)
            if (isXiaomi()) {
                if (!isDone(AUTOSTART, xiaomiAllows(OP_AUTOSTART))) add(AUTOSTART)
                if (!isDone(POPUPS, xiaomiAllows(OP_POPUPS) && xiaomiAllows(OP_LOCK_SCREEN))) add(POPUPS)
            }
        },
    )

    private fun isDone(step: String, allowed: Boolean): Boolean {
        if (allowed) store.setReported(step)
        return allowed || (store.isConfirmed(step) && !store.isReported(step))
    }

    // ── Permissions ──────────────────────────────────────────────────────────

    @SuppressLint("BatteryLife") // Hearing an alert at any time is what this is for.
    private fun request(step: String?, result: MethodChannel.Result) {
        val app = Uri.parse("package:${activity.packageName}")
        val opened = when (step) {
            NOTIFICATIONS -> return requestNotifications(result)
            OVERLAY -> open(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, app))
            LOCK_SCREEN -> Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE &&
                open(Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, app))
            BATTERY -> open(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, app)) ||
                open(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
            AUTOSTART -> open(
                Intent().setComponent(
                    ComponentName(
                        XIAOMI_SECURITY, "com.miui.permcenter.autostart.AutoStartManagementActivity",
                    ),
                ),
            )
            POPUPS -> open(
                Intent("miui.intent.action.APP_PERM_EDITOR")
                    .setClassName(XIAOMI_SECURITY, "com.miui.permcenter.permissions.PermissionsEditorActivity")
                    .putExtra("extra_pkgname", activity.packageName),
            )
            else -> return result.notImplemented()
        }
        result.success(opened || open(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, app)))
    }

    private fun open(intent: Intent) = try {
        activity.startActivity(intent)
        true
    } catch (error: RuntimeException) { // Not on this phone, or not for us.
        BackgroundAlerts.log("No such settings page", error)
        false
    }

    private fun requestNotifications(result: MethodChannel.Result) {
        val permission = Manifest.permission.POST_NOTIFICATIONS
        val canAsk = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            activity.checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED &&
            // After two refusals the system no longer asks.
            (!store.isConfirmed(ASKED) || activity.shouldShowRequestPermissionRationale(permission))
        if (!canAsk || asking != null) {
            return result.success(openNotificationSettings())
        }
        store.confirm(ASKED)
        asking = result
        activity.requestPermissions(arrayOf(permission), ASK_CODE)
    }

    private fun openNotificationSettings(): Boolean = open(
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${activity.packageName}"))
        },
    )

    fun onPermissionResult(code: Int) {
        if (code != ASK_CODE) return
        asking?.success(true)
        asking = null
    }

    private fun ignoresBatteryLimits() = activity.getSystemService(PowerManager::class.java)
        .isIgnoringBatteryOptimizations(activity.packageName)

    private fun isXiaomi() = listOf(Build.MANUFACTURER, Build.BRAND)
        .any { it.lowercase() in setOf("xiaomi", "redmi", "poco") }

    /**
     * Xiaomi keeps these behind its own app-op numbers, with no public API.
     * False when the phone won't say; the person can then say it's done.
     */
    private fun xiaomiAllows(op: Int): Boolean = try {
        val ops = activity.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        AppOpsManager::class.java
            .getMethod("checkOpNoThrow", Int::class.java, Int::class.java, String::class.java)
            .invoke(ops, op, Process.myUid(), activity.packageName) == AppOpsManager.MODE_ALLOWED
    } catch (_: ReflectiveOperationException) {
        false
    } catch (_: RuntimeException) {
        false
    }

    // ── Opening at the right place ───────────────────────────────────────────

    /** Guardian was already open when a notification was tapped. */
    fun onNewIntent(intent: Intent) {
        activity.intent = intent
        if (intent.hasExtra(BackgroundAlerts.EXTRA_OPEN)) channel.invokeMethod("open", null)
    }

    /** What was tapped, once, and only for the account it was for. */
    private fun takeOpen(uid: String?): String? {
        val intent = activity.intent ?: return null
        val target = intent.getStringExtra(BackgroundAlerts.EXTRA_OPEN) ?: return null
        val forUid = intent.getStringExtra(BackgroundAlerts.EXTRA_UID)
        intent.removeExtra(BackgroundAlerts.EXTRA_OPEN)
        val old = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        return target.takeIf { !old && uid != null && forUid == uid }
    }

    private companion object {
        const val NOTIFICATIONS = "notifications"
        const val OVERLAY = "overlay"
        const val LOCK_SCREEN = "lockScreen"
        const val BATTERY = "battery"
        const val AUTOSTART = "autostart"
        const val POPUPS = "popups"

        const val ASKED = "asked-notifications"
        const val ASK_CODE = 7301

        const val XIAOMI_SECURITY = "com.miui.securitycenter"
        const val OP_AUTOSTART = 10008
        const val OP_LOCK_SCREEN = 10020
        const val OP_POPUPS = 10021
    }
}
