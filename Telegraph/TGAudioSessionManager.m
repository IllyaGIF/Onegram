#import "TGAudioSessionManager.h"

#import <pthread.h>
#import <AudioToolbox/AudioToolbox.h>

#import "TGTelegraph.h"

static SPipe *TGAudioSessionRouteChangePipe = nil;

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
static void TGLegacyAudioSessionSetMode(TGAudioSessionType type)
{
    if (iosMajorVersion() < 5)
        return;
    UInt32 mode = type == TGAudioSessionTypeCall ? kAudioSessionMode_VoiceChat : kAudioSessionMode_Default;
    OSStatus status = AudioSessionSetProperty(kAudioSessionProperty_Mode, sizeof(mode), &mode);
    if (status != noErr)
        TGLog(@"(TGAudioSessionManager legacy mode error %d)", (int)status);
}
#endif

static void TGLegacyAudioSessionInterruptionListener(void *clientData, UInt32 interruptionState);
static void TGLegacyAudioSessionRouteListener(void *clientData, AudioSessionPropertyID propertyId, UInt32 propertySize, const void *propertyValue);

@interface TGAudioSessionInterruptionToken : NSObject
{
    pthread_mutex_t _mutex;
    void (^_block)();
    bool _active;
}

- (instancetype)initWithBlock:(void (^)())block;
- (void)invoke;
- (void)invalidate;

@end

@implementation TGAudioSessionInterruptionToken

- (instancetype)initWithBlock:(void (^)())block
{
    self = [super init];
    if (self != nil)
    {
        pthread_mutexattr_t attributes;
        pthread_mutexattr_init(&attributes);
        pthread_mutexattr_settype(&attributes, PTHREAD_MUTEX_RECURSIVE);
        pthread_mutex_init(&_mutex, &attributes);
        pthread_mutexattr_destroy(&attributes);
        _block = block != nil ? [block copy] : [^{} copy];
        _active = true;
    }
    return self;
}

- (void)dealloc
{
    pthread_mutex_lock(&_mutex);
    _active = false;
    _block = nil;
    pthread_mutex_unlock(&_mutex);
    pthread_mutex_destroy(&_mutex);
}

- (void)invoke
{
    pthread_mutex_lock(&_mutex);
    if (_active && _block != nil)
    {
        void (^block)() = [_block copy];
        block();
    }
    pthread_mutex_unlock(&_mutex);
}

- (void)invalidate
{
    pthread_mutex_lock(&_mutex);
    _active = false;
    _block = nil;
    pthread_mutex_unlock(&_mutex);
}

@end

@interface TGAudioSessionManager ()
{
    pthread_mutex_t _mutex;
    int32_t _clientId;
    
    TGAudioSessionType _currentType;
    bool _currentActive;
    NSMutableArray *_currentClientIds;
    NSMutableArray *_currentInterruptedArray;
    
    bool _isInterrupting;
    TGAudioSessionInterruptionToken *_mixedRecordingToken;
    int32_t _mixedRecordingClientId;
    NSUInteger _notificationSoundSuppressionCount;
}

- (OSStatus)initializeLegacyAudioSession;
- (void)deactivateSession;
- (void)endMixedRecordingForClientId:(int32_t)clientId;

@end

@implementation TGAudioSessionManager

+ (TGAudioSessionManager *)instance
{
    static TGAudioSessionManager *singleton = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
                  {
                      singleton = [[TGAudioSessionManager alloc] init];
                  });
    
    return singleton;
}

+ (bool)callUsesLowComplexityAudio
{
    return [NSProcessInfo processInfo].processorCount <= 1;
}

+ (Float64)callPreferredSampleRate
{
    return [self callUsesLowComplexityAudio] ? 16000.0 : 48000.0;
}

