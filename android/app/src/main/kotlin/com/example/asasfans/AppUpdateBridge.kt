package com.example.asasfans

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/// Installs a downloaded release APK over this app through a PackageInstaller
/// session. The system shows its own confirmation, and the first time asks the
/// user to allow installs from this app. Only the production package offers
/// it: a development build would install the release as a second app.
class AppUpdateBridge(
    private val activity: Activity,
    messenger: BinaryMessenger,
) {
    companion object {
        private const val PRODUCTION = "asasfans.next"
    }

    private val channel = MethodChannel(messenger, "asasfans.next/app_update")
    private val action = "${activity.packageName}.APP_UPDATE_STATUS"

    /// The install the Dart side is waiting on; answered with true once
    /// installed, false when the user declined, or an error.
    private var pending: MethodChannel.Result? = null

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
                PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                    val confirm = if (Build.VERSION.SDK_INT >= 33) {
                        intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                    } else {
                        @Suppress("DEPRECATION")
                        intent.getParcelableExtra(Intent.EXTRA_INTENT)
                    }
                    try {
                        activity.startActivity(confirm ?: return finish(error = "no confirmation"))
                    } catch (e: Exception) {
                        finish(error = e.message ?: "confirmation unavailable")
                    }
                }
                PackageInstaller.STATUS_SUCCESS -> finish(installed = true)
                PackageInstaller.STATUS_FAILURE_ABORTED -> finish(installed = false)
                else -> finish(
                    error = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: "status $status",
                )
            }
        }
    }

    init {
        val filter = IntentFilter(action)
        if (Build.VERSION.SDK_INT >= 33) {
            activity.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            activity.registerReceiver(receiver, filter)
        }
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "available" -> result.success(activity.packageName == PRODUCTION)
                "install" -> install(call.argument<String>("path"), result)
                else -> result.notImplemented()
            }
        }
    }

    private fun install(path: String?, result: MethodChannel.Result) {
        if (activity.packageName != PRODUCTION || path == null) {
            result.error("APP_UPDATE", "unavailable", null)
            return
        }
        if (pending != null) {
            result.error("APP_UPDATE", "busy", null)
            return
        }
        pending = result
        val file = File(path)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
        val sender = PendingIntent.getBroadcast(
            activity,
            0,
            Intent(action).setPackage(activity.packageName),
            flags,
        ).intentSender
        Thread {
            try {
                val installer = activity.packageManager.packageInstaller
                val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
                // The session takes only an APK of this very package.
                params.setAppPackageName(activity.packageName)
                val id = installer.createSession(params)
                installer.openSession(id).use { session ->
                    file.inputStream().use { input ->
                        session.openWrite("base.apk", 0, file.length()).use { output ->
                            input.copyTo(output)
                            session.fsync(output)
                        }
                    }
                    session.commit(sender)
                }
            } catch (e: Exception) {
                activity.runOnUiThread { finish(error = e.message ?: "install failed") }
            }
        }.start()
    }

    private fun finish(installed: Boolean = false, error: String? = null) {
        val result = pending ?: return
        pending = null
        if (error != null) result.error("APP_UPDATE", error, null) else result.success(installed)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        try {
            activity.unregisterReceiver(receiver)
        } catch (_: IllegalArgumentException) {
            // Never registered.
        }
        finish(error = "closed")
    }
}
