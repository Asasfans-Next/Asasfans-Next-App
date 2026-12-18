package com.example.asasfans

import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorFilter
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.Point
import android.graphics.Typeface
import android.graphics.drawable.Drawable
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.text.TextPaint
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.view.WindowManager.LayoutParams as WindowParams
import android.widget.FrameLayout
import android.widget.ImageButton
import android.widget.ImageView
import android.widget.LinearLayout
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import kotlin.math.hypot
import kotlin.math.roundToInt

private const val PREFERENCES = "float_lyrics"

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
                    "progress" -> {
                        window?.paintProgress(sweepOf(call.arguments))
                        result.success(null)
                    }
                    "show" -> {
                        if (!Settings.canDrawOverlays(context)) {
                            hide()
                            result.error("permission", "Overlay permission required", null)
                            return@setMethodCallHandler
                        }
                        val lyrics = parseLyrics(call.arguments)
                        if (lyrics == null) {
                            result.error("invalid_arguments", "Invalid floating lyrics", null)
                            return@setMethodCallHandler
                        }
                        val view = window ?: LyricsWindow(context) { channel?.invokeMethod("action", it) }
                        view.show(lyrics)
                        window = view
                        result.success(null)
                    }
                    "hide" -> {
                        hide()
                        result.success(null)
                    }
                    "resetPosition" -> {
                        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit().clear().apply()
                        window?.resetPosition()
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

private data class Sweep(val from: Int, val to: Int, val fraction: Float)
private fun sweepOf(arguments: Any?): Sweep? {
    val map = arguments as? Map<*, *> ?: return null
    return Sweep(map["from"] as? Int ?: return null, map["to"] as? Int ?: return null,
        (map["fraction"] as? Number)?.toFloat() ?: return null)
}

private class Lyrics(
    var sweep: Sweep?,
    val line: String,
    val next: String?,
    val first: Boolean?,
    val rows: Int,
    val color: Int,
    val playing: Boolean,
    val locked: Boolean,
    val size: Int,
)

// Integers may arrive as Int or Long; Long.toInt keeps the low 32 bits, which hold the ARGB colour.
private fun parseLyrics(arguments: Any?): Lyrics? {
    val map = arguments as? Map<*, *> ?: return null
    val next = map["next"]
    val first = map["first"]
    return Lyrics(
        sweep = sweepOf(map),
        line = map["line"] as? String ?: return null,
        next = if (next == null) null else next as? String ?: return null,
        first = if (first == null) null else first as? Boolean ?: return null,
        rows = (map["rows"] as? Number)?.toInt()?.takeIf { it == 1 || it == 2 } ?: return null,
        color = (map["color"] as? Number)?.toInt() ?: return null,
        playing = map["playing"] as? Boolean ?: return null,
        locked = map["locked"] as? Boolean ?: return null,
        size = (map["size"] as? Number)?.toInt()?.takeIf { it in 0..3 } ?: return null,
    )
}

// A 40 dp strip on top is always reserved for the control bar, then the lyric rows, then 12 dp.
// A tap shows the dark background and the bar; they hide again 3 s after the last touch.
private class LyricsWindow(context: Context, val action: (String) -> Unit) : FrameLayout(context) {
    private val manager = context.getSystemService(WindowManager::class.java)
    private val prefs = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
    private val params = WindowParams(
        0, 0, WindowParams.TYPE_APPLICATION_OVERLAY,
        WindowParams.FLAG_NOT_FOCUSABLE, PixelFormat.TRANSLUCENT
    ).apply { gravity = Gravity.TOP or Gravity.LEFT }
    private val screen = Point()
    // Top-left corner: x as a fraction of the free width, so a centred window stays centred, and
    // y as a fraction of the screen height, so a height change keeps the top edge still. Until the
    // window is dragged, the default top is kept in pixels until the screen changes.
    private var horizontal = prefs.getFloat("x", .5f)
    private var vertical: Float? = if (prefs.contains("top")) prefs.getFloat("top", 0f) else null
    private var anchor: Int? = null
    private var lyrics: Lyrics? = null
    private var rowHeight = 0
    private val backdrop = GradientDrawable()
    // The outline is stroked first and the fill drawn over it, so glyphs keep their full shape.
    private val outline = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = Typeface.DEFAULT_BOLD
        style = Paint.Style.STROKE
        strokeJoin = Paint.Join.ROUND
        color = 0xb3000000.toInt()
        setShadowLayer(dp(3).toFloat(), 0f, dp(1).toFloat(), 0x66000000)
    }
    private val fill = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.DEFAULT_BOLD }
    private val controls = LinearLayout(context)
    private val play = Glyph("play", dp(20).toFloat())
    private val swatch = GradientDrawable().apply {
        shape = GradientDrawable.OVAL
        setSize(dp(18), dp(18))
        setStroke(dp(2), Color.WHITE)
    }
    private val toggle: ImageButton
    private val smaller: ImageButton
    private val larger: ImageButton
    private val dismiss = Runnable { conceal() }
    private val slop = ViewConfiguration.get(context).scaledTouchSlop
    private var startX = 0f
    private var startY = 0f
    private var originX = 0
    private var originY = 0
    private var dragging = false
    private var pressing = false

    private fun dp(value: Int) = (value * resources.displayMetrics.density).roundToInt()

    init {
        setWillNotDraw(false)
        background = backdrop
        backdrop.cornerRadius = dp(16).toFloat()
        backdrop.setColor(Color.TRANSPARENT)
        // Reached by accessibility services; touches call performClick below.
        setOnClickListener { if (controls.visibility == VISIBLE) conceal() else reveal() }
        controls.gravity = Gravity.CENTER
        controls.visibility = GONE
        // Touches between the buttons stay on the bar instead of toggling it.
        controls.isClickable = true
        addView(controls, FrameLayout.LayoutParams(dp(298), dp(40), Gravity.TOP or Gravity.CENTER_HORIZONTAL))
        button("previous", "上一首")
        toggle = button("toggle", "播放", play)
        button("next", "下一首")
        divider()
        smaller = button("smaller", "缩小字号")
        larger = button("larger", "放大字号")
        button("color", "歌词颜色", swatch)
        divider()
        button("lock", "锁定")
        button("close", "关闭")
    }

    private fun button(key: String, label: String, image: Drawable = Glyph(key, dp(20).toFloat())) =
        ImageButton(context).apply {
            setImageDrawable(image)
            scaleType = ImageView.ScaleType.CENTER
            background = RippleDrawable(ColorStateList.valueOf(0x33ffffff), null, GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.WHITE)
            })
            setPadding(0, 0, 0, 0)
            describe(label)
            setOnClickListener { action(key) }
            controls.addView(this, LinearLayout.LayoutParams(0, dp(34), 1f))
        }

    private fun divider() {
        controls.addView(
            View(context).apply { setBackgroundColor(0x40ffffff) },
            LinearLayout.LayoutParams(dp(1), dp(18)).apply {
                marginStart = dp(6)
                marginEnd = dp(6)
            }
        )
    }

    private fun View.describe(label: String) {
        contentDescription = label
        if (Build.VERSION.SDK_INT >= 26) tooltipText = label
    }

    private fun View.allow(on: Boolean) {
        isEnabled = on
        alpha = if (on) 1f else .35f
    }

    private fun reveal() {
        backdrop.setColor(0x73000000)
        controls.visibility = VISIBLE
        linger()
    }

    private fun conceal() {
        removeCallbacks(dismiss)
        backdrop.setColor(Color.TRANSPARENT)
        controls.visibility = GONE
    }

    private fun linger() {
        removeCallbacks(dismiss)
        if (controls.visibility == VISIBLE) postDelayed(dismiss, 3000)
    }

    fun paintProgress(sweep: Sweep?) {
        lyrics?.sweep = sweep
        invalidate()
    }

    fun show(next: Lyrics) {
        val previous = lyrics
        lyrics = next
        play.kind = if (next.playing) "pause" else "play"
        toggle.describe(if (next.playing) "暂停" else "播放")
        smaller.allow(next.size > 0)
        larger.allow(next.size < 3)
        swatch.setColor(next.color)
        if (next.locked) conceal()
        invalidate()
        // Most updates only replace text, leaving the window layout intact.
        if (parent != null && previous != null && previous.size == next.size &&
            previous.rows == next.rows && previous.locked == next.locked) return
        params.flags = WindowParams.FLAG_NOT_FOCUSABLE or (if (next.locked) WindowParams.FLAG_NOT_TOUCHABLE else 0)
        // Android 12 and later pass touches through an overlay only up to 80% opacity.
        params.alpha = if (next.locked) .8f else 1f
        place()
    }

    fun resetPosition() {
        horizontal = .5f
        vertical = null
        anchor = null
        if (parent != null) place()
    }

    @Suppress("DEPRECATION")
    private fun place() {
        val shown = lyrics ?: return
        manager.defaultDisplay.getSize(screen)
        val text = TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_SP, 24f + 6f * shown.size, resources.displayMetrics
        )
        outline.textSize = text
        // The fill covers the inner half of the stroke, so the visible outline is half its width.
        outline.strokeWidth = 2 * maxOf(dp(1).toFloat(), text * .075f)
        fill.textSize = text
        rowHeight = (text * 1.4f).roundToInt()
        params.width = minOf(dp(800), screen.x - dp(32))
        params.height = minOf(screen.y, dp(40) + shown.rows * rowHeight + (shown.rows - 1) * dp(4) + dp(12))
        val bar = minOf(dp(298), params.width - dp(16))
        if (controls.layoutParams.width != bar) controls.layoutParams = controls.layoutParams.apply { width = bar }
        params.x = ((screen.x - params.width) * horizontal).roundToInt()
        val y = vertical?.let { (it * screen.y).roundToInt() }
            ?: anchor
            ?: (screen.y - dp(96) - params.height).also { anchor = it }
        params.y = y.coerceIn(0, maxOf(0, screen.y - params.height))
        if (parent == null) manager.addView(this, params) else manager.updateViewLayout(this, params)
        invalidate()
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        anchor = null
        place()
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val shown = lyrics ?: return
        val inset = dp(24).toFloat()
        val room = width - 2 * inset - outline.strokeWidth
        val rowsTop = dp(40).toFloat()
        val first = shown.first
        if (shown.rows == 1 || first == null) {
            row(canvas, shown.line, shown.color, Paint.Align.CENTER, width / 2f, (rowsTop + height - dp(12)) / 2f, room, shown.sweep)
            return
        }
        val upper = rowsTop + rowHeight / 2f
        val lower = upper + rowHeight + dp(4)
        val other = shown.next
        val dim = 0xd1ffffff.toInt()
        if (first) {
            row(canvas, shown.line, shown.color, Paint.Align.LEFT, inset, upper, room, shown.sweep)
            if (other != null) row(canvas, other, dim, Paint.Align.RIGHT, width - inset, lower, room)
        } else {
            if (other != null) row(canvas, other, dim, Paint.Align.LEFT, inset, upper, room)
            row(canvas, shown.line, shown.color, Paint.Align.RIGHT, width - inset, lower, room, shown.sweep)
        }
    }

    private fun row(canvas: Canvas, text: String, color: Int, align: Paint.Align, x: Float,
                    middle: Float, room: Float, sweep: Sweep? = null) {
        val fitted = if (sweep == null) TextUtils.ellipsize(text, fill, room, TextUtils.TruncateAt.END).toString() else text
        val baseline = middle - (fill.ascent() + fill.descent()) / 2
        val width = fill.measureText(fitted)
        val edge = sweep?.let {
            val start = fill.measureText(fitted, 0, it.from.coerceAtMost(fitted.length))
            val end = fill.measureText(fitted, 0, it.to.coerceAtMost(fitted.length))
            start + (end - start) * it.fraction
        }
        val left = if (edge != null && width > room) {
            (this.width - room) / 2 - (edge - room * .55f).coerceIn(0f, width - room)
        } else when (align) {
            Paint.Align.RIGHT -> x - width
            Paint.Align.CENTER -> x - width / 2
            else -> x
        }
        canvas.save()
        canvas.clipRect(0f, middle - rowHeight / 2f, this.width.toFloat(), middle + rowHeight / 2f)
        canvas.drawText(fitted, left, baseline, outline)
        if (edge != null) {
            fill.color = if (color == Color.WHITE) Color.LTGRAY else Color.WHITE
            canvas.drawText(fitted, left, baseline, fill)
            canvas.clipRect(left, 0f, left + edge, height.toFloat())
        }
        fill.color = color
        canvas.drawText(fitted, left, baseline, fill)
        canvas.restore()
    }

    override fun dispatchTouchEvent(event: MotionEvent): Boolean {
        if (event.actionMasked == MotionEvent.ACTION_DOWN) {
            removeCallbacks(dismiss)
            // A press on the bar belongs to its buttons and never drags the window.
            pressing = controls.visibility == VISIBLE &&
                event.x >= controls.left && event.x < controls.right &&
                event.y >= controls.top && event.y < controls.bottom
            startX = event.rawX
            startY = event.rawY
            originX = params.x
            originY = params.y
            dragging = false
        }
        if (pressing) {
            val handled = super.dispatchTouchEvent(event)
            if (event.actionMasked == MotionEvent.ACTION_UP || event.actionMasked == MotionEvent.ACTION_CANCEL) linger()
            return handled
        }
        when (event.actionMasked) {
            MotionEvent.ACTION_MOVE -> {
                val dx = event.rawX - startX
                val dy = event.rawY - startY
                if (!dragging && hypot(dx, dy) > slop) dragging = true
                if (dragging) {
                    val free = screen.x - params.width
                    if (free > 0) horizontal = ((originX + dx) / free).coerceIn(0f, 1f)
                    vertical = (originY + dy).coerceIn(0f, maxOf(0, screen.y - params.height).toFloat()) / screen.y
                    place()
                }
            }
            MotionEvent.ACTION_UP -> if (dragging) {
                vertical?.let { prefs.edit().putFloat("x", horizontal).putFloat("top", it).apply() }
                linger()
            } else {
                performClick()
            }
            MotionEvent.ACTION_CANCEL -> linger()
        }
        return true
    }

    fun remove() {
        removeCallbacks(dismiss)
        manager.removeView(this)
    }
}

