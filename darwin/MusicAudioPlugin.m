// Player registration is adapted from just_audio 0.10.6 (MIT).
// Copyright (c) 2019-2020 Ryan Heise and the project contributors.
// See third_party/just_audio-LICENSE.
#import "MusicAudioPlugin.h"
#import <just_audio/AudioPlayer.h>
#import <MediaToolbox/MediaToolbox.h>
#include <stdatomic.h>
#include <math.h>

// Levelling follows the radio's web player: a short-term RMS measured after
// the track gain is pulled toward -16 dB within +/- range dB, falling fast
// (0.45 s) and rising slowly (1.2 s), and held while the input is below -45 dB.
static const double kTargetDb = -16, kGateDb = -45;
static const double kAttack = 0.45, kRelease = 1.2;
// The web averages 0.38 of each new 166 ms reading into the RMS.
static const double kAverage = 0.38, kReading = 0.166;
// Its peak limiter after the levelling: -1.5 dB, 3 ms attack, 150 ms release.
static const double kLimit = 0.841395, kLimitAttack = 0.003, kLimitRelease = 0.15;

typedef struct {
    // Set by the player.
    _Atomic(float) gain;
    _Atomic(float) preGainDb;
    _Atomic(float) rangeDb;
    // Owned by the audio thread.
    AudioStreamBasicDescription format;
    double meanSquare;
    double level;
    double limit;
} MusicGain;

static void GainInit(MTAudioProcessingTapRef tap, void *clientInfo, void **storage) {
    *storage = clientInfo;
}

static void GainFinalize(MTAudioProcessingTapRef tap) {
    free(MTAudioProcessingTapGetStorage(tap));
}

static void GainPrepare(MTAudioProcessingTapRef tap, CMItemCount frames,
                        const AudioStreamBasicDescription *format) {
    ((MusicGain *)MTAudioProcessingTapGetStorage(tap))->format = *format;
}

static void GainUnprepare(MTAudioProcessingTapRef tap) {}

static inline double ReadSample(const AudioBuffer *buffer, UInt32 i, bool floating, UInt32 bits) {
    if (floating) return bits == 32 ? ((float *)buffer->mData)[i] : ((double *)buffer->mData)[i];
    return bits == 16 ? ((int16_t *)buffer->mData)[i] / 32768.0
                      : ((int32_t *)buffer->mData)[i] / 2147483648.0;
}

static inline void WriteSample(AudioBuffer *buffer, UInt32 i, double value, bool floating, UInt32 bits) {
    value = fmax(-1, fmin(1, value));
    if (floating && bits == 32) ((float *)buffer->mData)[i] = (float)value;
    else if (floating) ((double *)buffer->mData)[i] = value;
    else if (bits == 16) ((int16_t *)buffer->mData)[i] = (int16_t)fmin(INT16_MAX, value * 32768.0);
    else ((int32_t *)buffer->mData)[i] = (int32_t)fmin(INT32_MAX, value * 2147483648.0);
}

// The mean of the channels' powers, so opposite-phase channels do not cancel.
static double MeanSquare(const AudioBufferList *buffers, UInt32 frames, bool floating, UInt32 bits) {
    double energy = 0;
    UInt32 samples = 0;
    for (UInt32 b = 0; b < buffers->mNumberBuffers; b++) {
        const AudioBuffer *buffer = &buffers->mBuffers[b];
        UInt32 count = frames * buffer->mNumberChannels;
        samples += count;
        for (UInt32 i = 0; i < count; i++) {
            double sample = ReadSample(buffer, i, floating, bits);
            energy += sample * sample;
        }
    }
    return samples ? energy / samples : 0;
}

// The levelling gain after [seconds] more audio of mean square [power],
// measured before any gain.
static double NextLevel(MusicGain *state, double power, double seconds, double range) {
    double level = state->level;
    if (power <= 0) return level;
    double preDb = atomic_load_explicit(&state->preGainDb, memory_order_relaxed);
    double levelDb = 20 * log10(level);
    double instantDb = 10 * log10(power) + preDb;
    if (instantDb < kGateDb || instantDb + levelDb < kGateDb) return level;

    // The web averages after its levelling gain; a block of any length
    // weighs as much as the same time in 166 ms readings would.
    double levelled = power * pow(10, preDb / 10) * level * level;
    double weight = 1 - pow(1 - kAverage, seconds / kReading);
    state->meanSquare = state->meanSquare == 0 ? levelled
        : state->meanSquare + weight * (levelled - state->meanSquare);
    double averageDb = 10 * log10(state->meanSquare);
    double inputDb = averageDb - levelDb;
    if (averageDb < kGateDb || inputDb < kGateDb) return level;

    double wanted = pow(10, fmax(-range, fmin(range, kTargetDb - inputDb)) / 20);
    double tau = wanted < level ? kAttack : kRelease;
    return wanted + (level - wanted) * exp(-seconds / tau);
}

