/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "TGAudioPlayer.h"

#import "../submodules/LegacyComponents/LegacyComponents/ASQueue.h"

#import "TGOpusAudioPlayerAU.h"
#import "TGNativeAudioPlayer.h"
#import "TGFlacDecoder.h"
#import "OGMediaStreamReader.h"
#import "OGMediaStreamServer.h"
#import "TGStreamingAudioPlayer.h"
#import "../OnegramPlatform/OGPlatformMedia.h"

#import <AudioToolbox/AudioToolbox.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>
#import <pthread.h>

#import "../submodules/LegacyComponents/LegacyComponents/TGObserverProxy.h"
#import "TGAppDelegate.h"

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import <AVFoundation/AVFoundation.h>

#import "TGAudioSessionManager.h"

#import "../OnegramRuntime/OGPluginAvailability.h"
#if OG_PLUGINS_AVAILABLE
#import "../OnegramPlugins/OGPluginMusicSpectrum.h"
#endif


enum { TGFlacAudioPlayerBufferCount = 6 };

@class TGFlacAudioPlayer;

@interface TGAudioPlayerReference : NSObject
{
    NSCondition *_condition;
    __weak TGAudioPlayer *_value;
    NSUInteger _activeCallbacks;
}

- (void)setValue:(TGAudioPlayer *)value;
- (void)withValue:(void (^)(void *value))block;
- (void)invalidate;

@end

@implementation TGAudioPlayerReference

- (instancetype)init
{
    self = [super init];
    if (self != nil)
        _condition = [[NSCondition alloc] init];
    return self;
}

- (void)setValue:(TGAudioPlayer *)value
{
    [_condition lock];
    _value = value;
    [_condition unlock];
}

- (void)withValue:(void (^)(void *value))block
{
    if (block == nil)
        return;

    void *value = NULL;
    [_condition lock];
    __attribute__((objc_precise_lifetime)) __strong TGAudioPlayer *currentValue = _value;
    if (currentValue != nil)
    {
        _activeCallbacks++;
        value = (__bridge void *)currentValue;
    }
    [_condition unlock];

    if (value != NULL)
    {
        @try
        {
            block(value);
        }
        @finally
        {
            [_condition lock];
            if (_activeCallbacks != 0)
                _activeCallbacks--;
            if (_activeCallbacks == 0)
                [_condition broadcast];
            [_condition unlock];
        }
    }
}

- (void)invalidate
{
    [_condition lock];
    _value = nil;
    while (_activeCallbacks != 0)
        [_condition wait];
    [_condition unlock];
}

@end

@interface TGFlacAudioPlayerQueueReference : NSObject

@property (nonatomic, strong) TGFlacAudioPlayer *value;
@property (nonatomic) uint32_t generation;
@property (nonatomic, strong) ASQueue *decodeQueue;

@end

@implementation TGFlacAudioPlayerQueueReference

- (instancetype)init
{
    self = [super init];
    if (self) {
        _decodeQueue = [[ASQueue alloc] initWithName:"org.telegram.flac.decode"];
        dispatch_set_target_queue(_decodeQueue.nativeQueue, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0));
    }
    return self;
}

@end

@interface TGFlacAudioPlayer : TGAudioPlayer
{
    NSString *_filePath;
    OGMediaStreamReader *_reader;
    TGFLACDecoder *_decoder;
    AudioQueueRef _audioQueue;
    AudioQueueBufferRef _audioBuffers[TGFlacAudioPlayerBufferCount];
    UInt32 _bytesPerFrame;
    UInt32 _bufferByteSize;
    uint64_t _playedFrames;
    CFTimeInterval _bufferStartTime;
    CFTimeInterval _pauseTime;
    int _queuedBufferCount;
    bool _paused;
    bool _finished;
    bool _decodeFailed;
    bool _retryScheduled;
    volatile int32_t _seekRequest;
    int32_t _activeSeek;
    bool _enqueued[TGFlacAudioPlayerBufferCount];
    int _bufferCount;
    pthread_mutex_t _lock;
    TGFlacAudioPlayerQueueReference *_queueReference;
    void *_audioQueueCallbackContext;
}