+ (NSTimeInterval)callPreferredIOBufferDuration
{
    return [self callUsesLowComplexityAudio] ? 0.02 : 0.005;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        pthread_mutexattr_t attributes;
        pthread_mutexattr_init(&attributes);
        pthread_mutexattr_settype(&attributes, PTHREAD_MUTEX_RECURSIVE);
        pthread_mutex_init(&_mutex, &attributes);
        pthread_mutexattr_destroy(&attributes);

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
        if (iosMajorVersion() >= 6)
        {
            [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(audioSessionInterruption:) name:AVAudioSessionInterruptionNotification object:[AVAudioSession sharedInstance]];
            [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(audioSessionRouteChanged:) name:AVAudioSessionRouteChangeNotification object:[AVAudioSession sharedInstance]];
        }
        else
#endif
        {
            OSStatus status = [self initializeLegacyAudioSession];
            if (status != noErr)
                TGLog(@"(TGAudioSessionManager legacy initialize error %d)", (int)status);
        }
    }

    return self;
}

- (OSStatus)initializeLegacyAudioSession
{
    OSStatus status = AudioSessionInitialize(CFRunLoopGetMain(), kCFRunLoopCommonModes, TGLegacyAudioSessionInterruptionListener, (__bridge void *)self);
    if (status == kAudioSessionAlreadyInitialized)
        return noErr;

    if (status != noErr)
        return status;

    status = AudioSessionAddPropertyListener(kAudioSessionProperty_AudioRouteChange, TGLegacyAudioSessionRouteListener, (__bridge void *)self);
    return status;
}

- (void)dealloc
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
    if (iosMajorVersion() >= 6)
    {
        [[NSNotificationCenter defaultCenter] removeObserver:self];
    }
    else
#endif
    {
        AudioSessionRemovePropertyListenerWithUserData(kAudioSessionProperty_AudioRouteChange, TGLegacyAudioSessionRouteListener, (__bridge void *)self);
    }
    pthread_mutex_destroy(&_mutex);
}

- (NSString *)nativeCategoryForType:(TGAudioSessionType)type
{
    switch (type)
    {
        case TGAudioSessionTypePlayVoice:
        case TGAudioSessionTypePlayMusic:
        case TGAudioSessionTypePlayVideo:
        case TGAudioSessionTypePlayEmbedVideo:
            return AVAudioSessionCategoryPlayback;
            
        case TGAudioSessionTypePlayAndRecord:
        case TGAudioSessionTypePlayAndRecordHeadphones:
        case TGAudioSessionTypeCall:
            return AVAudioSessionCategoryPlayAndRecord;
    }
    
    return AVAudioSessionCategoryPlayback;
}

- (id<SDisposable>)suppressNotificationSounds
{
    pthread_mutex_lock(&_mutex);
    _notificationSoundSuppressionCount++;
    pthread_mutex_unlock(&_mutex);
    return [[SBlockDisposable alloc] initWithBlock:^{
        pthread_mutex_lock(&_mutex);
        _notificationSoundSuppressionCount--;
        pthread_mutex_unlock(&_mutex);
    }];
}

- (bool)notificationSoundsSuppressed
{
    pthread_mutex_lock(&_mutex);
    bool suppressed = _notificationSoundSuppressionCount != 0;
    pthread_mutex_unlock(&_mutex);
    return suppressed;
}

