package com.example.asasfans

import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Point
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.text.TextUtils
import android.view.Gravity
import android.view.MotionEvent
import android.view.ViewConfiguration
import android.view.WindowManager
import android.view.WindowManager.LayoutParams as WindowParams
import android.widget.ImageButton
import android.widget.LinearLayout
import android.widget.TextView
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.math.hypot
import kotlin.math.roundToInt

// The audio service can outlive the activity. Only keep the application context.
object FloatLyricsBridge {
    private var channel: MethodChannel? = null
    private var window: LyricsWindow? = null

    fun attach(context: Context, messenger: BinaryMessenger) {
        channel?.setMethodCallHandler(null)
        channel = MethodChannel(messenger, "asasfans.next/float_lyrics").also { bridge ->
            bridge.setMethodCallHandler { call, result ->
                when (call.method) {
                    "available" -> result.success(Build.VERSION.SDK_INT >= 26)
                    "permitted" -> result.success(Settings.canDrawOverlays(context))
                    "requestPermission" -> {
                        context.startActivity(Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:${context.packageName}")
                        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(null)
                    }
                    "show" -> {
                        if (!Settings.canDrawOverlays(context)) {
                            hide()
                            result.error("permission", "Overlay permission required", null)
                            return@setMethodCallHandler
                        }
                        val view = window ?: LyricsWindow(context) { channel?.invokeMethod("action", it) }
                        view.show(call)
                        window = view
                        result.success(null)
                    }
                    "hide" -> {
                        hide()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun hide() {
        window?.remove()
        window = null
    }

    fun detach() {
        hide()
        channel?.setMethodCallHandler(null)
        channel = null
    }
}

private class LyricsWindow(context: Context, val action: (String) -> Unit) : LinearLayout(context) {
    private val manager = context.getSystemService(WindowManager::class.java)
    private val prefs = context.getSharedPreferences("float_lyrics", Context.MODE_PRIVATE)
    private val params = WindowParams(
        0, 0, WindowParams.TYPE_APPLICATION_OVERLAY,
        WindowParams.FLAG_NOT_FOCUSABLE, PixelFormat.TRANSLUCENT
    ).apply { gravity = Gravity.TOP or Gravity.LEFT }
    private val backdrop = GradientDrawable()
    private val screen = Point()
    private var horizontal = prefs.getFloat("x", .5f)
    private var vertical = prefs.getFloat("y", .85f)
    private val line = lyric(Color.WHITE)
    private val following = lyric(0xccffffff.toInt())
    private val controls = LinearLayout(context)
    private val dismiss = Runnable {
        controls.visibility = GONE
        place()
    }
    private val toggle: ImageButton
    private val slop = ViewConfiguration.get(context).scaledTouchSlop
    private var startX = 0f
    private var startY = 0f
    private var originX = 0
    private var originY = 0
    private var dragging = false
    private var textSizeSp = 0f

    private fun dp(value: Int) = (value * resources.displayMetrics.density).roundToInt()

    private fun lyric(color: Int) = TextView(context).apply {
        gravity = Gravity.CENTER
        setTextColor(color)
        setShadowLayer(dp(4).toFloat(), 0f, dp(1).toFloat(), Color.BLACK)
        setSingleLine()
        ellipsize = TextUtils.TruncateAt.END
        includeFontPadding = false
        addView(this, LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
    }

    init {
        orientation = VERTICAL
        gravity = Gravity.CENTER
        background = backdrop
        backdrop.cornerRadius = dp(18).toFloat()
        setPadding(dp(8), 0, dp(8), 0)
        setOnClickListener { reveal() }
        controls.gravity = Gravity.CENTER
        controls.visibility = GONE
        controls.background = GradientDrawable().apply {
            cornerRadius = dp(20).toFloat()
            setColor(0xb0000000.toInt())
        }
        addView(controls, LinearLayout.LayoutParams(dp(336), dp(42)))
        fun icon(key: String, label: String, image: Int) = ImageButton(context).apply {
            contentDescription = label
            setImageResource(image)
            setColorFilter(Color.WHITE)
            setBackgroundColor(Color.TRANSPARENT)
            setPadding(0, 0, 0, 0)
            setOnClickListener { reveal(); action(key) }
            controls.addView(this, LinearLayout.LayoutParams(0, -1, 1f))
        }
        icon("previous", "上一首", android.R.drawable.ic_media_previous)
        toggle = icon("toggle", "播放", android.R.drawable.ic_media_play)
        icon("next", "下一首", android.R.drawable.ic_media_next)
        for ((key, label) in listOf("smaller" to "A−", "larger" to "A+")) {
            controls.addView(TextView(context).apply {
                text = label
                gravity = Gravity.CENTER
                setTextColor(Color.WHITE)
                setOnClickListener { reveal(); action(key) }
            }, LinearLayout.LayoutParams(0, -1, 1f))
        }
        icon("lock", "锁定", android.R.drawable.ic_lock_lock)
        icon("close", "关闭", android.R.drawable.ic_menu_close_clear_cancel)
    }

    private fun reveal() {
        if (controls.visibility != VISIBLE) {
            controls.visibility = VISIBLE
            place()
        }
        removeCallbacks(dismiss)
        postDelayed(dismiss, 4000)
    }

    fun show(call: MethodCall) {
        val size = 24f + 6f * call.argument<Int>("size")!!
        val locked = call.argument<Boolean>("locked")!!
        val playing = call.argument<Boolean>("playing")!!
        val next = call.argument<String>("next")
        line.text = call.argument<String>("line")
        following.text = next
        following.visibility = if (next == null) GONE else VISIBLE
        toggle.contentDescription = if (playing) "暂停" else "播放"
        toggle.setImageResource(if (playing) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play)
        backdrop.setColor(Color.argb((call.argument<Double>("opacity")!! * 255).roundToInt(), 18, 18, 20))
        // Most updates only replace text, leaving the window layout intact.
        val flags = WindowParams.FLAG_NOT_FOCUSABLE or (if (locked) WindowParams.FLAG_NOT_TOUCHABLE else 0)
        if (size == textSizeSp && flags == params.flags) return
        textSizeSp = size
        line.textSize = size
        following.textSize = size * .65f
        if (locked) {
            removeCallbacks(dismiss)
            controls.visibility = GONE
        }
        params.flags = flags
        params.alpha = if (locked) .8f else 1f
        place()
    }

    @Suppress("DEPRECATION")
    private fun place() {
        manager.defaultDisplay.getSize(screen)
        params.width = minOf(dp(760), screen.x - dp(16))
        controls.layoutParams.width = minOf(dp(336), params.width - dp(16))
        params.height = minOf(screen.y, maxOf(dp(108), line.lineHeight + following.lineHeight + dp(12)) +
            if (controls.visibility == VISIBLE) dp(42) else 0)
        params.x = ((screen.x - params.width) * horizontal).roundToInt()
        params.y = ((screen.y - params.height) * vertical).roundToInt()
        if (parent == null) manager.addView(this, params) else manager.updateViewLayout(this, params)
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        place()
    }

    override fun dispatchTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                startX = event.rawX
                startY = event.rawY
                originX = params.x
                originY = params.y
                dragging = false
                removeCallbacks(dismiss)
            }
            MotionEvent.ACTION_MOVE -> {
                val dx = event.rawX - startX
                val dy = event.rawY - startY
                if (!dragging && hypot(dx, dy) > slop) {
                    dragging = true
                    val cancel = MotionEvent.obtain(event)
                    cancel.action = MotionEvent.ACTION_CANCEL
                    super.dispatchTouchEvent(cancel)
                    cancel.recycle()
                }
                if (dragging) {
                    val w = screen.x - params.width
                    val h = screen.y - params.height
                    if (w > 0) horizontal = ((originX + dx) / w).coerceIn(0f, 1f)
                    if (h > 0) vertical = ((originY + dy) / h).coerceIn(0f, 1f)
                    place()
                }
            }
            MotionEvent.ACTION_CANCEL, MotionEvent.ACTION_UP -> {
                if (controls.visibility == VISIBLE) reveal()
                if (dragging) prefs.edit().putFloat("x", horizontal).putFloat("y", vertical).apply()
            }
        }
        return dragging || super.dispatchTouchEvent(event)
    }

    fun remove() {
        removeCallbacks(dismiss)
        manager.removeView(this)
    }
}