+ (bool)canPlayFile:(NSString *)path;
- (instancetype)initWithPath:(NSString *)path music:(bool)music controlAudioSession:(bool)controlAudioSession;
- (instancetype)initWithReader:(OGMediaStreamReader *)reader music:(bool)music controlAudioSession:(bool)controlAudioSession;
- (void)_audioQueueBufferCompleted:(AudioQueueBufferRef)buffer atTime:(CFTimeInterval)time;

@end

static void TGFlacAudioQueueCallback(void *userData, AudioQueueRef __unused queue, AudioQueueBufferRef buffer)
{
    TGFlacAudioPlayerQueueReference *reference = (__bridge TGFlacAudioPlayerQueueReference *)userData;
    CFTimeInterval time = CACurrentMediaTime();
    @synchronized (reference)
    {
        TGFlacAudioPlayer *player = reference.value;
        if (!player) return;
        uint32_t generation = reference.generation;
        dispatch_async(reference.decodeQueue.nativeQueue, ^{
            if (generation == reference.generation)
                [player _audioQueueBufferCompleted:buffer atTime:time];
        });
    }
}

@implementation TGFlacAudioPlayer

+ (bool)canPlayFile:(NSString *)path
{
    return path.length != 0 && tgflac_is_file([path fileSystemRepresentation]);
}

- (instancetype)initWithPath:(NSString *)path music:(bool)music controlAudioSession:(bool)controlAudioSession
{
    self = [super initWithMusic:music controlAudioSession:controlAudioSession];
    if (self != nil)
    {
        _filePath = [path copy];
        pthread_mutex_init(&_lock, NULL);
        _queueReference = [[TGFlacAudioPlayerQueueReference alloc] init];
        _paused = true;
        _decoder = tgflac_open([_filePath fileSystemRepresentation]);
        if (_decoder == NULL)
        {
            TGLog(@"FLAC open failed path=%@", _filePath);
        }
    }
    return self;
}

- (instancetype)initWithReader:(OGMediaStreamReader *)reader music:(bool)music controlAudioSession:(bool)controlAudioSession
{
    self = [super initWithMusic:music controlAudioSession:controlAudioSession];
    if (self != nil)
    {
        _reader = reader;
        pthread_mutex_init(&_lock, NULL);
        _queueReference = [[TGFlacAudioPlayerQueueReference alloc] init];
        _paused = true;
    }
    return self;
}

- (void)dealloc
{
    [_reader cancel];
    [self _cleanup];
    pthread_mutex_destroy(&_lock);
}

- (bool)_openStreamDecoder
{
    if (_decoder != NULL || _reader == nil)
        return _decoder != NULL;
    _reader.blocking = true;
    TGFLACDecoder *decoder = tgflac_open_file([_reader openFile]);
    _reader.blocking = false;
    pthread_mutex_lock(&_lock);
    _decoder = decoder;
    pthread_mutex_unlock(&_lock);
    if (decoder == NULL)
        TGLog(@"FLAC stream open failed");
    return decoder != NULL;
}