- (id<SDisposable>)requestSessionWithType:(TGAudioSessionType)type interrupted:(void (^)())interrupted
{
    NSArray *interruptedToInvoke = nil;
    id<SDisposable> result = nil;
    TGAudioSessionInterruptionToken *interruptionToken = [[TGAudioSessionInterruptionToken alloc] initWithBlock:interrupted];
    
    if (type == TGAudioSessionTypePlayVideo)
    {
        [TGTelegraphInstance.musicPlayer controlPause];
    }
    
    pthread_mutex_lock(&_mutex);
    {
        if (_currentType != TGAudioSessionTypeCall)
        {
            if (_isInterrupting)
            {
                interruptedToInvoke = @[interruptionToken];
            }
            else
            {
                if (_currentInterruptedArray == nil)
                    _currentInterruptedArray = [[NSMutableArray alloc] init];
                
                if (_currentClientIds == nil)
                    _currentClientIds = [[NSMutableArray alloc] init];
                
                int32_t clientId = _clientId++;
                
                if (_mixedRecordingToken != nil && type == TGAudioSessionTypePlayMusic)
                {
                    _currentActive = true;
                    _currentType = type;
                }
                else if (!_currentActive || _currentType != type)
                {
                    _currentActive = true;
                    _currentType = type;
                    
                    interruptedToInvoke = _mixedRecordingToken == nil ? [[NSArray alloc] initWithArray:_currentInterruptedArray] : [_currentInterruptedArray arrayByAddingObject:_mixedRecordingToken];
                    _mixedRecordingToken = nil;
                    [_currentInterruptedArray removeAllObjects];
                    [_currentClientIds removeAllObjects];
                    
                    NSError *error = nil;
                    
                    
                    bool shouldUseSpeaker = !(type == TGAudioSessionTypePlayAndRecordHeadphones ||
                                              type == TGAudioSessionTypePlayMusic ||
                                              type == TGAudioSessionTypePlayVideo ||
                                              type == TGAudioSessionTypePlayEmbedVideo ||
                                              type == TGAudioSessionTypeCall);

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
                    if (iosMajorVersion() >= 6)
                    {
                        AVAudioSession *session = [AVAudioSession sharedInstance];
                        [session
                         setCategory:[self nativeCategoryForType:type]
                         withOptions:(type == TGAudioSessionTypePlayAndRecord ||
                                      type == TGAudioSessionTypePlayAndRecordHeadphones ||
                                      type == TGAudioSessionTypeCall)
                         ? AVAudioSessionCategoryOptionAllowBluetooth
                         : 0
                         error:&error];

                        if (error != nil)
                            TGLog(@"(TGAudioSessionManager setting category %d error %@)", (int)type, error);

                        error = nil;
                        [session setMode:(type == TGAudioSessionTypeCall ? AVAudioSessionModeVoiceChat : AVAudioSessionModeDefault) error:&error];
                        if (error != nil)
                            TGLog(@"(TGAudioSessionManager setting mode error %@)", error);

                        error = nil;
                        if (type == TGAudioSessionTypeCall)
                        {
                            Float64 preferredRate = [TGAudioSessionManager callPreferredSampleRate];
                            OSStatus rateStatus = AudioSessionSetProperty(kAudioSessionProperty_PreferredHardwareSampleRate, sizeof(preferredRate), &preferredRate);
                            if (rateStatus != noErr)
                                TGLog(@"LAT audioSession preferredRate error %d", (int)rateStatus);

                            [session setPreferredIOBufferDuration:[TGAudioSessionManager callPreferredIOBufferDuration] error:&error];
                            if (error != nil)
                                TGLog(@"LAT audioSession preferredBuffer error %@", error);
                            error = nil;
                        }

                        [session setActive:true error:&error];
                        if (error != nil)
                            TGLog(@"(TGAudioSessionManager setting active error %@)", error);

                        if (type == TGAudioSessionTypeCall)
                        {
                            Float64 actualRate = 0.0;
                            UInt32 actualRateSize = sizeof(actualRate);
                            OSStatus actualRateStatus = AudioSessionGetProperty(kAudioSessionProperty_CurrentHardwareSampleRate, &actualRateSize, &actualRate);
                        }

                        error = nil;
                        [session overrideOutputAudioPort:(shouldUseSpeaker ? AVAudioSessionPortOverrideSpeaker : AVAudioSessionPortOverrideNone) error:&error];
                        if (error != nil)
                            TGLog(@"(TGAudioSessionManager override port error %@)", error);
                    }
                    else
#endif
                    {
                        OSStatus status = [self initializeLegacyAudioSession];
                        if (status != noErr)
                            TGLog(@"(TGAudioSessionManager legacy initialize error %d)", (int)status);

                        UInt32 category = (type == TGAudioSessionTypePlayAndRecord || type == TGAudioSessionTypePlayAndRecordHeadphones || type == TGAudioSessionTypeCall) ? kAudioSessionCategory_PlayAndRecord : kAudioSessionCategory_MediaPlayback;
                        status = AudioSessionSetProperty(kAudioSessionProperty_AudioCategory, sizeof(category), &category);
                        if (status == kAudioSessionNotInitialized && [self initializeLegacyAudioSession] == noErr)
                            status = AudioSessionSetProperty(kAudioSessionProperty_AudioCategory, sizeof(category), &category);
                        if (status != noErr)
                            TGLog(@"(TGAudioSessionManager legacy category error %d)", (int)status);

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
                        TGLegacyAudioSessionSetMode(type);
#endif

                        if (type == TGAudioSessionTypeCall)
                        {
                            Float64 preferredRate = [TGAudioSessionManager callPreferredSampleRate];
                            OSStatus rateStatus = AudioSessionSetProperty(kAudioSessionProperty_PreferredHardwareSampleRate, sizeof(preferredRate), &preferredRate);
                            if (rateStatus != noErr)
                                TGLog(@"LAT audioSession preferredRate error %d", (int)rateStatus);

                            Float32 preferredDuration = (Float32)[TGAudioSessionManager callPreferredIOBufferDuration];
                            OSStatus preferredStatus = AudioSessionSetProperty(kAudioSessionProperty_PreferredHardwareIOBufferDuration, sizeof(preferredDuration), &preferredDuration);
                            if (preferredStatus != noErr)
                                TGLog(@"LAT audioSession preferredBuffer legacyError %d", (int)preferredStatus);
                        }

                        status = AudioSessionSetActive(true);
                        if (status == kAudioSessionNotInitialized && [self initializeLegacyAudioSession] == noErr)
                        {
                            AudioSessionSetProperty(kAudioSessionProperty_AudioCategory, sizeof(category), &category);
                            status = AudioSessionSetActive(true);
                        }
                        if (status != noErr)
                            TGLog(@"(TGAudioSessionManager legacy active error %d)", (int)status);

                        if (category == kAudioSessionCategory_PlayAndRecord)
                        {
                            UInt32 route = shouldUseSpeaker ? kAudioSessionOverrideAudioRoute_Speaker : kAudioSessionOverrideAudioRoute_None;
                            status = AudioSessionSetProperty(kAudioSessionProperty_OverrideAudioRoute, sizeof(route), &route);
                            if (status != noErr)
                                TGLog(@"(TGAudioSessionManager legacy override port error %d)", (int)status);
                        }
                    }
                }
                
                [_currentInterruptedArray addObject:interruptionToken];
                [_currentClientIds addObject:@(clientId)];
                
                TGAudioSessionManager *manager = self;
                result = [[SBlockDisposable alloc] initWithBlock:^
                          {
                              [interruptionToken invalidate];
                              [manager endSessionForClientId:clientId];
                          }];
            }
        }
    }
    pthread_mutex_unlock(&_mutex);
    
    for (TGAudioSessionInterruptionToken *token in interruptedToInvoke)
    {
        [token invoke];
        [token invalidate];
    }
    
    return result;
}

