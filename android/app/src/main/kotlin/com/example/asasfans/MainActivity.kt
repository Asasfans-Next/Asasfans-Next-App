package com.example.asasfans

import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.webkit.CookieManager
import android.webkit.WebStorage
import android.webkit.WebView
import android.content.res.Configuration
import android.view.Display
import android.view.Surface
import android.view.SurfaceHolder
import io.flutter.embedding.android.FlutterSurfaceView
import io.flutter.plugins.webviewflutter.WebViewFlutterPlugin
import android.os.Build
import android.os.Bundle

class MainActivity : AudioServiceActivity() {
    companion object {
        private var profileConfigured = false
        private var profileUnavailable = false
    }
    private var loginCookies: MethodChannel? = null

    /// The floating return entry, kept in its own module. It has no business
    /// with the login browser's cookie store, and the login channel has no
    /// business starting services.
    private var returnEntry: ReturnEntryBridge? = null
    private var bilibiliApp: BilibiliAppBridge? = null
    private var appUpdate: AppUpdateBridge? = null
    private var flutterSurfaceView: FlutterSurfaceView? = null
    private val navOrigin = "https://api.bilibili.com/x/web-interface/nav"
    private val allowedCookies = setOf("SESSDATA", "bili_jct", "DedeUserID", "DedeUserID__ckMd5", "sid")

    override fun onCreate(savedInstanceState: Bundle?) {
        if (Build.VERSION.SDK_INT >= 28 && !profileConfigured && !profileUnavailable) {
            try {
                WebView.setDataDirectorySuffix("asasfans_flutter_bilibili")
                profileConfigured = true
            } catch (_: IllegalStateException) {
                profileUnavailable = true
            }
        }
        super.onCreate(savedInstanceState)
        applyHighRefreshRate()
    }

    override fun onResume() {
        super.onResume()
        applyHighRefreshRate()
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        applyHighRefreshRate()
    }