- (bool)_setupAudioQueue
{
    if (_decoder == NULL)
        return false;
    if (_audioQueue != NULL)
        return true;

    uint32_t channels = tgflac_output_channels(_decoder);
    if (channels == 0 || _decoder->sampleRate == 0)
        return false;

    AudioStreamBasicDescription format;
    memset(&format, 0, sizeof(format));
    format.mSampleRate = _decoder->sampleRate;
    format.mFormatID = kAudioFormatLinearPCM;
    format.mFormatFlags = kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked;
    format.mFramesPerPacket = 1;
    format.mChannelsPerFrame = channels;
    format.mBitsPerChannel = 16;
    format.mBytesPerFrame = channels * sizeof(int16_t);
    format.mBytesPerPacket = format.mBytesPerFrame;
    _bytesPerFrame = format.mBytesPerFrame;

    void *callbackContext = (void *)CFRetain((__bridge CFTypeRef)_queueReference);
    OSStatus status = AudioQueueNewOutput(&format, TGFlacAudioQueueCallback, callbackContext, NULL, NULL, 0, &_audioQueue);
    if (status != noErr || _audioQueue == NULL)
    {
        CFRelease((CFTypeRef)callbackContext);
        TGLog(@"FLAC AudioQueueNewOutput failed status=%d", (int)status);
        _audioQueue = NULL;
        return false;
    }
    _audioQueueCallbackContext = callbackContext;
    AudioQueueSetParameter(_audioQueue, kAudioQueueParam_Volume, self.volume);

    _bufferCount = _reader ? 3 : TGFlacAudioPlayerBufferCount;
    UInt32 framesPerBuffer = MAX((UInt32)2048, MIN((UInt32)32768, (UInt32)(_decoder->sampleRate / 4)));
    _bufferByteSize = framesPerBuffer * _bytesPerFrame;

    int i;
    for (i = 0; i < _bufferCount; i++)
    {
        status = AudioQueueAllocateBuffer(_audioQueue, _bufferByteSize, &_audioBuffers[i]);
        if (status != noErr || _audioBuffers[i] == NULL)
        {
            TGLog(@"FLAC AudioQueueAllocateBuffer failed index=%d status=%d", i, (int)status);
            [self _cleanupQueueOnly];
            return false;
        }
    }
    return true;
}

- (void)_resetBuffers
{
    @synchronized (_queueReference) {
        _queueReference.value = nil;
        _queueReference.generation++;
    }
    memset(_enqueued, 0, sizeof(_enqueued));
    _retryScheduled = false;
    _finished = false;
    _decodeFailed = false;
    pthread_mutex_lock(&_lock);
    _paused = true;
    _queuedBufferCount = 0;
    _bufferStartTime = 0;
    _pauseTime = 0;
    pthread_mutex_unlock(&_lock);
}

- (bool)_seekPending
{
    return _activeSeek != __sync_add_and_fetch(&_seekRequest, 0);
}

- (void)_fillBuffersUpToCount:(int)count
{
    if (_retryScheduled) return;
    for (int i = 0; i < _bufferCount && _queuedBufferCount < count && !_finished && !_decodeFailed; i++)
    {
        if (_enqueued[i]) continue;
        if ([self _seekPending]) return;
        AudioQueueBufferRef buffer = _audioBuffers[i];
        uint64_t capacity = buffer->mAudioDataBytesCapacity / _bytesPerFrame;
        uint64_t frames = tgflac_read_s16(_decoder, capacity, (int16_t *)buffer->mAudioData);
        if (!frames)
        {
            if (_decoder->totalFrames && _decoder->decodedFramePosition >= _decoder->totalFrames)
                _finished = true;
            else if (!_decoder->totalFrames && _decoder->needMoreData && _decoder->fileSize > 0 && ftell(_decoder->file) == _decoder->fileSize)
                _finished = true;
            else if (_reader && _decoder->needMoreData)
                [self _retryGrowingBuffer];
            else {
                TGLog(@"FLAC decode failed at frame %llu", _decoder->decodedFramePosition);
                _decodeFailed = true;
            }
            break;
        }
        buffer->mAudioDataByteSize = (UInt32)(frames * _bytesPerFrame);
#if OG_PLUGINS_AVAILABLE
        OGPluginMusicSpectrumSubmitPCM((const int16_t *)buffer->mAudioData, (uint32_t)frames, _bytesPerFrame / sizeof(int16_t));
#endif
        OSStatus status = AudioQueueEnqueueBuffer(_audioQueue, buffer, 0, NULL);
        if (status != noErr)
        {
            TGLog(@"FLAC AudioQueueEnqueueBuffer failed status=%d", (int)status);
            _decodeFailed = true;
            break;
        }
        _enqueued[i] = true;
        pthread_mutex_lock(&_lock);
        _queuedBufferCount++;
        pthread_mutex_unlock(&_lock);
    }
}

- (void)_notifyFinishedIfNeeded
{
    if (_queuedBufferCount || (!_finished && !_decodeFailed) || _paused || [self _seekPending]) return;
    bool failed = _decodeFailed;
    [self _cleanupQueueOnly];
    _decodeFailed = failed;
    [self _endAudioSession];
    if ([self _seekPending]) return;
    if (failed)
        [self _notifyPaused];
    else
        [self _notifyFinished];
}