- (id<SDisposable>)requestRecordingSessionMixedWithMusic:(TGAudioSessionType)type interrupted:(void (^)())interrupted
{
    NSMutableArray *interruptedToInvoke = [[NSMutableArray alloc] init];
    id<SDisposable> result = nil;
    TGAudioSessionInterruptionToken *interruptionToken = [[TGAudioSessionInterruptionToken alloc] initWithBlock:interrupted];
    
    pthread_mutex_lock(&_mutex);
    if (_currentType != TGAudioSessionTypeCall)
    {
        if (_isInterrupting)
            [interruptedToInvoke addObject:interruptionToken];
        else
        {
            if (_mixedRecordingToken != nil)
                [interruptedToInvoke addObject:_mixedRecordingToken];
            if (_currentActive && _currentType != TGAudioSessionTypePlayMusic)
            {
                [interruptedToInvoke addObjectsFromArray:_currentInterruptedArray];
                [_currentInterruptedArray removeAllObjects];
                [_currentClientIds removeAllObjects];
                _currentActive = false;
                _currentType = TGAudioSessionTypePlayMusic;
            }
            
            int32_t clientId = _clientId++;
            _mixedRecordingToken = interruptionToken;
            _mixedRecordingClientId = clientId;
            [self applyMixedRecordingCategoryWithSpeaker:type == TGAudioSessionTypePlayAndRecord];
            
            TGAudioSessionManager *manager = self;
            result = [[SBlockDisposable alloc] initWithBlock:^
            {
                [interruptionToken invalidate];
                [manager endMixedRecordingForClientId:clientId];
            }];
        }
    }
    pthread_mutex_unlock(&_mutex);
    
    for (TGAudioSessionInterruptionToken *token in interruptedToInvoke)
    {
        [token invoke];
        [token invalidate];
    }
    
    return result;
}

