#import "TGOnegramPitchShifter.h"

#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <math.h>
#import <stdlib.h>
#import <string.h>

#import "TGOnegramSettings.h"

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
#import <MediaToolbox/MediaToolbox.h>

static const int TGOnegramPitchWindow = 2048;
static const int TGOnegramPitchBufferLength = 4096;
static const int TGOnegramPitchMaximumChannels = 8;

typedef struct
{
    float ratio;
    bool active;
    int channels;
    int writeIndex;
    float phase;
    float *buffers[TGOnegramPitchMaximumChannels];
} TGOnegramPitchState;

typedef OSStatus (*TGOnegramTapCreateFunction)(CFAllocatorRef, const MTAudioProcessingTapCallbacks *, MTAudioProcessingTapCreationFlags, MTAudioProcessingTapRef *);
typedef void *(*TGOnegramTapGetStorageFunction)(MTAudioProcessingTapRef);
typedef OSStatus (*TGOnegramTapGetSourceAudioFunction)(MTAudioProcessingTapRef, CMItemCount, AudioBufferList *, MTAudioProcessingTapFlags *, CMTimeRange *, CMItemCount *);

static TGOnegramTapCreateFunction TGOnegramTapCreate = NULL;
static TGOnegramTapGetStorageFunction TGOnegramTapGetStorage = NULL;
static TGOnegramTapGetSourceAudioFunction TGOnegramTapGetSourceAudio = NULL;

static void TGOnegramPitchLoadFunctions(void)
{
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        void *handle = dlopen("/System/Library/Frameworks/MediaToolbox.framework/MediaToolbox", RTLD_LAZY);
        if (handle == NULL)
            return;
        TGOnegramTapCreate = (TGOnegramTapCreateFunction)dlsym(handle, "MTAudioProcessingTapCreate");
        TGOnegramTapGetStorage = (TGOnegramTapGetStorageFunction)dlsym(handle, "MTAudioProcessingTapGetStorage");
        TGOnegramTapGetSourceAudio = (TGOnegramTapGetSourceAudioFunction)dlsym(handle, "MTAudioProcessingTapGetSourceAudio");
    });
}

static void TGOnegramPitchInit(MTAudioProcessingTapRef __unused tap, void *clientInfo, void **tapStorageOut)
{
    TGOnegramPitchState *state = (TGOnegramPitchState *)calloc(1, sizeof(TGOnegramPitchState));
    if (state != NULL)
        state->ratio = clientInfo != NULL ? *(float *)clientInfo : 1.0f;
    if (clientInfo != NULL)
        free(clientInfo);
    *tapStorageOut = state;
}

static void TGOnegramPitchFreeBuffers(TGOnegramPitchState *state)
{
    for (int channel = 0; channel < TGOnegramPitchMaximumChannels; channel++)
    {
        if (state->buffers[channel] != NULL)
        {
            free(state->buffers[channel]);
            state->buffers[channel] = NULL;
        }
    }
    state->channels = 0;
}

static void TGOnegramPitchFinalize(MTAudioProcessingTapRef tap)
{
    TGOnegramPitchState *state = (TGOnegramPitchState *)TGOnegramTapGetStorage(tap);
    if (state == NULL)
        return;
    TGOnegramPitchFreeBuffers(state);
    free(state);
}

