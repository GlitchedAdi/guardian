package io.github.empi69.guardian.background

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.PixelFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.WindowManager

/** [AlertView] in a window on top of whatever app is open. */
@SuppressLint("StaticFieldLeak") // Application context; removed when hidden.
object AlertOverlay {
    private const val OPENING_MS = 2_500L
    private const val APPEARING_MS = 1_000L

    private val main = Handler(Looper.getMainLooper())
    private var view: AlertView? = null

    /**
     * False when the phone refuses it. Some screens, such as the phone's
     * settings and banking apps, hide every overlay without saying so: then
     * it never gets the focus, and [onHidden] is called.
     */
    fun show(context: Context, onHidden: () -> Unit): Boolean {
        if (!add(context)) return false
        main.postDelayed({ if (view?.hasWindowFocus() == false) onHidden() }, APPEARING_MS)
        return true
    }

    private fun add(context: Context): Boolean {
        if (view != null) return true
        val app = context.applicationContext
        val overlay = AlertView(
            app, opaque = false,
            onOpen = { open(app, it) }, onSeen = AlertCenter::acknowledge, onClose = ::hide,
        )
        return try {
            windowManager(app).addView(overlay, params())
            view = overlay
            true
        } catch (error: RuntimeException) {
            BackgroundAlerts.log("No overlay", error)
            false
        }
    }

    fun hide() {
        val shown = view ?: return
        view = null
        try {
            windowManager(shown.context).removeView(shown)
        } catch (error: IllegalArgumentException) {
            BackgroundAlerts.log("Overlay was already gone", error)
        }
    }

    private fun open(context: Context, alert: UrgentAlert) {
        try {
            context.startActivity(BackgroundAlerts.openIntent(context, alert.uid, alert.target))
        } catch (error: RuntimeException) {
            BackgroundAlerts.log("Couldn't open", error)
        }
        // Guardian coming to the front hides this. Some phones silently block
        // that, so say so instead of leaving a button that does nothing.
        main.postDelayed({ if (!BackgroundAlerts.inApp) view?.showOpenProblem() }, OPENING_MS)
    }

    private fun windowManager(context: Context) =
        context.getSystemService(Context.WINDOW_SERVICE) as WindowManager

    @Suppress("DEPRECATION")
    private fun params() = WindowManager.LayoutParams(
        WindowManager.LayoutParams.MATCH_PARENT,
        WindowManager.LayoutParams.MATCH_PARENT,
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        else WindowManager.LayoutParams.TYPE_PHONE,
        // Takes key presses and Back, which close it.
        WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
            WindowManager.LayoutParams.FLAG_LAYOUT_INSET_DECOR or
            WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
        PixelFormat.TRANSLUCENT,
    ).apply {
        title = "Guardian alert"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
        // The dimming covers the system bars; the view keeps its words clear.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) fitInsetsTypes = 0
    }
}