- (void)_audioQueueBufferCompleted:(AudioQueueBufferRef)buffer atTime:(CFTimeInterval)time
{
    for (int i = 0; i < _bufferCount; i++) {
        if (_audioBuffers[i] != buffer || !_enqueued[i]) continue;
        _enqueued[i] = false;
        pthread_mutex_lock(&_lock);
        _playedFrames += buffer->mAudioDataByteSize / _bytesPerFrame;
        _bufferStartTime = time;
        _queuedBufferCount--;
        pthread_mutex_unlock(&_lock);
        if (!_paused) {
            [self _fillBuffersUpToCount:_bufferCount];
            [self _notifyFinishedIfNeeded];
        }
        return;
    }
}

- (void)_retryGrowingBuffer
{
    if (_retryScheduled) return;
    _retryScheduled = true;
    TGFlacAudioPlayerQueueReference *reference = _queueReference;
    uint32_t generation = reference.generation;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), reference.decodeQueue.nativeQueue, ^{
        if (generation != reference.generation || [self _seekPending]) return;
        _retryScheduled = false;
        if (_paused || !_audioQueue) return;
        bool empty = !_queuedBufferCount;
        [self _fillBuffersUpToCount:_bufferCount];
        if (empty && _queuedBufferCount) [self _startQueue];
        [self _notifyFinishedIfNeeded];
    });
}

- (void)_cleanupQueueOnly
{
    [self _resetBuffers];
    pthread_mutex_lock(&_lock);
    AudioQueueRef queue = _audioQueue;
    void *callbackContext = _audioQueueCallbackContext;
    _audioQueue = NULL;
    _audioQueueCallbackContext = NULL;
    memset(_audioBuffers, 0, sizeof(_audioBuffers));
    pthread_mutex_unlock(&_lock);
    if (queue != NULL)
    {
        AudioQueueStop(queue, true);
        AudioQueueDispose(queue, true);
    }
    if (callbackContext != NULL)
        CFRelease((CFTypeRef)callbackContext);
}

- (void)_cleanup
{
    pthread_mutex_lock(&_lock);
    _paused = true;
    pthread_mutex_unlock(&_lock);

    [self _cleanupQueueOnly];

    pthread_mutex_lock(&_lock);
    TGFLACDecoder *decoder = _decoder;
    _decoder = NULL;
    pthread_mutex_unlock(&_lock);
    if (decoder != NULL)
        tgflac_close(decoder);

    [self _endAudioSessionFinal];
}

- (void)_startQueue
{
    pthread_mutex_lock(&_lock);
    CFTimeInterval now = CACurrentMediaTime();
    if (_pauseTime > 0.0)
        _bufferStartTime += now - _pauseTime;
    else
        _bufferStartTime = now;
    _pauseTime = 0;
    pthread_mutex_unlock(&_lock);
    OSStatus status = AudioQueueStart(_audioQueue, NULL);
    if (status != noErr) {
        TGLog(@"FLAC AudioQueueStart failed status=%d", (int)status);
        [self _cleanupQueueOnly];
        _decodeFailed = true;
        [self _endAudioSession];
        [self _notifyPaused];
    }
}

