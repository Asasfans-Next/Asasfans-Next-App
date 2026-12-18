package com.ryanheise.just_audio;

import java.nio.ByteBuffer;

/** Linked PCM16 gain, before AudioTrack volume and independent of device effects. */
final class MusicLevel {
    static final class Settings {
        final double powerGain;
        final int range;
        final double boost;
        final int generation;

        Settings(double preDb, int range, double boost, int generation) {
            this.powerGain = Math.pow(10, preDb / 10);
            this.range = range;
            this.boost = boost;
            this.generation = generation;
        }
    }

    private int generation = -1;
    private double power;
    private double gain = 1;
    private double limit = 1;

    void process(ByteBuffer input, ByteBuffer output, int channels, int rate, Settings config) {
        if (config.generation != generation) {
            generation = config.generation;
            power = 0;
            gain = limit = 1;
        }
        double recover = Math.exp(-1 / (rate * 0.15));
        int stride = channels * 2;
        while (input.remaining() >= stride) {
            int count = Math.min(128, input.remaining() / stride);
            int end = input.position() + count * stride;
            double sum = 0;
            for (int i = input.position(); i < end; i += 2) {
                double sample = input.getShort(i) / 32768.0;
                sum += sample * sample;
            }
            double from = gain;
            double instant = sum * config.powerGain / (count * channels);
            if (config.range == 0) {
                power = 0;
                gain = 1;
            } else if (instant >= 0.0000316227766) {
                double previous = power > 0 ? power : instant;
                double seconds = (double) count / rate;
                power = instant + (previous - instant) * Math.exp(-seconds / 0.35);
                boolean fast = instant > previous * 16;
                if (fast) power = Math.max(power, instant * 0.85);
                double db = -16 - 10 * Math.log10(fast ? instant : power);
                double wanted = Math.pow(10, Math.max(-config.range, Math.min(config.range, db)) / 20);
                boolean urgent = fast || power * from * from > 0.0631;
                double tau = wanted >= from ? 1.2 : (urgent ? 0.008 : 0.15);
                gain = wanted + (from - wanted) * Math.exp(-seconds / tau);
            }
            for (int frame = 1; frame <= count; frame++) {
                double scale = config.boost * (from + (gain - from) * frame / count);
                double peak = 0;
                for (int c = 0; c < channels; c++) {
                    peak = Math.max(peak, Math.abs(input.getShort(input.position() + 2 * c) * scale));
                }
                double next = 1 + (limit - 1) * recover;
                limit = peak * next > 27570 ? 27570 / peak : next;
                for (int c = 0; c < channels; c++) {
                    output.putShort((short) Math.round(input.getShort() * scale * limit));
                }
            }
        }
    }
}
