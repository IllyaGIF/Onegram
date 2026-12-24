#import "OGPluginMusicAudioTap.h"

#if OG_PLUGINS_AVAILABLE && __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000

#import "OGPluginMusicSpectrum.h"

#import <AVFoundation/AVFoundation.h>
#import <MediaToolbox/MTAudioProcessingTap.h>
#import <AudioToolbox/AudioToolbox.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <math.h>
#import <stdlib.h>

typedef OSStatus (*OGMusicTapCreateFunction)(CFAllocatorRef, const MTAudioProcessingTapCallbacks *, MTAudioProcessingTapCreationFlags, MTAudioProcessingTapRef *);
typedef OSStatus (*OGMusicTapSourceFunction)(MTAudioProcessingTapRef, CMItemCount, AudioBufferList *, MTAudioProcessingTapFlags *, CMTimeRange *, CMItemCount *);
typedef void *(*OGMusicTapStorageFunction)(MTAudioProcessingTapRef);

typedef struct
{
    AudioStreamBasicDescription format;
    BOOL ready;
} OGMusicTapState;

static OGMusicTapCreateFunction OGMusicTapCreate;
static OGMusicTapSourceFunction OGMusicTapSource;
static OGMusicTapStorageFunction OGMusicTapStorage;
static char OGMusicTapAssociatedKey;

static BOOL OGMusicTapAvailable(void)
{
    if ([[[UIDevice currentDevice] systemVersion] intValue] < 6)
        return NO;
    static dispatch_once_t once;
    dispatch_once(&once, ^
    {
        void *library = dlopen("/System/Library/Frameworks/MediaToolbox.framework/MediaToolbox", RTLD_NOW | RTLD_LOCAL);
        if (library != NULL)
        {
            OGMusicTapCreate = (OGMusicTapCreateFunction)dlsym(library, "MTAudioProcessingTapCreate");
            OGMusicTapSource = (OGMusicTapSourceFunction)dlsym(library, "MTAudioProcessingTapGetSourceAudio");
            OGMusicTapStorage = (OGMusicTapStorageFunction)dlsym(library, "MTAudioProcessingTapGetStorage");
        }
    });
    return OGMusicTapCreate != NULL && OGMusicTapSource != NULL && OGMusicTapStorage != NULL;
}

static void OGMusicTapInit(MTAudioProcessingTapRef tap, void *clientInfo, void **storage)
{
    *storage = clientInfo;
}

static void OGMusicTapFinalize(MTAudioProcessingTapRef tap)
{
    if (OGMusicTapStorage != NULL)
        free(OGMusicTapStorage(tap));
}

static void OGMusicTapPrepare(MTAudioProcessingTapRef tap, CMItemCount frames, const AudioStreamBasicDescription *format)
{
    OGMusicTapState *state = OGMusicTapStorage(tap);
    if (state == NULL || format == NULL)
        return;
    state->format = *format;
    state->ready = format->mFormatID == kAudioFormatLinearPCM &&
                   format->mChannelsPerFrame >= 1 && format->mChannelsPerFrame <= 2 &&
                   format->mBitsPerChannel == 16 && (format->mFormatFlags & kAudioFormatFlagIsSignedInteger);
    if (format->mBitsPerChannel == 32 && (format->mFormatFlags & kAudioFormatFlagIsFloat) &&
        format->mFormatID == kAudioFormatLinearPCM && format->mChannelsPerFrame <= 2)
        state->ready = YES;
}

static void OGMusicTapUnprepare(MTAudioProcessingTapRef tap)
{
    OGMusicTapState *state = OGMusicTapStorage(tap);
    if (state != NULL)
        state->ready = NO;
}

static int16_t OGMusicTapSample(const AudioBuffer *buffer, NSUInteger index, BOOL floating)
{
    if (buffer == NULL || buffer->mData == NULL)
        return 0;
    NSUInteger size = floating ? sizeof(float) : sizeof(int16_t);
    if (index >= buffer->mDataByteSize / size)
        return 0;
    if (!floating)
        return ((const int16_t *)buffer->mData)[index];
    float sample = ((const float *)buffer->mData)[index];
    if (!isfinite(sample))
        return 0;
    return (int16_t)lrintf(fmaxf(-1.0f, fminf(1.0f, sample)) * 32767.0f);
}