- (void)playFromPosition:(NSTimeInterval)position
{
    int32_t request = position >= 0 ? __sync_add_and_fetch(&_seekRequest, 1) : __sync_add_and_fetch(&_seekRequest, 0);
    if (position >= 0.0 && _reader) {
        pthread_mutex_lock(&_lock);
        bool opened = _decoder != NULL;
        pthread_mutex_unlock(&_lock);
        if (opened) [_reader interrupt];
    }
    dispatch_async(_queueReference.decodeQueue.nativeQueue, ^{
        if (request != __sync_add_and_fetch(&_seekRequest, 0)) return;
        _activeSeek = request;
        if (![self _openStreamDecoder] || ![self _setupAudioQueue]) {
            [self _notifyPaused];
            return;
        }
        bool atEnd = _decoder->totalFrames && _playedFrames >= _decoder->totalFrames;
        if (position >= 0.0 || atEnd || _decodeFailed)
        {
            uint64_t resume = atEnd ? 0 : _playedFrames;
            uint64_t target = position >= 0 ? (uint64_t)(position * _decoder->sampleRate) : resume;
            if (_decoder->totalFrames && target > _decoder->totalFrames)
                target = _decoder->totalFrames;
            [self _resetBuffers];
            AudioQueueStop(_audioQueue, true);
            AudioQueueReset(_audioQueue);
            _reader.blocking = true;
            bool sought = tgflac_seek(_decoder, target);
            if (!sought && ![self _seekPending]) {
                TGLog(@"FLAC seek failed target=%llu", target);
                if (target != resume) sought = tgflac_seek(_decoder, resume);
            }
            _reader.blocking = false;
            if ([self _seekPending]) return;
            if (!sought) {
                _decodeFailed = true;
                [self _endAudioSession];
                [self _notifyPaused];
                return;
            }
            pthread_mutex_lock(&_lock);
            _playedFrames = _decoder->decodedFramePosition;
            pthread_mutex_unlock(&_lock);
        }
        [self _beginAudioSession];
        @synchronized (_queueReference) {
            _queueReference.value = self;
        }
        [self _fillBuffersUpToCount:2];
        if ([self _seekPending]) return;
        pthread_mutex_lock(&_lock);
        _paused = false;
        pthread_mutex_unlock(&_lock);
        if (_queuedBufferCount) {
            [self _startQueue];
            if (!_paused) [self _fillBuffersUpToCount:_bufferCount];
        }
        [self _notifyFinishedIfNeeded];
    });
}

- (void)pause:(void (^)())completion
{
    dispatch_async(_queueReference.decodeQueue.nativeQueue, ^
    {
        pthread_mutex_lock(&_lock);
        _paused = true;
        _pauseTime = CACurrentMediaTime();
        pthread_mutex_unlock(&_lock);
        if (_audioQueue != NULL)
            AudioQueuePause(_audioQueue);
        @synchronized (_queueReference)
        {
            _queueReference.value = nil;
        }
        [self _endAudioSession];
        if (completion)
            completion();
    });
}

- (void)stop
{
    __sync_add_and_fetch(&_seekRequest, 1);
    [_reader cancel];
    dispatch_async(_queueReference.decodeQueue.nativeQueue, ^
    {
        [self _cleanup];
    });
}

- (void)setRate:(CGFloat)rate
{
}

- (void)setVolume:(float)volume
{
    [super setVolume:volume];
    pthread_mutex_lock(&_lock);
    if (_audioQueue != NULL)
        AudioQueueSetParameter(_audioQueue, kAudioQueueParam_Volume, volume);
    pthread_mutex_unlock(&_lock);
}

- (bool)swapToTrackAtPath:(NSString *)__unused path
{
    return false;
}

- (bool)enqueueFollowingTrackAtPath:(NSString *)__unused path
{
    return false;
}

- (NSTimeInterval)currentPositionSync:(bool)__unused sync
{
    pthread_mutex_lock(&_lock);
    uint64_t frame = _playedFrames;
    uint32_t rate = _decoder != NULL ? _decoder->sampleRate : 0;
    if (rate != 0 && _queuedBufferCount > 0 && _bytesPerFrame != 0 && _bufferStartTime > 0 && (!_paused || _pauseTime > 0.0))
    {
        CFTimeInterval end = _paused ? _pauseTime : CACurrentMediaTime();
        uint64_t playing = (uint64_t)(MAX(0.0, end - _bufferStartTime) * rate);
        frame += MIN(playing, (uint64_t)(_bufferByteSize / _bytesPerFrame));
        if (_decoder->totalFrames != 0 && frame > _decoder->totalFrames)
            frame = _decoder->totalFrames;
    }
    pthread_mutex_unlock(&_lock);
    return rate == 0 ? 0.0 : frame / (NSTimeInterval)rate;
}

- (NSTimeInterval)duration
{
    pthread_mutex_lock(&_lock);
    uint64_t frames = _decoder != NULL ? _decoder->totalFrames : 0;
    uint32_t rate = _decoder != NULL ? _decoder->sampleRate : 0;
    pthread_mutex_unlock(&_lock);
    return rate == 0 ? 0.0 : frames / (NSTimeInterval)rate;
}