- (void)applyMixedRecordingCategoryWithSpeaker:(bool)speaker
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
    if (iosMajorVersion() >= 6)
    {
        NSUInteger options = AVAudioSessionCategoryOptionAllowBluetooth | AVAudioSessionCategoryOptionMixWithOthers;
        if (speaker)
            options |= AVAudioSessionCategoryOptionDefaultToSpeaker;
        AVAudioSession *session = [AVAudioSession sharedInstance];
        NSError *error = nil;
        [session overrideOutputAudioPort:AVAudioSessionPortOverrideNone error:NULL];
        [session setCategory:AVAudioSessionCategoryPlayAndRecord withOptions:options error:&error];
        if (error != nil)
            TGLog(@"(TGAudioSessionManager setting mixed category error %@)", error);
        
        [session setMode:AVAudioSessionModeDefault error:NULL];
        error = nil;
        [session setActive:true error:&error];
        if (error != nil)
            TGLog(@"(TGAudioSessionManager setting active error %@)", error);
        return;
    }
#endif
    [self initializeLegacyAudioSession];
    UInt32 category = kAudioSessionCategory_PlayAndRecord;
    OSStatus status = AudioSessionSetProperty(kAudioSessionProperty_AudioCategory, sizeof(category), &category);
    if (status != noErr)
        TGLog(@"(TGAudioSessionManager legacy mixed category error %d)", (int)status);
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    TGLegacyAudioSessionSetMode(TGAudioSessionTypePlayAndRecord);
#endif
    UInt32 enabled = 1;
    AudioSessionSetProperty(kAudioSessionProperty_OverrideCategoryMixWithOthers, sizeof(enabled), &enabled);
    if (speaker)
        AudioSessionSetProperty(kAudioSessionProperty_OverrideCategoryDefaultToSpeaker, sizeof(enabled), &enabled);
    status = AudioSessionSetActive(true);
    if (status != noErr)
        TGLog(@"(TGAudioSessionManager legacy active error %d)", (int)status);
}

- (void)restoreMusicCategory
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
    if (iosMajorVersion() >= 6)
    {
        NSError *error = nil;
        AVAudioSession *session = [AVAudioSession sharedInstance];
        [session setCategory:AVAudioSessionCategoryPlayback withOptions:0 error:&error];
        if (error != nil)
            TGLog(@"(TGAudioSessionManager restoring category error %@)", error);
        [session setActive:true error:NULL];
        return;
    }
#endif
    UInt32 disabled = 0;
    AudioSessionSetProperty(kAudioSessionProperty_OverrideCategoryMixWithOthers, sizeof(disabled), &disabled);
    UInt32 category = kAudioSessionCategory_MediaPlayback;
    OSStatus status = AudioSessionSetProperty(kAudioSessionProperty_AudioCategory, sizeof(category), &category);
    if (status != noErr)
        TGLog(@"(TGAudioSessionManager legacy restoring category error %d)", (int)status);
    AudioSessionSetActive(true);
}

- (void)endMixedRecordingForClientId:(int32_t)clientId
{
    pthread_mutex_lock(&_mutex);
    if (_mixedRecordingToken != nil && _mixedRecordingClientId == clientId)
    {
        _mixedRecordingToken = nil;
        if (_currentActive)
            [self restoreMusicCategory];
        else
            [self deactivateSession];
    }
    pthread_mutex_unlock(&_mutex);
}

