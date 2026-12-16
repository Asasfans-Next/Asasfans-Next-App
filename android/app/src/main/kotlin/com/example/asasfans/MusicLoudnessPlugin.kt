package com.example.asasfans

import android.annotation.TargetApi
import android.media.audiofx.AudioEffect
import android.media.audiofx.DynamicsProcessing
import android.os.Build
import android.util.Log
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel

/// Levels the radio's audio session toward the web player's -16 dB RMS.
/// Measuring the session's audio would need RECORD_AUDIO, so a slow
/// compressor with the web's target, range and timing stands in for its
/// gain control. Lives with the engine, which outlasts the activity while
/// the radio plays in the background.
class MusicLoudnessPlugin : FlutterPlugin {
    private lateinit var channel: MethodChannel
    private var processor: DynamicsProcessing? = null
    private var session = 0

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, "asasfans.next/music_loudness")
        channel.setMethodCallHandler { call, result ->
            if (call.method != "configure") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val range = call.argument<Int>("range")!!
            result.success(
                Build.VERSION.SDK_INT >= 28 && configure(
                    if (range > 0) call.argument<Int>("session")!! else 0,
                    range.toFloat(),
                    call.argument<Double>("gain")!!.toFloat(),
                    call.argument<Double>("boost")!!.toFloat(),
                )
            )
        }
    }

    /// Whether the session [id] is levelled within [range] dB. The processor
    /// takes over the track volume and applies it after itself, so [gain],
    /// the track's own gain, and [boost], the app volume above 60%, are
    /// applied here.
    @TargetApi(28)
    private fun configure(id: Int, range: Float, gain: Float, boost: Float): Boolean {
        if (id != session) {
            processor?.release()
            processor = if (id > 0) create(id) else null
            session = id
        }
        val processor = processor ?: return false
        // The input gain lifts the audio by up to [range] dB; above -16 dB the
        // compressor holds it near the target, and below -45 dB, before the
        // lift, the expander takes the lift away again.
        processor.setInputGainAllChannelsTo(gain + range)
        processor.setMbcBandAllChannelsTo(
            0,
            DynamicsProcessing.MbcBand(
                true, 20000f, 450f, 1200f, 10f, -16f, 3f, -45f + range, 2f, 0f, boost,
            ),
        )
        return true
    }

    @TargetApi(28)
    private fun create(id: Int): DynamicsProcessing? {
        val config = DynamicsProcessing.Config.Builder(
            DynamicsProcessing.VARIANT_FAVOR_FREQUENCY_RESOLUTION, 2,
            false, 0, true, 1, false, 0, true,
        ).setLimiterAllChannelsTo(
            // The web player's limiter: -1.5 dB, 3 ms attack, 150 ms release.
            DynamicsProcessing.Limiter(true, true, 0, 3f, 150f, 12f, -1.5f, 0f),
        ).build()
        var created: DynamicsProcessing? = null
        return try {
            created = DynamicsProcessing(0, id, config)
            check(created.setEnabled(true) == AudioEffect.SUCCESS)
            created
        } catch (error: RuntimeException) {
            // The effect is optional on a device; the app then plays with the
            // track gain alone, as before.
            created?.release()
            Log.w("MusicLoudness", "Dynamics processing unavailable", error)
            null
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        processor?.release()
        processor = null
        session = 0
    }
}