@end

@interface TGAudioPlayer ()
{
    bool _music;
    bool _controlAudioSession;
    
    bool _proximityState;
    TGObserverProxy *_proximityChangedNotification;
    TGHolder *_proximityChangeHolder;
    
    SMetaDisposable *_currentAudioSession;
    bool _changingProximity;
    
    SMetaDisposable *_routeChangeDisposable;
    TGAudioPlayerReference *_lifetimeReference;
    
    float _volume;
    NSUInteger _fadeGeneration;
}

@end

@implementation TGAudioPlayer

+ (TGAudioPlayer *)audioPlayerForPath:(NSString *)path music:(bool)music controlAudioSession:(bool)controlAudioSession
{
    if (path == nil)
        return nil;

    bool opus = [TGOpusAudioPlayerAU canPlayFile:path];
    if (opus)
    {
        return [[TGOpusAudioPlayerAU alloc] initWithPath:path music:music controlAudioSession:controlAudioSession];
    }

    bool flac = [TGFlacAudioPlayer canPlayFile:path];
    if (flac)
    {
        return [[TGFlacAudioPlayer alloc] initWithPath:path music:music controlAudioSession:controlAudioSession];
    }

    return [[TGNativeAudioPlayer alloc] initWithPath:path music:music controlAudioSession:controlAudioSession];
}

+ (TGAudioPlayer *)audioPlayerForStream:(OGMediaStream *)stream pathExtension:(NSString *)pathExtension music:(bool)music controlAudioSession:(bool)controlAudioSession
{
    if (stream == nil)
        return nil;
    NSString *extension = [pathExtension lowercaseString];
    if ([extension isEqualToString:@"ogg"] || [extension isEqualToString:@"oga"] || [extension isEqualToString:@"opus"])
        return [[TGOpusAudioPlayerAU alloc] initWithReader:[[OGMediaStreamReader alloc] initWithStream:stream] music:music controlAudioSession:controlAudioSession];
    if ([extension isEqualToString:@"flac"])
        return [[TGFlacAudioPlayer alloc] initWithReader:[[OGMediaStreamReader alloc] initWithStream:stream] music:music controlAudioSession:controlAudioSession];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    if (OGPlatformAVPlayerAvailable())
        return [[TGNativeAudioPlayer alloc] initWithStream:stream music:music controlAudioSession:controlAudioSession];
#endif
    AudioFileTypeID fileType = [TGStreamingAudioPlayer fileTypeForPathExtension:extension];
    if (fileType == 0)
        return nil;
    return [[TGStreamingAudioPlayer alloc] initWithReader:[[OGMediaStreamReader alloc] initWithStream:stream] fileType:fileType music:music controlAudioSession:controlAudioSession];
}

- (instancetype)init {
    return [self initWithMusic:false controlAudioSession:true];
}

- (instancetype)initWithMusic:(bool)music controlAudioSession:(bool)controlAudioSession
{
    self = [super init];
    if (self != nil)
    {
        _music = music;
        _controlAudioSession = controlAudioSession;
        _volume = 1.0f;
        _lifetimeReference = [[TGAudioPlayerReference alloc] init];
        [_lifetimeReference setValue:self];
        
        _currentAudioSession = [[SMetaDisposable alloc] init];
        if (!_music && _controlAudioSession) {
            _proximityState = TGAppDelegateInstance.deviceProximityState;
            _proximityChangedNotification = [[TGObserverProxy alloc] initWithTarget:self targetSelector:@selector(proximityChanged:) name:TGDeviceProximityStateChangedNotification object:nil];
            _proximityChangeHolder = [[TGHolder alloc] init];
            [TGAppDelegateInstance.deviceProximityListeners addHolder:_proximityChangeHolder];
            
            TGAudioPlayerReference *reference = _lifetimeReference;
            _routeChangeDisposable = [[[TGAudioSessionManager routeChange] deliverOn:[SQueue mainQueue]] startWithNext:^(NSNumber *action) {
                if ([action intValue] == TGAudioSessionRouteChangePause) {
                    [reference withValue:^(void *value)
                    {
                        TGAudioPlayer *player = (__bridge TGAudioPlayer *)value;
                        [player pause:nil];
                        [player _notifyPaused];
                    }];
                }
            }];
        }
    }
    return self;
}