- (void)deactivateSession
{
    TGAudioSessionType previousType = _currentType;
    _currentActive = false;
    _currentType = TGAudioSessionTypePlayMusic;
    
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
    if (iosMajorVersion() >= 6)
    {
        NSError *error = nil;
        AVAudioSession *session = [AVAudioSession sharedInstance];
        [session overrideOutputAudioPort:AVAudioSessionPortOverrideNone error:&error];
        if (error != nil)
            TGLog(@"(TGAudioSessionManager override port error %@)", error);

        error = nil;
        [session setCategory:[self nativeCategoryForType:_currentType] error:&error];
        if (error != nil)
            TGLog(@"(TGAudioSessionManager setting category error %@)", error);

        error = nil;
        [session setMode:AVAudioSessionModeDefault error:&error];
        if (error != nil)
            TGLog(@"(TGAudioSessionManager setting mode error %@)", error);

        error = nil;
        [session setActive:false withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:&error];
        if (error != nil && !([error.domain isEqualToString:@"NSOSStatusErrorDomain"] && error.code == (NSInteger)0x21616374))
            TGLog(@"(TGAudioSessionManager setting inactive error %@)", error);
    }
    else
#endif
    {
        if (previousType == TGAudioSessionTypePlayAndRecord || previousType == TGAudioSessionTypePlayAndRecordHeadphones || previousType == TGAudioSessionTypeCall)
        {
            UInt32 route = kAudioSessionOverrideAudioRoute_None;
            AudioSessionSetProperty(kAudioSessionProperty_OverrideAudioRoute, sizeof(route), &route);
        }
        UInt32 category = kAudioSessionCategory_MediaPlayback;
        AudioSessionSetProperty(kAudioSessionProperty_AudioCategory, sizeof(category), &category);
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
        TGLegacyAudioSessionSetMode(TGAudioSessionTypePlayMusic);
#endif
        OSStatus status = AudioSessionSetActive(false);
        if (status != noErr)
            TGLog(@"(TGAudioSessionManager legacy inactive error %d)", (int)status);
    }
}

- (void)cancelCurrentSession
{
    [self cancelCurrentSession:false];
}

- (void)cancelCurrentSession:(bool)interrupted
{
    if (interrupted)
    {
        bool ignore = false;
        
        pthread_mutex_lock(&_mutex);
        {
            if (_currentType == TGAudioSessionTypeCall ||
                _currentType == TGAudioSessionTypePlayEmbedVideo)
            {
                ignore = true;
            }
        }
        pthread_mutex_unlock(&_mutex);
        
        if (ignore)
            return;
    }
    
    NSArray *interruptedToInvoke = nil;
    
    pthread_mutex_lock(&_mutex);
    {
        _isInterrupting = true;
        NSMutableArray *tokens = [[NSMutableArray alloc] initWithArray:_currentInterruptedArray];
        if (_mixedRecordingToken != nil)
            [tokens addObject:_mixedRecordingToken];
        _mixedRecordingToken = nil;
        interruptedToInvoke = tokens;
    }
    pthread_mutex_unlock(&_mutex);
    
    for (TGAudioSessionInterruptionToken *token in interruptedToInvoke)
    {
        [token invoke];
        [token invalidate];
    }
    
    pthread_mutex_lock(&_mutex);
    {
        _isInterrupting = false;
        
        [_currentClientIds removeAllObjects];
        [_currentInterruptedArray removeAllObjects];
        
        [self deactivateSession];
    }
    pthread_mutex_unlock(&_mutex);
}

- (void)endSessionForClientId:(int32_t)clientId
{
    pthread_mutex_lock(&_mutex);
    {
        for (NSUInteger i = 0; i < _currentClientIds.count; i++)
        {
            if ([_currentClientIds[i] intValue] == clientId)
            {
                [_currentInterruptedArray removeObjectAtIndex:i];
                [_currentClientIds removeObjectAtIndex:i];
                
                break;
            }
        }
        
        if (_currentActive && _currentClientIds.count == 0)
        {
            if (_mixedRecordingToken != nil)
                _currentActive = false;
            else
                [self deactivateSession];
        }
    }
    pthread_mutex_unlock(&_mutex);
}

+ (SSignal *)routeChange
{
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        TGAudioSessionRouteChangePipe = [[SPipe alloc] init];
    });

    return TGAudioSessionRouteChangePipe.signalProducer();
}

- (void)emitRouteChange:(TGAudioSessionRouteChange)change
{
    [[self class] routeChange];
    TGAudioSessionRouteChangePipe.sink(@(change));
}

- (void)audioSessionRouteChanged:(NSNotification *)notification
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
    TGAudioSessionRouteChange change = TGAudioSessionRouteChangeOther;
    switch ([notification.userInfo[AVAudioSessionRouteChangeReasonKey] unsignedIntegerValue])
    {
        case AVAudioSessionRouteChangeReasonOldDeviceUnavailable:
            change = TGAudioSessionRouteChangePause;
            break;
        case AVAudioSessionRouteChangeReasonNewDeviceAvailable:
            change = TGAudioSessionRouteChangeResume;
            break;
        default:
            break;
    }
    [self emitRouteChange:change];
