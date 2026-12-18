// Player registration is adapted from just_audio 0.10.6 (MIT).
// Copyright (c) 2019-2020 Ryan Heise and the project contributors.
// See third_party/just_audio-LICENSE.
#import "MusicAudioPlugin.h"
#import <just_audio/AudioPlayer.h>
#import <MediaToolbox/MediaToolbox.h>
#include <stdatomic.h>
#include <math.h>

// Measure pre-AGC energy in short windows, independently of the player's volume.
static const double kTargetDb = -16, kGateDb = -45;
static const double kAttack = 0.008, kRelease = 1.2;
static const double kLimit = 0.841395, kLimitRelease = 0.15;

// A load can contain several replay parts. Each tap owns its format but
// picks up the previous part's envelope when it starts rendering.
typedef struct {
    _Atomic(double) meanSquare, level, limit;
} MusicEnvelope;

typedef struct {
    CFTypeRef owner;
    MusicEnvelope *shared;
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
    MusicGain *state = MTAudioProcessingTapGetStorage(tap);
    CFRelease(state->owner);
    free(state);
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
static double MeanSquare(const AudioBufferList *buffers, UInt32 start, UInt32 frames, bool floating, UInt32 bits) {
    double energy = 0;
    UInt32 samples = 0;
    for (UInt32 b = 0; b < buffers->mNumberBuffers; b++) {
        const AudioBuffer *buffer = &buffers->mBuffers[b];
        UInt32 count = frames * buffer->mNumberChannels;
        samples += count;
        for (UInt32 i = 0; i < count; i++) {
            double sample = ReadSample(buffer, start * buffer->mNumberChannels + i, floating, bits);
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
    power *= pow(10, preDb / 10);
    if (10 * log10(power) < kGateDb) return level;
    double previous = state->meanSquare > 0 ? state->meanSquare : power;
    state->meanSquare = power + (previous - power) * exp(-seconds / 0.35);
    bool fast = power > previous * 16;
    if (fast) state->meanSquare = fmax(state->meanSquare, power * 0.85);
    double inputDb = 10 * log10(fast ? power : state->meanSquare);
    double wanted = pow(10, fmax(-range, fmin(range, kTargetDb - inputDb)) / 20);
    bool urgent = fast || state->meanSquare * level * level > 0.0631;
    double tau = wanted >= level ? kRelease : (urgent ? kAttack : 0.15);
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
    state->meanSquare = atomic_load_explicit(&state->shared->meanSquare, memory_order_relaxed);
    state->level = atomic_load_explicit(&state->shared->level, memory_order_relaxed);
    state->limit = atomic_load_explicit(&state->shared->limit, memory_order_relaxed);
    // AVFoundation varies callback sizes. Keep the same 128-frame control
    // window for a 512-frame callback and a long block after a seek.
    double recover = exp(-1 / (kLimitRelease * rate));
    for (UInt32 start = 0; start < count; start += 128) {
        UInt32 length = count - start < 128 ? count - start : 128;
        double from = state->level;
        if (range > 0) {
            double power = MeanSquare(buffers, start, length, floating, bits);
            state->level = NextLevel(state, power, length / rate, range);
        } else {
            state->meanSquare = 0;
            state->level = 1;
        }
        double step = (state->level - from) / length;
        for (UInt32 frame = start; frame < start + length; frame++) {
            double scale = gain * (from + (frame - start + 1) * step);
            double peak = 0;
            for (UInt32 b = 0; b < buffers->mNumberBuffers; b++) {
                const AudioBuffer *buffer = &buffers->mBuffers[b];
                for (UInt32 c = 0; c < buffer->mNumberChannels; c++) {
                    UInt32 i = frame * buffer->mNumberChannels + c;
                    peak = fmax(peak, fabs(ReadSample(buffer, i, floating, bits) * scale));
                }
            }
            // Protect the very first transient, even when only the volume
            // boost is enabled. One envelope preserves the stereo image.
            double next = 1 + (state->limit - 1) * recover;
            state->limit = peak * next > kLimit ? kLimit / peak : next;
            scale *= state->limit;
            for (UInt32 b = 0; b < buffers->mNumberBuffers; b++) {
                AudioBuffer *buffer = &buffers->mBuffers[b];
                for (UInt32 c = 0; c < buffer->mNumberChannels; c++) {
                    UInt32 i = frame * buffer->mNumberChannels + c;
                    WriteSample(buffer, i, ReadSample(buffer, i, floating, bits) * scale, floating, bits);
                }
            }
        }
    }
    atomic_store_explicit(&state->shared->meanSquare, state->meanSquare, memory_order_relaxed);
    atomic_store_explicit(&state->shared->level, state->level, memory_order_relaxed);
    atomic_store_explicit(&state->shared->limit, state->limit, memory_order_relaxed);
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
    NSMutableData *_envelope;
}

- (FlutterError *)applyGainToItem:(AVPlayerItem *)item {
    if (_extraGain == 0) return nil;
    MTAudioProcessingTapRef tap = item.audioMix.inputParameters.firstObject.audioTapProcessor;
    if (tap) {
        MusicGain *state = MTAudioProcessingTapGetStorage(tap);
        atomic_store_explicit(&state->gain, _extraGain, memory_order_relaxed);
        atomic_store_explicit(&state->preGainDb, _preGainDb, memory_order_relaxed);
        atomic_store_explicit(&state->rangeDb, _rangeDb, memory_order_relaxed);
        return nil;
    }
    AVAssetTrack *track = [item.asset tracksWithMediaType:AVMediaTypeAudio].firstObject;
    if (!track) {
        return [FlutterError errorWithCode:@"music_gain" message:@"无法读取音频轨道" details:nil];
    }
    MusicGain *gain = calloc(1, sizeof(MusicGain));
    atomic_init(&gain->gain, _extraGain);
    atomic_init(&gain->preGainDb, _preGainDb);
    atomic_init(&gain->rangeDb, _rangeDb);
    if (!_envelope) {
        _envelope = [NSMutableData dataWithLength:sizeof(MusicEnvelope)];
        MusicEnvelope *initial = _envelope.mutableBytes;
        atomic_init(&initial->meanSquare, 0);
        atomic_init(&initial->level, 1);
        atomic_init(&initial->limit, 1);
    }
    gain->owner = CFBridgingRetain(_envelope);
    gain->shared = _envelope.mutableBytes;
    MTAudioProcessingTapCallbacks callbacks = {
        kMTAudioProcessingTapCallbacksVersion_0, gain,
        GainInit, GainFinalize, GainPrepare, GainUnprepare, GainProcess
    };
    OSStatus status = MTAudioProcessingTapCreate(
        kCFAllocatorDefault, &callbacks, kMTAudioProcessingTapCreationFlag_PostEffects, &tap);
    if (status != noErr) {
        CFRelease(gain->owner);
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
        _envelope = nil;
        _extraGain = 0;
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