static void GainProcess(MTAudioProcessingTapRef tap, CMItemCount frames,
                        MTAudioProcessingTapFlags flags, AudioBufferList *buffers,
                        CMItemCount *framesOut, MTAudioProcessingTapFlags *flagsOut) {
    OSStatus status = MTAudioProcessingTapGetSourceAudio(
        tap, frames, buffers, flagsOut, NULL, framesOut);
    if (status != noErr) { *framesOut = 0; return; }
    UInt32 count = (UInt32)*framesOut;
    if (count == 0) return;
    MusicGain *state = MTAudioProcessingTapGetStorage(tap);
    bool floating = state->format.mFormatFlags & kAudioFormatFlagIsFloat;
    UInt32 bits = state->format.mBitsPerChannel;
    if (floating ? (bits != 32 && bits != 64) :
        (!(state->format.mFormatFlags & kAudioFormatFlagIsSignedInteger) ||
         (bits != 16 && bits != 32))) return;

    double gain = atomic_load_explicit(&state->gain, memory_order_relaxed);
    double range = atomic_load_explicit(&state->rangeDb, memory_order_relaxed);
    double rate = state->format.mSampleRate;
    double from = state->level;
    if (range > 0) {
        state->level = NextLevel(state, MeanSquare(buffers, count, floating, bits),
                                 count / rate, range);
    } else {
        state->meanSquare = 0;
        state->level = 1;
        state->limit = 1;
    }
    if (gain == 1 && from == 1 && state->level == 1) return;

    // Ramp the levelling gain across the block, the same for every channel,
    // whether the channels are interleaved or not.
    double step = (state->level - from) / count;
    double attack = 1 - exp(-1 / (kLimitAttack * rate));
    double release = 1 - exp(-1 / (kLimitRelease * rate));
    for (UInt32 frame = 0; frame < count; frame++) {
        double scale = gain * (from + (frame + 1) * step);
        if (range > 0) {
            double peak = 0;
            for (UInt32 b = 0; b < buffers->mNumberBuffers; b++) {
                const AudioBuffer *buffer = &buffers->mBuffers[b];
                for (UInt32 c = 0; c < buffer->mNumberChannels; c++) {
                    UInt32 i = frame * buffer->mNumberChannels + c;
                    peak = fmax(peak, fabs(ReadSample(buffer, i, floating, bits) * scale));
                }
            }
            double wanted = peak > kLimit ? kLimit / peak : 1;
            state->limit += (wanted - state->limit) * (wanted < state->limit ? attack : release);
            scale *= state->limit;
        }
        for (UInt32 b = 0; b < buffers->mNumberBuffers; b++) {
            AudioBuffer *buffer = &buffers->mBuffers[b];
            for (UInt32 c = 0; c < buffer->mNumberChannels; c++) {
                UInt32 i = frame * buffer->mNumberChannels + c;
                WriteSample(buffer, i, ReadSample(buffer, i, floating, bits) * scale, floating, bits);
            }
        }
    }
}

// The per-player method channel remains owned by just_audio.
@interface AudioPlayer (MusicMethods)
- (void)handleMethodCall:(FlutterMethodCall *)call result:(FlutterResult)result;
- (void)updatePosition;
- (void)broadcastPlaybackEvent;
- (void)onComplete:(NSNotification *)notification;
@end

@interface MusicGainPlayer : AudioPlayer
@property(nonatomic) float preGainDb;
@property(nonatomic) float rangeDb;
@end

@implementation MusicGainPlayer {
    float _extraGain;
    BOOL _advancing;
}