#endif
}

- (void)legacyAudioSessionInterruption:(UInt32)interruptionState
{
    if (interruptionState == kAudioSessionBeginInterruption)
    {
        [self cancelCurrentSession:true];
        [self emitRouteChange:TGAudioSessionRouteChangeOther];
    }
    else if (interruptionState == kAudioSessionEndInterruption)
    {
        pthread_mutex_lock(&_mutex);
        bool shouldReactivate = _currentActive && _currentType == TGAudioSessionTypeCall;
        pthread_mutex_unlock(&_mutex);

        if (shouldReactivate)
        {
            UInt32 category = kAudioSessionCategory_PlayAndRecord;
            AudioSessionSetProperty(kAudioSessionProperty_AudioCategory, sizeof(category), &category);
            AudioSessionSetActive(true);
            [self emitRouteChange:TGAudioSessionRouteChangeOther];
        }
    }
}

- (void)legacyAudioSessionRouteChanged:(NSNumber *)reason
{
    TGAudioSessionRouteChange change = TGAudioSessionRouteChangeOther;
    switch ([reason intValue])
    {
        case kAudioSessionRouteChangeReason_OldDeviceUnavailable:
            change = TGAudioSessionRouteChangePause;
            break;
        case kAudioSessionRouteChangeReason_NewDeviceAvailable:
            change = TGAudioSessionRouteChangeResume;
            break;
        default:
            break;
    }
    [self emitRouteChange:change];
}

- (void)legacyAudioSessionInterruptionNumber:(NSNumber *)interruptionState
{
    [self legacyAudioSessionInterruption:[interruptionState unsignedIntValue]];
}

- (void)audioSessionInterruption:(NSNotification *)__unused notification
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
    if (iosMajorVersion() < 6)
        return;
    
    NSNumber *interruptionType =
    (NSNumber *)notification.userInfo[AVAudioSessionInterruptionTypeKey];
    
    if ([interruptionType intValue] == AVAudioSessionInterruptionTypeBegan)
    {
        [self cancelCurrentSession:true];
    }
#endif
}

- (void)applyRoute:(TGAudioRoute *)route
{
    if (route == nil)
        return;

#if __IPHONE_OS_VERSION_MAX_ALLOWED < 60000
    UInt32 value = [route.uid isEqualToString:@"speaker"] ? kAudioSessionOverrideAudioRoute_Speaker : kAudioSessionOverrideAudioRoute_None;
    OSStatus status = AudioSessionSetProperty(kAudioSessionProperty_OverrideAudioRoute, sizeof(value), &value);
    if (status != noErr)
        TGLog(@"(TGAudioSessionManager legacy apply route error %d)", (int)status);
    [self emitRouteChange:TGAudioSessionRouteChangeOther];
    return;
#else
    if (iosMajorVersion() < 6)
    {
        UInt32 value = [route.uid isEqualToString:@"speaker"] ? kAudioSessionOverrideAudioRoute_Speaker : kAudioSessionOverrideAudioRoute_None;
        OSStatus status = AudioSessionSetProperty(kAudioSessionProperty_OverrideAudioRoute, sizeof(value), &value);
        if (status != noErr)
            TGLog(@"(TGAudioSessionManager legacy apply route error %d)", (int)status);
        [self emitRouteChange:TGAudioSessionRouteChangeOther];
        return;
    }

    NSError *error = nil;
    AVAudioSession *session = [AVAudioSession sharedInstance];

    if ([route.uid isEqualToString:@"builtin"])
    {
        [session overrideOutputAudioPort:AVAudioSessionPortOverrideNone error:&error];

        if (iosMajorVersion() >= 7)
        {
            NSArray *inputs = [session availableInputs];
            for (AVAudioSessionPortDescription *input in inputs)
            {
                if ([input.portType isEqualToString:AVAudioSessionPortBuiltInMic])
                {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
                    [session setPreferredInput:input error:&error];
#endif
                    break;
                }
            }
        }
    }
    else if ([route.uid isEqualToString:@"speaker"])
    {
        [session overrideOutputAudioPort:AVAudioSessionPortOverrideSpeaker error:&error];
    }
    else if (iosMajorVersion() >= 7)
    {
        [session overrideOutputAudioPort:AVAudioSessionPortOverrideNone error:&error];
        NSArray *inputs = [session availableInputs];
        for (AVAudioSessionPortDescription *input in inputs)
        {
            if ([input.UID isEqualToString:route.uid])
            {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
                [session setPreferredInput:input error:&error];
#endif
                break;
            }
        }
    }

    if (error != nil)
    TGLog(@"(TGAudioSessionManager apply route error %@)", error);

    [self emitRouteChange:TGAudioSessionRouteChangeOther];
#endif
}