// Control bar icons on a 24-unit grid, so no drawable resources are needed.
private class Glyph(kind: String, private val size: Float) : Drawable() {
    var kind = kind
        set(value) {
            if (field == value) return
            field = value
            invalidateSelf()
        }
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        strokeCap = Paint.Cap.ROUND
        strokeWidth = 2f
        typeface = Typeface.DEFAULT_BOLD
        textAlign = Paint.Align.CENTER
        textSize = 17f
    }
    private val path = Path()

    override fun draw(canvas: Canvas) {
        canvas.save()
        canvas.translate(bounds.exactCenterX() - size / 2, bounds.exactCenterY() - size / 2)
        canvas.scale(size / 24, size / 24)
        paint.color = Color.WHITE
        paint.style = Paint.Style.FILL
        when (kind) {
            "previous" -> {
                canvas.drawRect(6f, 6f, 8f, 18f, paint)
                triangle(canvas, 18f, 6f, 18f, 18f, 9.5f, 12f)
            }
            "next" -> {
                triangle(canvas, 6f, 6f, 6f, 18f, 14.5f, 12f)
                canvas.drawRect(16f, 6f, 18f, 18f, paint)
            }
            "play" -> triangle(canvas, 8f, 5f, 8f, 19f, 19f, 12f)
            "pause" -> {
                canvas.drawRect(6f, 5f, 10f, 19f, paint)
                canvas.drawRect(14f, 5f, 18f, 19f, paint)
            }
            "smaller", "larger" -> {
                canvas.drawText("A", 9f, 19f, paint)
                paint.style = Paint.Style.STROKE
                canvas.drawLine(16f, 9f, 22f, 9f, paint)
                if (kind == "larger") canvas.drawLine(19f, 6f, 19f, 12f, paint)
            }
            "lock" -> {
                canvas.drawRoundRect(5f, 10f, 19f, 21f, 2f, 2f, paint)
                paint.style = Paint.Style.STROKE
                canvas.drawArc(8f, 3f, 16f, 11f, 180f, 180f, false, paint)
                canvas.drawLine(8f, 7f, 8f, 10f, paint)
                canvas.drawLine(16f, 7f, 16f, 10f, paint)
            }
            "close" -> {
                paint.style = Paint.Style.STROKE
                canvas.drawLine(6f, 6f, 18f, 18f, paint)
                canvas.drawLine(18f, 6f, 6f, 18f, paint)
            }
        }
        canvas.restore()
    }

    private fun triangle(canvas: Canvas, ax: Float, ay: Float, bx: Float, by: Float, cx: Float, cy: Float) {
        path.reset()
        path.moveTo(ax, ay)
        path.lineTo(bx, by)
        path.lineTo(cx, cy)
        path.close()
        canvas.drawPath(path, paint)
    }

    override fun getIntrinsicWidth() = size.roundToInt()

    override fun getIntrinsicHeight() = size.roundToInt()

    override fun setAlpha(alpha: Int) = Unit

    override fun setColorFilter(colorFilter: ColorFilter?) = Unit

    @Deprecated("Deprecated in Java")
    override fun getOpacity() = PixelFormat.TRANSLUCENT
}