// Each item carries its own tap, so every song and every part of a replay
// starts levelling afresh, as the web player does on each load.
- (FlutterError *)applyGainToItem:(AVPlayerItem *)item {
    MTAudioProcessingTapRef tap = item.audioMix.inputParameters.firstObject.audioTapProcessor;
    if (tap) {
        MusicGain *state = MTAudioProcessingTapGetStorage(tap);
        atomic_store_explicit(&state->gain, _extraGain, memory_order_relaxed);
        atomic_store_explicit(&state->preGainDb, _preGainDb, memory_order_relaxed);
        atomic_store_explicit(&state->rangeDb, _rangeDb, memory_order_relaxed);
        return nil;
    }
    if (_extraGain <= 1 && _rangeDb == 0) return nil;
    AVAssetTrack *track = [item.asset tracksWithMediaType:AVMediaTypeAudio].firstObject;
    if (!track) {
        return [FlutterError errorWithCode:@"music_gain" message:@"无法读取音频轨道" details:nil];
    }
    MusicGain *gain = calloc(1, sizeof(MusicGain));
    atomic_init(&gain->gain, _extraGain);
    atomic_init(&gain->preGainDb, _preGainDb);
    atomic_init(&gain->rangeDb, _rangeDb);
    gain->level = 1;
    gain->limit = 1;
    MTAudioProcessingTapCallbacks callbacks = {
        kMTAudioProcessingTapCallbacksVersion_0, gain,
        GainInit, GainFinalize, GainPrepare, GainUnprepare, GainProcess
    };
    OSStatus status = MTAudioProcessingTapCreate(
        kCFAllocatorDefault, &callbacks, kMTAudioProcessingTapCreationFlag_PostEffects, &tap);
    if (status != noErr) {
        free(gain);
        return [FlutterError errorWithCode:@"music_gain" message:@"无法调整音频增益" details:@(status)];
    }
    AVMutableAudioMixInputParameters *input =
        [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
    input.audioTapProcessor = tap;
    CFRelease(tap);
    AVMutableAudioMix *mix = [AVMutableAudioMix audioMix];
    mix.inputParameters = @[input];
    item.audioMix = mix;
    return nil;
}

- (void)handleMethodCall:(FlutterMethodCall *)call result:(FlutterResult)result {
    if ([call.method isEqualToString:@"load"]) {
        // The new song's settings follow its load.
        _extraGain = 1;
        _rangeDb = 0;
    }
    if (![call.method isEqualToString:@"setVolume"]) {
        [super handleMethodCall:call result:result];
        return;
    }
    double volume = [call.arguments[@"volume"] doubleValue];
    _extraGain = MAX(1, volume);
    for (AVPlayerItem *item in self.player.items) {
        if (item.status != AVPlayerItemStatusReadyToPlay) continue;
        FlutterError *error = [self applyGainToItem:item];
        if (error) { result(error); return; }
    }
    // AVPlayer.volume is restricted to 0..1; the tap handles the extra gain.
    NSMutableDictionary *arguments = [call.arguments mutableCopy];
    arguments[@"volume"] = @(MIN(1, volume));
    [super handleMethodCall:[FlutterMethodCall methodCallWithMethodName:@"setVolume" arguments:arguments]
                    result:result];
}

// AVQueuePlayer readies the later parts of a replay while the first plays,
// and seeks put earlier ones back; each gets its tap once ready.
- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object
                        change:(NSDictionary *)change context:(void *)context {
    [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
    AVPlayerItem *item;
    if ([keyPath isEqualToString:@"status"]) item = object;
    else if ([keyPath isEqualToString:@"currentItem"]) item = self.player.currentItem;
    else return;
    if (item.status == AVPlayerItemStatusReadyToPlay) {
        FlutterError *error = [self applyGainToItem:item];
        if (error) NSLog(@"Music gain: %@", error.message);
    }
}

// When a part ends, just_audio moves to the next index but reports the
// ended part's last position with it; report the new part's instead.
- (void)onComplete:(NSNotification *)notification {
    _advancing = YES;
    [super onComplete:notification];
    _advancing = NO;
}

- (void)broadcastPlaybackEvent {
    if (_advancing) [self updatePosition];
    [super broadcastPlaybackEvent];
}
@end

@implementation MusicAudioPlugin {
    NSObject<FlutterPluginRegistrar> *_registrar;
    NSMutableDictionary<NSString *, MusicGainPlayer *> *_players;
}

+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar {
    FlutterMethodChannel *channel = [FlutterMethodChannel
        methodChannelWithName:@"com.ryanheise.just_audio.methods"
        binaryMessenger:registrar.messenger];
    MusicAudioPlugin *instance = [[self alloc] init];
    instance->_registrar = registrar;
    instance->_players = [NSMutableDictionary dictionary];
    [registrar addMethodCallDelegate:instance channel:channel];
    FlutterMethodChannel *loudness = [FlutterMethodChannel
        methodChannelWithName:@"asasfans.next/music_loudness"
        binaryMessenger:registrar.messenger];
    [registrar addMethodCallDelegate:instance channel:loudness];
}

- (void)handleMethodCall:(FlutterMethodCall *)call result:(FlutterResult)result {
    NSDictionary *args = call.arguments;
    NSString *playerId = args[@"id"];
    if ([call.method isEqualToString:@"configure"]) {
        // Takes effect with the next setVolume, which the app sends next.
        for (MusicGainPlayer *player in _players.allValues) {
            player.preGainDb = [args[@"gain"] floatValue];
            player.rangeDb = [args[@"range"] floatValue];
        }
        result(@YES);
    } else if ([call.method isEqualToString:@"init"]) {
        if (_players[playerId]) {
            result([FlutterError errorWithCode:@"error" message:@"Platform player already exists" details:nil]);
            return;
        }
        _players[playerId] = [[MusicGainPlayer alloc]
            initWithRegistrar:_registrar playerId:playerId
            loadConfiguration:args[@"audioLoadConfiguration"]
            useLazyPreparation:[args[@"useLazyPreparation"] boolValue]];
        result(nil);
    } else if ([call.method isEqualToString:@"disposePlayer"]) {
        [_players[playerId] dispose:NO];
        [_players removeObjectForKey:playerId];
        result(@{});
    } else if ([call.method isEqualToString:@"disposeAllPlayers"]) {
        for (MusicGainPlayer *player in _players.allValues) [player dispose:NO];
        [_players removeAllObjects];
        result(@{});
    } else {
        result(FlutterMethodNotImplemented);
    }
}

- (void)dealloc {
    for (MusicGainPlayer *player in _players.allValues) [player dispose:YES];
}
@end