@end

static void TGLegacyAudioSessionInterruptionListener(void *clientData, UInt32 interruptionState)
{
    TGAudioSessionManager *manager = (__bridge TGAudioSessionManager *)clientData;
    if (manager == nil)
        return;

    if ([NSThread isMainThread])
        [manager legacyAudioSessionInterruption:interruptionState];
    else
        [manager performSelectorOnMainThread:@selector(legacyAudioSessionInterruptionNumber:) withObject:[[NSNumber alloc] initWithUnsignedInt:interruptionState] waitUntilDone:false];
}

static void TGLegacyAudioSessionRouteListener(void *clientData, AudioSessionPropertyID propertyId, UInt32 propertySize, const void *propertyValue)
{
    if (propertyId != kAudioSessionProperty_AudioRouteChange)
        return;

    TGAudioSessionManager *manager = (__bridge TGAudioSessionManager *)clientData;
    if (manager == nil)
        return;

    NSNumber *reason = nil;
    if (propertyValue != NULL && propertySize >= sizeof(CFDictionaryRef))
        reason = ((__bridge NSDictionary *)propertyValue)[@kAudioSession_AudioRouteChangeKey_Reason];

    if ([NSThread isMainThread])
        [manager legacyAudioSessionRouteChanged:reason];
    else
        [manager performSelectorOnMainThread:@selector(legacyAudioSessionRouteChanged:) withObject:reason waitUntilDone:false];
}


@interface TGAudioRoute ()
{
    bool _isBluetooth;
}

@end

@implementation TGAudioRoute

static NSString *deviceModel = nil;

+ (void)load
{
    @autoreleasepool
    {
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^
                      {
                          deviceModel = [UIDevice currentDevice].model;
                      });
    }
}

+ (instancetype)routeForBuiltIn:(bool)headphones
{
    TGAudioRoute *route = [[TGAudioRoute alloc] init];
    route->_name = headphones
    ? TGLocalized(@"Call.AudioRouteHeadphones")
    : deviceModel;
    route->_uid = @"builtin";
    route->_isBuiltIn = true;
    route->_isHeadphones = headphones;
    
    return route;
}

+ (instancetype)routeForSpeaker
{
    NSString *deviceModel = [UIDevice currentDevice].model;
    
    if (![deviceModel isEqualToString:@"iPhone"])
        return nil;
    
    TGAudioRoute *route = [[TGAudioRoute alloc] init];
    route->_name = TGLocalized(@"Call.AudioRouteSpeaker");
    route->_uid = @"speaker";
    route->_isLoudspeaker = true;
    
    return route;
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
+ (instancetype)routeWithDescription:(AVAudioSessionPortDescription *)description
{
    TGAudioRoute *route = [[TGAudioRoute alloc] init];
    route->_name = description.portName;
    route->_uid = description.UID;
    route->_isBluetooth = [[self bluetoothTypes] containsObject:description.portType];
    
    return route;
}

+ (NSArray *)bluetoothTypes
{
    NSMutableArray *bluetoothTypes = [NSMutableArray arrayWithObjects:AVAudioSessionPortBluetoothHFP, AVAudioSessionPortBluetoothA2DP, nil];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
    if (iosMajorVersion() >= 7)
        [bluetoothTypes addObject:AVAudioSessionPortBluetoothLE];
#endif
    return bluetoothTypes;
}
#endif

@end