- (void)dealloc
{
    [_lifetimeReference invalidate];
    [_routeChangeDisposable dispose];
    [_currentAudioSession setDisposable:nil];
    if (!_music) {
        [TGAppDelegateInstance.deviceProximityListeners removeHolder:_proximityChangeHolder];
    }
}


- (void)setRate:(CGFloat)__unused rate {
    
}

- (void)play
{
    [self playFromPosition:-1.0];
}

- (void)playFromPosition:(NSTimeInterval)__unused position
{
}

- (void)pause:(void (^)())completion
{
    if (completion) {
        completion();
    }
}

- (void)stop
{
}

- (bool)swapToTrackAtPath:(NSString *)__unused path
{
    return false;
}

- (bool)enqueueFollowingTrackAtPath:(NSString *)__unused path
{
    return false;
}

- (void)setVolume:(float)volume
{
    _volume = volume;
}

- (float)volume
{
    return _volume;
}

- (void)fadeFromVolume:(float)startVolume toVolume:(float)endVolume duration:(NSTimeInterval)duration
{
    CFTimeInterval startTime = CACurrentMediaTime();
    [[TGAudioPlayer _playerQueue] dispatchOnQueue:^
    {
        _fadeGeneration++;
        [self continueFade:_fadeGeneration fromVolume:startVolume toVolume:endVolume startTime:startTime duration:duration];
    }];
}

- (void)continueFade:(NSUInteger)generation fromVolume:(float)startVolume toVolume:(float)endVolume startTime:(CFTimeInterval)startTime duration:(NSTimeInterval)duration
{
    if (generation != _fadeGeneration)
        return;
    double progress = duration > 0.0 ? MAX(0.0, MIN(1.0, (CACurrentMediaTime() - startTime) / duration)) : 1.0;
    double share = endVolume >= startVolume ? sin(progress * M_PI_2) : 1.0 - cos(progress * M_PI_2);
    [self setVolume:progress >= 1.0 ? endVolume : startVolume + (endVolume - startVolume) * (float)share];
    if (progress >= 1.0)
        return;
    __weak TGAudioPlayer *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), [TGAudioPlayer _playerQueue].nativeQueue, ^
    {
        [weakSelf continueFade:generation fromVolume:startVolume toVolume:endVolume startTime:startTime duration:duration];
    });
}

- (NSTimeInterval)currentPositionSync:(bool)__unused sync
{
    return 0.0;
}

- (NSTimeInterval)duration
{
    return 0.0;
}

+ (ASQueue *)_playerQueue
{
    static ASQueue *queue = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        queue = [[ASQueue alloc] initWithName:"org.telegram.audioPlayerQueue"];
    });
    
    return queue;
}

- (void)proximityChanged:(NSNotification *)__unused notification
{
    if (_music) {
        return;
    }
    
    bool proximityState = TGAppDelegateInstance.deviceProximityState;
    TGAudioPlayerReference *reference = _lifetimeReference;
    [[TGAudioPlayer _playerQueue] dispatchOnQueue:^
    {
        [reference withValue:^(void *value)
        {
            TGAudioPlayer *player = (__bridge TGAudioPlayer *)value;
            player->_proximityState = proximityState;
            bool overridePort = player->_proximityState && ![TGAudioPlayer isHeadsetPluggedIn];
            player->_changingProximity = true;
            [player->_currentAudioSession setDisposable:[[TGAudioSessionManager instance] requestSessionWithType:overridePort ? TGAudioSessionTypePlayAndRecordHeadphones : TGAudioSessionTypePlayVoice interrupted:^
            {
                [reference withValue:^(void *interruptedValue)
                {
                    TGAudioPlayer *interruptedPlayer = (__bridge TGAudioPlayer *)interruptedValue;
                    if (!interruptedPlayer->_changingProximity)
                    {
                        [interruptedPlayer stop];
                        [interruptedPlayer _notifyFinished];
                    }
                }];
            }]];
            player->_changingProximity = false;
        }];
    }];
}