static void TGOnegramPitchPrepare(MTAudioProcessingTapRef tap, CMItemCount __unused maxFrames, const AudioStreamBasicDescription *format)
{
    TGOnegramPitchState *state = (TGOnegramPitchState *)TGOnegramTapGetStorage(tap);
    if (state == NULL)
        return;
    TGOnegramPitchFreeBuffers(state);
    bool isFloat = (format->mFormatFlags & kAudioFormatFlagIsFloat) != 0 && format->mBitsPerChannel == 32;
    bool nonInterleaved = (format->mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0;
    int channels = (int)format->mChannelsPerFrame;
    state->active = isFloat && nonInterleaved && channels > 0 && channels <= TGOnegramPitchMaximumChannels && fabsf(state->ratio - 1.0f) > 0.0001f;
    if (!state->active)
        return;
    for (int channel = 0; channel < channels; channel++)
    {
        state->buffers[channel] = (float *)calloc(TGOnegramPitchBufferLength, sizeof(float));
        if (state->buffers[channel] == NULL)
        {
            TGOnegramPitchFreeBuffers(state);
            state->active = false;
            return;
        }
    }
    state->channels = channels;
    state->writeIndex = 0;
    state->phase = 0.0f;
}

static void TGOnegramPitchUnprepare(MTAudioProcessingTapRef tap)
{
    TGOnegramPitchState *state = (TGOnegramPitchState *)TGOnegramTapGetStorage(tap);
    if (state != NULL)
    {
        TGOnegramPitchFreeBuffers(state);
        state->active = false;
    }
}

static inline float TGOnegramPitchRead(const float *buffer, float position)
{
    while (position < 0.0f)
        position += (float)TGOnegramPitchBufferLength;
    int index = (int)position;
    float fraction = position - (float)index;
    float first = buffer[index % TGOnegramPitchBufferLength];
    float second = buffer[(index + 1) % TGOnegramPitchBufferLength];
    return first + (second - first) * fraction;
}

static void TGOnegramPitchProcess(MTAudioProcessingTapRef tap, CMItemCount numberFrames, MTAudioProcessingTapFlags __unused flags, AudioBufferList *bufferListInOut, CMItemCount *numberFramesOut, MTAudioProcessingTapFlags *flagsOut)
{
    OSStatus status = TGOnegramTapGetSourceAudio(tap, numberFrames, bufferListInOut, flagsOut, NULL, numberFramesOut);
    if (status != noErr)
        return;
    TGOnegramPitchState *state = (TGOnegramPitchState *)TGOnegramTapGetStorage(tap);
    if (state == NULL || !state->active)
        return;
    int channels = MIN(state->channels, (int)bufferListInOut->mNumberBuffers);
    CMItemCount frames = *numberFramesOut;
    float increment = (1.0f - state->ratio) / (float)TGOnegramPitchWindow;
    int startIndex = state->writeIndex;
    float startPhase = state->phase;
    int writeIndex = startIndex;
    float phase = startPhase;
    for (int channel = 0; channel < channels; channel++)
    {
        float *samples = (float *)bufferListInOut->mBuffers[channel].mData;
        float *buffer = state->buffers[channel];
        if (samples == NULL || buffer == NULL)
            continue;
        writeIndex = startIndex;
        phase = startPhase;
        for (CMItemCount frame = 0; frame < frames; frame++)
        {
            buffer[writeIndex] = samples[frame];
            float secondPhase = phase + 0.5f;
            if (secondPhase >= 1.0f)
                secondPhase -= 1.0f;
            float firstDelay = phase * (float)TGOnegramPitchWindow;
            float secondDelay = secondPhase * (float)TGOnegramPitchWindow;
            float firstGain = sinf((float)M_PI * phase);
            float secondGain = sinf((float)M_PI * secondPhase);
            firstGain *= firstGain;
            secondGain *= secondGain;
            float first = TGOnegramPitchRead(buffer, (float)writeIndex - firstDelay - 1.0f);
            float second = TGOnegramPitchRead(buffer, (float)writeIndex - secondDelay - 1.0f);
            samples[frame] = first * firstGain + second * secondGain;
            writeIndex = (writeIndex + 1) % TGOnegramPitchBufferLength;
            phase += increment;
            if (phase >= 1.0f)
                phase -= 1.0f;
            else if (phase < 0.0f)
                phase += 1.0f;
        }
    }
    state->writeIndex = writeIndex;
    state->phase = phase;
}

static char TGOnegramPitchItemKey;
#endif


@implementation TGOnegramPitchShifter

+ (bool)isAvailable
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
    if (NSClassFromString(@"AVMutableAudioMix") == nil || ![AVMutableAudioMixInputParameters instancesRespondToSelector:NSSelectorFromString(@"setAudioTapProcessor:")])
        return false;
    TGOnegramPitchLoadFunctions();
    return TGOnegramTapCreate != NULL && TGOnegramTapGetStorage != NULL && TGOnegramTapGetSourceAudio != NULL;
#else
    return false;
#endif
}

+ (void)applyCurrentPitchToPlayerItem:(AVPlayerItem *)item
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
    if (item == nil || ![self isAvailable])
        return;
    NSInteger semitones = [TGOnegramSettings integerForKey:TGOnegramSettingPlayerPitch];
    NSNumber *applied = objc_getAssociatedObject(item, &TGOnegramPitchItemKey);
    if (applied != nil && [applied integerValue] == semitones)
        return;
    if (applied == nil && semitones == 0)
        return;
    objc_setAssociatedObject(item, &TGOnegramPitchItemKey, @(semitones), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (semitones == 0)
    {
        item.audioMix = nil;
        return;
    }
    NSArray *tracks = [item.asset tracksWithMediaType:AVMediaTypeAudio];
    if (tracks.count == 0)
        return;
    NSMutableArray *parameters = [[NSMutableArray alloc] init];
    for (AVAssetTrack *track in tracks)
    {
        float *ratio = (float *)malloc(sizeof(float));
        if (ratio == NULL)
            continue;
        *ratio = powf(2.0f, (float)semitones / 12.0f);
        MTAudioProcessingTapCallbacks callbacks;
        memset(&callbacks, 0, sizeof(callbacks));
        callbacks.version = kMTAudioProcessingTapCallbacksVersion_0;
        callbacks.clientInfo = ratio;
        callbacks.init = TGOnegramPitchInit;
        callbacks.finalize = TGOnegramPitchFinalize;
        callbacks.prepare = TGOnegramPitchPrepare;
        callbacks.unprepare = TGOnegramPitchUnprepare;
        callbacks.process = TGOnegramPitchProcess;
        MTAudioProcessingTapRef tap = NULL;
        if (TGOnegramTapCreate(kCFAllocatorDefault, &callbacks, kMTAudioProcessingTapCreationFlag_PostEffects, &tap) != noErr || tap == NULL)
        {
            free(ratio);
            continue;
        }
        AVMutableAudioMixInputParameters *inputParameters = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
        inputParameters.audioTapProcessor = tap;
        CFRelease(tap);
        [parameters addObject:inputParameters];
    }
    if (parameters.count == 0)
        return;
    AVMutableAudioMix *audioMix = [AVMutableAudioMix audioMix];
    audioMix.inputParameters = parameters;
    item.audioMix = audioMix;
#else
    (void)item;
#endif
}

@end