    override fun onFlutterSurfaceViewCreated(flutterSurfaceView: FlutterSurfaceView) {
        super.onFlutterSurfaceViewCreated(flutterSurfaceView)
        this.flutterSurfaceView = flutterSurfaceView
        flutterSurfaceView.holder.addCallback(object : SurfaceHolder.Callback {
            override fun surfaceCreated(holder: SurfaceHolder) {
                applyHighRefreshRate()
            }

            override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
                applyHighRefreshRate()
            }

            override fun surfaceDestroyed(holder: SurfaceHolder) {}
        })
        applyHighRefreshRate()
    }

    /// Android leaves Flutter apps at the display's default 60Hz unless the
    /// app asks for more. Ask for the fastest mode that keeps the current
    /// resolution, through both the window and the Flutter surface: some
    /// devices honor only one of the two, and the system may still lower it
    /// for battery saver or OEM refresh-rate policies.
    private fun applyHighRefreshRate() {
        try {
            val mode = bestDisplayMode() ?: return
            applyWindowMode(mode)
            applySurfaceFrameRate(mode)
        } catch (_: Exception) {
            // A display that rejects the request keeps its own rate; this is
            // an optional enhancement and must never take the app down.
        }
    }

    private fun bestDisplayMode(): Display.Mode? {
        val currentDisplay = activityDisplay() ?: return null
        val current = currentDisplay.mode ?: return null
        // Never trade resolution for refresh rate: on devices that only
        // offer 120Hz at a lower resolution that is a heavier mode switch.
        return currentDisplay.supportedModes
            ?.filter {
                it.physicalWidth == current.physicalWidth &&
                    it.physicalHeight == current.physicalHeight
            }
            ?.maxByOrNull { it.refreshRate }
            ?: current
    }

    private fun activityDisplay(): Display? =
        if (Build.VERSION.SDK_INT >= 30) display else legacyDisplay()

    @Suppress("DEPRECATION")
    private fun legacyDisplay(): Display = windowManager.defaultDisplay

    private fun applyWindowMode(mode: Display.Mode) {
        val attrs = window.attributes
        var changed = false
        if (attrs.preferredDisplayModeId != mode.modeId) {
            attrs.preferredDisplayModeId = mode.modeId
            changed = true
        }
        if (attrs.preferredRefreshRate != mode.refreshRate) {
            attrs.preferredRefreshRate = mode.refreshRate
            changed = true
        }
        if (changed) window.attributes = attrs
    }

    private fun applySurfaceFrameRate(mode: Display.Mode) {
        if (Build.VERSION.SDK_INT < 30) return
        val surface = flutterSurfaceView?.holder?.surface ?: return
        if (!surface.isValid) return
        if (Build.VERSION.SDK_INT >= 36) {
            surface.setFrameRate(
                mode.refreshRate,
                Surface.FRAME_RATE_COMPATIBILITY_AT_LEAST,
                Surface.CHANGE_FRAME_RATE_ONLY_IF_SEAMLESS,
            )
        } else if (Build.VERSION.SDK_INT >= 31) {
            surface.setFrameRate(
                mode.refreshRate,
                Surface.FRAME_RATE_COMPATIBILITY_DEFAULT,
                Surface.CHANGE_FRAME_RATE_ONLY_IF_SEAMLESS,
            )
        } else {
            surface.setFrameRate(mode.refreshRate, Surface.FRAME_RATE_COMPATIBILITY_DEFAULT)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        FloatLyricsBridge.attach(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        returnEntry = ReturnEntryBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        bilibiliApp = BilibiliAppBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        appUpdate = AppUpdateBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        loginCookies = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "asasfans.next/bilibili_login_cookies").also { channel ->
            channel.setMethodCallHandler { call, result ->
                val available = !profileUnavailable && (Build.VERSION.SDK_INT >= 28 || packageName != "asasfans.next")
                if (call.method == "available") {
                    result.success(available)
                    return@setMethodCallHandler
                }
                // Never open the old production WebView store on API 24–27.
                // Development packages have an isolated application directory.
                if (!available) {
                    result.error("LOGIN_COOKIES", "Isolated login browser unavailable", null)
                    return@setMethodCallHandler
                }
                // This app's embedded browser store is reserved for Bilibili
                // login. Tools open externally and never share this WebView.
                val manager = CookieManager.getInstance()
                when (call.method) {
                    "stop" -> {
                        try {
                            val id = call.argument<Number>("webViewId")?.toLong()
                            val plugin = flutterEngine.plugins.get(WebViewFlutterPlugin::class.java) as? WebViewFlutterPlugin
                            val view = if (id == null) null else plugin?.instanceManager?.getInstance<WebView>(id)
                            if (view == null) {
                                result.error("LOGIN_COOKIES", "Login browser unavailable", null)
                            } else {
                                view.stopLoading()
                                result.success(true)
                            }
                        } catch (_: Exception) {
                            result.error("LOGIN_COOKIES", "Login browser stop failed", null)
                        }
                    }
                    "read" -> {
                        try {
                            val values = (manager.getCookie(navOrigin) ?: "").split(';').mapNotNull { part ->
                                val delimiter = part.indexOf('=')
                                if (delimiter < 1) return@mapNotNull null
                                val name = part.substring(0, delimiter).trim()
                                if (name !in allowedCookies) return@mapNotNull null
                                mapOf("name" to name, "value" to part.substring(delimiter + 1).trim())
                            }
                            result.success(values)
                        } catch (_: Exception) {
                            result.error("LOGIN_COOKIES", "Cookie access failed", null)
                        }
                    }
                    "clear" -> {
                        try {
                            manager.removeAllCookies {
                                try {
                                    manager.flush()
                                    WebStorage.getInstance().deleteAllData()
                                    if (!manager.hasCookies()) {
                                        WebStorage.getInstance().getOrigins { origins ->
                                            if (origins.isNullOrEmpty()) result.success(true)
                                            else result.error("LOGIN_COOKIES", "Browser storage cleanup incomplete", null)
                                        }
                                    } else result.error("LOGIN_COOKIES", "Cookie cleanup incomplete", null)
                                } catch (_: Exception) {
                                    result.error("LOGIN_COOKIES", "Cookie cleanup failed", null)
                                }
                            }
                        } catch (_: Exception) {
                            result.error("LOGIN_COOKIES", "Cookie cleanup failed", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        if (isFinishing) FloatLyricsBridge.detach()
        loginCookies?.setMethodCallHandler(null)
        loginCookies = null
        returnEntry?.dispose()
        returnEntry = null
        bilibiliApp?.dispose()
        bilibiliApp = null
        appUpdate?.dispose()
        appUpdate = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
