package com.ryanheise.just_audio;

import android.content.Context;
import androidx.media3.common.C;
import androidx.media3.common.audio.AudioProcessor;
import androidx.media3.common.audio.BaseAudioProcessor;
import androidx.media3.exoplayer.DefaultRenderersFactory;
import androidx.media3.exoplayer.audio.AudioSink;
import androidx.media3.exoplayer.audio.DefaultAudioSink;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodChannel;
import java.nio.ByteBuffer;

/** The radio plays one source at a time, including when started by a media key. */
final class MusicRenderers extends DefaultRenderersFactory {
    private static volatile MusicLevel.Settings settings = new MusicLevel.Settings(0, 0, 1, 0);

    MusicRenderers(Context context) {
        super(context);
    }

    static void attach(BinaryMessenger messenger) {
        new MethodChannel(messenger, "asasfans.next/music_loudness").setMethodCallHandler((call, result) -> {
            if (!"configure".equals(call.method)) {
                result.notImplemented();
                return;
            }
            settings = new MusicLevel.Settings(call.<Double>argument("gain"),
                call.<Integer>argument("range"), call.<Double>argument("boost"),
                call.<Integer>argument("generation"));
            result.success(null);
        });
    }

    @Override
    protected AudioSink buildAudioSink(Context context, boolean enableFloatOutput, boolean playbackParams) {
        return new DefaultAudioSink.Builder(context)
            .setEnableFloatOutput(false)
            .setEnableAudioTrackPlaybackParams(playbackParams)
            .setAudioProcessors(new AudioProcessor[] {new RadioProcessor()})
            .build();
    }

    private static final class RadioProcessor extends BaseAudioProcessor {
        private final MusicLevel level = new MusicLevel();

        @Override
        protected AudioFormat onConfigure(AudioFormat format) {
            return format.encoding == C.ENCODING_PCM_16BIT ? format : AudioFormat.NOT_SET;
        }

        @Override
        public void queueInput(ByteBuffer input) {
            ByteBuffer output = replaceOutputBuffer(input.remaining());
            level.process(input, output, inputAudioFormat.channelCount, inputAudioFormat.sampleRate, settings);
            output.flip();
        }
    }
}
