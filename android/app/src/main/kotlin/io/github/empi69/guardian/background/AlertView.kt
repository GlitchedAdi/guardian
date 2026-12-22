package io.github.empi69.guardian.background

import android.animation.ValueAnimator
import android.annotation.SuppressLint
import android.content.Context
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Rect
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.os.Build
import android.os.SystemClock
import android.text.format.DateFormat
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowInsets
import android.view.animation.DecelerateInterpolator
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import io.github.empi69.guardian.R
import java.util.Date

/**
 * An alert in front of whatever is open: everything else dimmed, who needs
 * you and what they said, and two large buttons under the thumb. Used by the
 * overlay and over the lock screen, so it is plain Android views; the colours
 * and type are the app's (lib/core/theme).
 */
@SuppressLint("ViewConstructor")
class AlertView(
    context: Context,
    /** Over the lock screen nothing behind it may show through. */
    opaque: Boolean,
    private val onOpen: (UrgentAlert) -> Unit,
    private val onSeen: (UrgentAlert) -> Unit,
    private val onClose: () -> Unit,
) : FrameLayout(context) {

    private val kicker = text(16f, BOLD, INK)
    private val name = text(40f, BOLD, INK)
    private val message = text(24f, REGULAR, INK)
    private val place = text(18f, BOLD, INK).apply { text = LOCATION_INCLUDED }
    private val note = text(16f, REGULAR, INK).apply {
        accessibilityLiveRegion = ACCESSIBILITY_LIVE_REGION_POLITE
    }
    private val check = ImageView(context).apply {
        setImageResource(R.drawable.ic_check)
        imageTintList = ColorStateList.valueOf(INK)
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
    }
    private val open = button("Open Guardian", filled = true) { shown?.let(onOpen) }
    private val seen = button("I've seen it", filled = false) { shown?.let(onSeen) }
    private val close = ImageView(context).apply {
        setImageResource(R.drawable.ic_close)
        imageTintList = ColorStateList.valueOf(INK)
        scaleType = ImageView.ScaleType.CENTER
        contentDescription = "Close. The notification stays."
        background = RippleDrawable(ColorStateList.valueOf(PRESSED), null, null)
        isFocusable = true
        setOnClickListener { onClose() }
    }
    private val buttons = LinearLayout(context)
    private val panel = LinearLayout(context)
    private val render = { update() }
    private val tick = object : Runnable {
        override fun run() {
            postDelayed(this, MINUTE_MS)
            update()
        }
    }
    private var back: Any? = null

    private var shown: UrgentAlert? = null
    private var problem: String? = null
    private val ignoreTouchesUntil = SystemClock.uptimeMillis() + SETTLE_MS

    init {
        setBackgroundColor(if (opaque) BACKGROUND else SCRIM)
        // Outside the panel is a way out too, but not a button to announce.
        setOnClickListener { onClose() }
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
        isFocusableInTouchMode = true

        val heading = LinearLayout(context).apply {
            gravity = Gravity.CENTER_VERTICAL
            addView(kicker, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f))
            addView(close, LinearLayout.LayoutParams(dp(48), dp(48)))
        }
        val words = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            addView(check, LinearLayout.LayoutParams(dp(56), dp(56)).apply { bottomMargin = dp(12) })
            addView(name)
            addView(message, matchWidth(top = 12))
            addView(place, matchWidth(top = 16))
            addView(note, matchWidth(top = 16))
        }
        // A long message scrolls; the buttons always stay in view.
        val scroll = ScrollView(context).apply {
            isVerticalFadingEdgeEnabled = true
            addView(words)
        }
        panel.apply {
            orientation = LinearLayout.VERTICAL
            isClickable = true // Taps on it don't close it.
            setPadding(dp(24), dp(12), dp(12), dp(24))
            background = GradientDrawable().apply {
                setColor(EMERGENCY)
                val r = dp(24).toFloat()
                cornerRadii = floatArrayOf(r, r, r, r, 0f, 0f, 0f, 0f)
            }
            addView(heading)
            addView(scroll, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, 1f).apply {
                marginEnd = dp(12)
            })
            addView(buttons, matchWidth(top = 24).apply { marginEnd = dp(12) })
        }
        addView(panel, LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL))
        arrangeButtons(sideBySide = false)
        update()
    }

    /** Side by side when there is width but little height (landscape). */
    private fun arrangeButtons(sideBySide: Boolean) {
        val now = if (sideBySide) LinearLayout.HORIZONTAL else LinearLayout.VERTICAL
        if (buttons.childCount > 0 && buttons.orientation == now) return
        buttons.removeAllViews()
        buttons.orientation = now
        if (sideBySide) {
            buttons.addView(open, LinearLayout.LayoutParams(0, MATCH_PARENT, 1f))
            buttons.addView(seen, LinearLayout.LayoutParams(0, MATCH_PARENT, 1f).apply { marginStart = dp(12) })
        } else {
            buttons.addView(open, matchWidth())
            buttons.addView(seen, matchWidth(top = 12))
        }
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val width = MeasureSpec.getSize(widthMeasureSpec)
        val height = MeasureSpec.getSize(heightMeasureSpec)
        arrangeButtons(sideBySide = width > height && width >= dp(480))
        (panel.layoutParams as LayoutParams).apply {
            this.width = minOf(width, dp(640))
            topMargin = minOf(dp(48), height / 12)
        }
        super.onMeasure(widthMeasureSpec, heightMeasureSpec)
    }

    override fun onApplyWindowInsets(insets: WindowInsets): WindowInsets {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
            setPadding(bars.left, bars.top, bars.right, 0)
            panel.setPadding(dp(24), dp(12), dp(12), dp(24) + bars.bottom)
        } else {
            @Suppress("DEPRECATION")
            setPadding(
                insets.systemWindowInsetLeft, insets.systemWindowInsetTop,
                insets.systemWindowInsetRight, insets.systemWindowInsetBottom,
            )
        }
        return insets
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        AlertCenter.listen(render)
        tick.run()
        listenForBack()
        if (ValueAnimator.areAnimatorsEnabled()) post(::wipeIn)
    }

    override fun onDetachedFromWindow() {
        AlertCenter.unlisten(render)
        removeCallbacks(tick)
        stopListeningForBack()
        super.onDetachedFromWindow()
    }

    // The phone may have slept through the minutes in between.
    override fun onWindowVisibilityChanged(visibility: Int) {
        super.onWindowVisibilityChanged(visibility)
        if (visibility == VISIBLE && isAttachedToWindow) update()
    }

    override fun onScreenStateChanged(screenState: Int) {
        super.onScreenStateChanged(screenState)
        if (screenState == SCREEN_STATE_ON) update()
    }

    /** From Android 16 on, Back is no longer a key press. */
    private fun listenForBack() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val callback = OnBackInvokedCallback { onClose() }
        findOnBackInvokedDispatcher()
            ?.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, callback)
        back = callback
    }

    private fun stopListeningForBack() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        (back as? OnBackInvokedCallback)
            ?.let { findOnBackInvokedDispatcher()?.unregisterOnBackInvokedCallback(it) }
        back = null
    }

    /** Uncovered from the bottom edge up, where it stays. */
    private fun wipeIn() {
        val height = panel.height
        ValueAnimator.ofFloat(0f, 1f).apply {
            duration = 320
            interpolator = DecelerateInterpolator(1.5f)
            addUpdateListener {
                val t = it.animatedValue as Float
                panel.clipBounds = if (t >= 1f) null
                else Rect(0, (height * (1 - t)).toInt(), panel.width, height)
            }
            start()
        }
    }

    /** It appears without warning: a tap meant for the app under it doesn't count. */
    override fun onInterceptTouchEvent(event: android.view.MotionEvent) =
        SystemClock.uptimeMillis() < ignoreTouchesUntil

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: android.view.MotionEvent): Boolean =
        SystemClock.uptimeMillis() < ignoreTouchesUntil || super.onTouchEvent(event)

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.keyCode == KeyEvent.KEYCODE_BACK || event.keyCode == KeyEvent.KEYCODE_ESCAPE) {
            if (event.action == KeyEvent.ACTION_UP) onClose()
            return true
        }
        return super.dispatchKeyEvent(event)
    }

    /** The phone wouldn't let Guardian open from here. */
    fun showOpenProblem() {
        problem = "This phone stopped Guardian from opening. Open it yourself; the alert is there too."
        update()
    }

    private fun update() {
        // One being confirmed stays until it has said so.
        val alert = AlertCenter.alerts.find { it.id == shown?.id } ?: AlertCenter.alerts.firstOrNull()
        if (alert == null) {
            if (shown != null) onClose()
            return
        }
        if (alert.id != shown?.id) problem = null
        shown = alert
        val answer = AlertCenter.answer(alert.id)
        val done = answer == Answer.CONFIRMED
        val others = AlertCenter.alerts.size - 1

        val now = System.currentTimeMillis()
        val sent = alert.at / 1000
        kicker.text = "${if (alert.isTest) "Test" else "Alert"}, ${NoticeLogic.age(alert.at, now)}" +
            if (now - sent < MINUTE_MS) "" else ", ${DateFormat.getTimeFormat(context).format(Date(sent))}"
        name.text = when {
            !done -> alert.name
            alert.isTest -> "That works"
            else -> "${alert.name} knows you've seen it"
        }
        name.contentDescription = if (done || alert.isTest) null else "Alert from ${alert.name}"
        message.text = alert.message
        note.text = when {
            answer == Answer.FAILED -> "Couldn't tell ${alert.name} you've seen it. Try again."
            answer == Answer.UNCONFIRMED ->
                "Not confirmed yet. It's sent once this phone is online."
            problem != null -> problem
            others > 0 -> "$others more ${if (others == 1) "alert" else "alerts"} after this one."
            else -> null
        }
        note.visibility = if (note.text.isNullOrEmpty() || done) View.GONE else View.VISIBLE
        message.visibility = if (done) View.GONE else View.VISIBLE
        place.visibility = if (done || !alert.hasLocation) View.GONE else View.VISIBLE
        kicker.visibility = if (done) View.INVISIBLE else View.VISIBLE
        // The panel keeps its size, so the answer grows out of the question.
        buttons.visibility = if (done) View.INVISIBLE else View.VISIBLE
        seen.text = if (answer == Answer.SENDING) "Telling them…" else "I've seen it"
        seen.isEnabled = answer == Answer.NONE || answer == Answer.FAILED
        seen.alpha = if (seen.isEnabled) 1f else 0.7f

        if (done && check.visibility != View.VISIBLE) {
            check.visibility = View.VISIBLE
            name.accessibilityLiveRegion = ACCESSIBILITY_LIVE_REGION_POLITE
            pulse()
            postDelayed({ AlertCenter.remove(alert.id) }, CONFIRMED_MS)
        } else if (!done) {
            check.visibility = View.GONE
        }
    }

    /** Once: it went through. */
    private fun pulse() {
        if (!ValueAnimator.areAnimatorsEnabled()) return
        check.scaleX = 0.6f
        check.scaleY = 0.6f
        check.animate().scaleX(1.15f).scaleY(1.15f).setDuration(160).withEndAction {
            check.animate().scaleX(1f).scaleY(1f).setDuration(160).start()
        }.start()
    }

    // ── Pieces ───────────────────────────────────────────────────────────────

    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()

    private fun matchWidth(top: Int = 0) =
        LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(top) }

    private fun text(size: Float, font: String, color: Int) = TextView(context).apply {
        textSize = size
        setTextColor(color)
        typeface = font(font)
        setLineSpacing(0f, 1.1f)
        includeFontPadding = false
    }

    private fun button(label: String, filled: Boolean, onClick: () -> Unit) = Button(context).apply {
        text = label
        isAllCaps = false
        textSize = 20f
        typeface = font(BOLD)
        minHeight = dp(64)
        minimumHeight = dp(64)
        stateListAnimator = null
        setPadding(dp(16), dp(12), dp(16), dp(12))
        setTextColor(if (filled) EMERGENCY else INK)
        val shape = GradientDrawable().apply {
            cornerRadius = dp(14).toFloat()
            if (filled) setColor(INK) else {
                setColor(EMERGENCY)
                setStroke(dp(2), INK)
            }
        }
        background = RippleDrawable(ColorStateList.valueOf(PRESSED), shape, null)
        setOnClickListener { onClick() }
    }

    private fun font(file: String): Typeface = try {
        Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/$file")
    } catch (_: RuntimeException) {
        if (file == BOLD) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
    }

    private companion object {
        const val REGULAR = "atkinson_hyperlegible_next/AtkinsonHyperlegibleNext-Regular.ttf"
        const val BOLD = "atkinson_hyperlegible_next/AtkinsonHyperlegibleNext-Bold.ttf"
        const val SETTLE_MS = 600L
        const val CONFIRMED_MS = 1500L
        const val MINUTE_MS = 60_000L

        // AppColors.
        val BACKGROUND = Color.parseColor("#0D0F12")
        val SCRIM = Color.parseColor("#D90D0F12")
        val EMERGENCY = Color.parseColor("#C62828")
        val INK = Color.parseColor("#FDF2F2")
        val PRESSED = Color.parseColor("#33000000")
    }
}