static void OGMusicTapProcess(MTAudioProcessingTapRef tap, CMItemCount numberFrames, MTAudioProcessingTapFlags flags,
                              AudioBufferList *buffers, CMItemCount *framesOut, MTAudioProcessingTapFlags *flagsOut)
{
    CMTimeRange timeRange;
    if (OGMusicTapSource(tap, numberFrames, buffers, flagsOut, &timeRange, framesOut) != noErr)
        return;
    OGMusicTapState *state = OGMusicTapStorage(tap);
    if (state == NULL || !state->ready || *framesOut < 256 || buffers->mNumberBuffers == 0)
        return;
    BOOL floating = state->format.mBitsPerChannel == 32;
    BOOL noninterleaved = (state->format.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0;
    NSUInteger channels = state->format.mChannelsPerFrame;
    if (noninterleaved && buffers->mNumberBuffers < channels)
        return;
    int16_t samples[256];
    NSUInteger stride = MAX((CMItemCount)1, *framesOut / 256);
    for (NSUInteger i = 0; i < 256; i++)
    {
        NSUInteger frame = MIN((NSUInteger)(*framesOut - 1), i * stride);
        int16_t left = OGMusicTapSample(&buffers->mBuffers[0], noninterleaved ? frame : frame * channels, floating);
        int16_t right = channels == 2 ? OGMusicTapSample(noninterleaved ? &buffers->mBuffers[1] : &buffers->mBuffers[0],
                                                       noninterleaved ? frame : frame * channels + 1, floating) : left;
        samples[i] = (int16_t)(((int32_t)left + (int32_t)right) / 2);
    }
    OGPluginMusicSpectrumSubmitPCM(samples, 256, 1);
}

static void OGMusicTapConfigure(AVPlayerItem *item)
{
    if (item == nil || !OGMusicTapAvailable())
        return;
    NSArray *tracks = [item.asset tracksWithMediaType:AVMediaTypeAudio];
    if (tracks.count == 0)
        return;
    OGMusicTapState *state = calloc(1, sizeof(OGMusicTapState));
    if (state == NULL)
        return;
    MTAudioProcessingTapCallbacks callbacks = {0};
    callbacks.version = kMTAudioProcessingTapCallbacksVersion_0;
    callbacks.clientInfo = state;
    callbacks.init = OGMusicTapInit;
    callbacks.finalize = OGMusicTapFinalize;
    callbacks.prepare = OGMusicTapPrepare;
    callbacks.unprepare = OGMusicTapUnprepare;
    callbacks.process = OGMusicTapProcess;
    MTAudioProcessingTapRef tap = NULL;
    OSStatus result = OGMusicTapCreate(kCFAllocatorDefault, &callbacks, kMTAudioProcessingTapCreationFlag_PostEffects, &tap);
    if (result != noErr || tap == NULL)
    {
        free(state);
        return;
    }
    AVMutableAudioMixInputParameters *input = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:tracks[0]];
    input.audioTapProcessor = tap;
    AVMutableAudioMix *mix = [AVMutableAudioMix audioMix];
    NSMutableArray *parameters = [NSMutableArray arrayWithArray:item.audioMix.inputParameters ?: @[]];
    [parameters addObject:input];
    mix.inputParameters = parameters;
    item.audioMix = mix;
    objc_setAssociatedObject(item, &OGMusicTapAssociatedKey, @2, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CFRelease(tap);
}

void OGPluginMusicAudioTapAttach(AVPlayerItem *item)
{
    if (item == nil || !OGMusicTapAvailable())
        return;
    @synchronized (item)
    {
        if (objc_getAssociatedObject(item, &OGMusicTapAssociatedKey) != nil)
            return;
        objc_setAssociatedObject(item, &OGMusicTapAssociatedKey, @1, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    __weak AVPlayerItem *weakItem = item;
    [item.asset loadValuesAsynchronouslyForKeys:@[@"tracks"] completionHandler:^
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            AVPlayerItem *strongItem = weakItem;
            if (strongItem != nil)
            {
                if ([strongItem.asset statusOfValueForKey:@"tracks" error:NULL] == AVKeyValueStatusLoaded)
                    OGMusicTapConfigure(strongItem);
                if ([objc_getAssociatedObject(strongItem, &OGMusicTapAssociatedKey) integerValue] != 2)
                    objc_setAssociatedObject(strongItem, &OGMusicTapAssociatedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        });
    }];
}

#endif