- (void)_beginAudioSession
{
    if (!_controlAudioSession) {
        return;
    }
    
    TGAudioPlayerReference *reference = _lifetimeReference;
    [[TGAudioPlayer _playerQueue] dispatchOnQueue:^
    {
        [reference withValue:^(void *value)
        {
            TGAudioPlayer *player = (__bridge TGAudioPlayer *)value;
            if (player->_music) {
                [player->_currentAudioSession setDisposable:[[TGAudioSessionManager instance] requestSessionWithType:TGAudioSessionTypePlayMusic interrupted:^
                {
                    [reference withValue:^(void *interruptedValue)
                    {
                        TGAudioPlayer *interruptedPlayer = (__bridge TGAudioPlayer *)interruptedValue;
                        if (!interruptedPlayer->_changingProximity)
                        {
                            [interruptedPlayer pause:nil];
                            [interruptedPlayer _notifyPaused];
                        }
                    }];
                }]];
            } else {
                bool overridePort = player->_proximityState && ![TGAudioPlayer isHeadsetPluggedIn];
                [player->_currentAudioSession setDisposable:[[TGAudioSessionManager instance] requestSessionWithType:overridePort ? TGAudioSessionTypePlayAndRecordHeadphones : TGAudioSessionTypePlayVoice interrupted:^
                {
                    [reference withValue:^(void *interruptedValue)
                    {
                        TGAudioPlayer *interruptedPlayer = (__bridge TGAudioPlayer *)interruptedValue;
                        if (!interruptedPlayer->_changingProximity)
                        {
                            [interruptedPlayer stop];
                            [interruptedPlayer _notifyFinished];
                        }
                    }];
                }]];
            }
        }];
    }];
}

- (void)_endAudioSession
{
    if (!_controlAudioSession) {
        return;
    }
    
    SMetaDisposable *currentAudioSession = _currentAudioSession;
    [[TGAudioPlayer _playerQueue] dispatchOnQueue:^
    {
        [currentAudioSession setDisposable:nil];
    }];
}

- (void)_endAudioSessionFinal
{
    if (!_controlAudioSession) {
        return;
    }
    
    SMetaDisposable *currentAudioSession = _currentAudioSession;
    
    [[TGAudioPlayer _playerQueue] dispatchOnQueue:^
    {
        [currentAudioSession setDisposable:nil];
    }];
}

- (void)_notifyFinished
{
    id<TGAudioPlayerDelegate> delegate = _delegate;
    if ([delegate respondsToSelector:@selector(audioPlayerDidFinishPlaying:)])
        [delegate audioPlayerDidFinishPlaying:self];
}

- (void)_notifyPaused {
    id<TGAudioPlayerDelegate> delegate = _delegate;
    if ([delegate respondsToSelector:@selector(audioPlayerDidPause:)])
        [delegate audioPlayerDidPause:self];
}

+ (bool)isHeadsetPluggedIn
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
    AVAudioSession *session = [AVAudioSession sharedInstance];
    if ([session respondsToSelector:@selector(currentRoute)])
    {
        AVAudioSessionRouteDescription *route = [session currentRoute];
        for (AVAudioSessionPortDescription *desc in [route outputs])
        {
            if ([[desc portType] isEqualToString:AVAudioSessionPortHeadphones])
                return true;
        }
        return false;
    }
#endif
#if __IPHONE_OS_VERSION_MIN_REQUIRED < 60000
    CFStringRef route = NULL;
    UInt32 routeSize = sizeof(route);
    if (AudioSessionGetProperty(kAudioSessionProperty_AudioRoute, &routeSize, &route) != noErr || route == NULL)
        return false;
    bool pluggedIn = CFStringFind(route, CFSTR("Headphone"), 0).location != kCFNotFound ||
        CFStringFind(route, CFSTR("Headset"), 0).location != kCFNotFound ||
        CFStringFind(route, CFSTR("Bluetooth"), 0).location != kCFNotFound;
    CFRelease(route);
    return pluggedIn;
#else
    return false;
#endif
}

@end
