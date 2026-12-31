/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "TGNativeAudioPlayer.h"
#import "OGMediaStreamServer.h"
#import "../OnegramPlatform/OGPlatformVersion.h"
#import <math.h>
#import <string.h>
#import "TGOnegramSettings.h"
#import "TGOnegramPitchShifter.h"

#import "../submodules/LegacyComponents/LegacyComponents/ASQueue.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGObserverProxy.h"

@interface TGNativeAudioPlayer () <AVAudioPlayerDelegate>
{
    CGFloat _rate;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    NSURL *_streamURL;
    OGMediaFetchSession *_streamSession;
    NSTimeInterval _lastProgressTime;
    NSTimeInterval _lastProgressPosition;
    OGMediaFetchObserver *_bufferObserver;
    id _headDemand;
    id _tailDemand;
    int64_t _headLength;
    bool _streamPlaying;
    bool _pendingSeek;
    bool _seeking;
    bool _pendingStart;
    NSUInteger _streamGeneration;
    NSUInteger _retryCount;
    NSTimeInterval _retryPosition;
    TGObserverProxy *_failureObserver;
    TGObserverProxy *_resetObserver;
    AVPlayerItem *_currentItem;
    TGObserverProxy *_didPlayToEndObserver;
    AVPlayerItem *_upcomingItem;
    TGObserverProxy *_upcomingEndObserver;
    bool _itemVolumeAdjusted;
#else
    AVAudioPlayer *_upcomingItem;
#endif
    NSString *_activePath;
    NSString *_upcomingPath;
    bool _ogMusic;
    id _ogPitchObserver;
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
@property (atomic, strong, readwrite) AVPlayer *player;
@property (atomic) NSTimeInterval streamPosition;
#endif

@end

static NSString *OGCompatPlayablePath(NSString *path)
{
    if (path.length == 0)
        return nil;

    NSArray *playable = @[@"mp3", @"aac", @"m4a", @"mov", @"mp4"];
    if ([playable containsObject:path.pathExtension.lowercaseString])
        return path;

    NSString *linkedPath = [path stringByAppendingPathExtension:@"mp3"];
    [[NSFileManager defaultManager] createSymbolicLinkAtPath:linkedPath withDestinationPath:path error:nil];
    return linkedPath;
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
static void OGCompatApplyLegacyRate(AVAudioPlayer *player, CGFloat rate)
{
    SEL enableRateSelector = NSSelectorFromString(@"setEnableRate:");
    if ([player respondsToSelector:enableRateSelector])
    {
        void (*setEnabled)(id, SEL, BOOL) = (void (*)(id, SEL, BOOL))[player methodForSelector:enableRateSelector];
        if (setEnabled != NULL)
            setEnabled(player, enableRateSelector, YES);
    }
    SEL rateSelector = NSSelectorFromString(@"setRate:");
    if ([player respondsToSelector:rateSelector])
    {
        void (*setRate)(id, SEL, float) = (void (*)(id, SEL, float))[player methodForSelector:rateSelector];
        if (setRate != NULL)
            setRate(player, rateSelector, (float)rate);
    }
}
#endif

@implementation TGNativeAudioPlayer

- (instancetype)initWithPath:(NSString *)path music:(bool)music controlAudioSession:(bool)controlAudioSession
{
    self = [super initWithMusic:music controlAudioSession:controlAudioSession];
    if (self != nil)
    {
        _rate = 1.0f;
        _ogMusic = music;
        
        __autoreleasing NSError *error = nil;
        NSString *realPath = OGCompatPlayablePath(path);
        _activePath = [realPath copy];
        [self og_observePitchChanges];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
        [self og_compat_beginWithItem:[self og_compat_itemForPath:realPath]];
#else
        _player = [[AVAudioPlayer alloc] initWithContentsOfURL:[NSURL fileURLWithPath:realPath] error:&error];
        [_player setDelegate:self];
        [_player prepareToPlay];
#endif
        
        if (_player == nil || error != nil)
        {
            [self cleanupWithError];
        }
    }
    return self;
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
- (instancetype)initWithStream:(OGMediaStream *)stream music:(bool)music controlAudioSession:(bool)controlAudioSession
{
    self = [self initWithURL:stream.URL music:music controlAudioSession:controlAudioSession];
    if (self == nil)
        return nil;
    _streamSession = stream.session;
    if (_streamSession.descriptor.sourceFactory != nil && [stream.URL.pathExtension.lowercaseString isEqualToString:@"mp3"] && !stream.isComplete)
    {
        int64_t size = _streamSession.descriptor.size;
        if (size > 0)
        {
            _headLength = MIN(size, 128 * 1024);
            _headDemand = [_streamSession addDemandFrom:0 to:_headLength priority:OGMediaFetchPriorityPlayback];
            _tailDemand = [_streamSession addDemandFrom:MAX(0, size - 65536) to:size priority:OGMediaFetchPriorityPlayback];
            __weak TGNativeAudioPlayer *weakSelf = self;
            _bufferObserver = [[OGMediaFetchObserver alloc] init];
            _bufferObserver.updated = ^{
                [[TGAudioPlayer _playerQueue] dispatchOnQueue:^{
                    TGNativeAudioPlayer *player = weakSelf;
                    if (player != nil && player->_streamPlaying && player->_bufferObserver != nil)
                        [player checkStream];
                }];
            };
            dispatch_block_t updated = _bufferObserver.updated;
            _bufferObserver.completed = ^(__unused NSString *path, __unused NSData *data){
                updated();
            };
            _bufferObserver.failed = ^{
                [[TGAudioPlayer _playerQueue] dispatchOnQueue:^{
                    [weakSelf streamBufferFailed];
                }];
            };
            [_streamSession addObserver:_bufferObserver];
            dispatch_async(OGMediaFetchQueue(), updated);
        }
    }
    return self;
}

- (instancetype)initWithURL:(NSURL *)url music:(bool)music controlAudioSession:(bool)controlAudioSession
{
    if (url == nil)
        return nil;
    self = [super initWithMusic:music controlAudioSession:controlAudioSession];
    if (self != nil)
    {
        _rate = 1.0f;
        _ogMusic = music;
        _streamURL = url;
        _player = [[AVQueuePlayer alloc] initWithItems:@[]];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
        if (OGPlatformMajorVersion() >= 6)
            _resetObserver = [[TGObserverProxy alloc] initWithTarget:self targetSelector:@selector(streamFailed:) name:AVAudioSessionMediaServicesWereResetNotification];
#endif
    }
    return self;
}

- (void)releaseStreamDemands
{
    if (_bufferObserver != nil)
    {
        [_streamSession removeObserver:_bufferObserver];
        [_streamSession removeDemand:_headDemand];
        [_streamSession removeDemand:_tailDemand];
        _bufferObserver = nil;
        _headDemand = nil;
        _tailDemand = nil;
    }
}

- (void)streamBufferFailed
{
    if (_bufferObserver == nil)
        return;
    [self releaseStreamDemands];
    TGLog(@"[TGNativeAudioPlayer MP3 buffer failed]");
    if (_streamPlaying)
    {
        _streamPlaying = false;
        _streamGeneration++;
        [self _endAudioSession];
        [self _notifyPaused];
    }
}

- (bool)streamBufferReady
{
    if (_bufferObserver == nil || _streamSession.isComplete)
        return true;
    int64_t size = _streamSession.descriptor.size;
    int64_t available = [_streamSession availableLengthAtOffset:0];
    int64_t tail = MIN(size, 65536);
    if (available < _headLength || [_streamSession availableLengthAtOffset:size - tail] < tail)
        return false;
    uint8_t header[10];
    if (size >= 10 && [_streamSession readAtOffset:0 buffer:header length:10] == 10 &&
        memcmp(header, "ID3", 3) == 0 && ((header[6] | header[7] | header[8] | header[9]) & 0x80) == 0)
    {
        int64_t tagEnd = 10 + (header[6] << 21) + (header[7] << 14) + (header[8] << 7) + header[9];
        int64_t needed = MIN(size, tagEnd + 128 * 1024);
        if (available < needed)
        {
            _headLength = needed;
            [_streamSession updateDemand:_headDemand from:0 to:needed priority:OGMediaFetchPriorityPlayback];
            return false;
        }
    }
    return true;
}

- (void)scheduleStreamCheck:(NSTimeInterval)delay
{
    NSUInteger generation = _streamGeneration;
    __weak TGNativeAudioPlayer *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), [[TGAudioPlayer _playerQueue] nativeQueue], ^{
        TGNativeAudioPlayer *player = weakSelf;
        if (player != nil && player->_streamGeneration == generation && player->_streamPlaying)
            [player checkStream];
    });
}

- (void)streamFailed:(NSNotification *)notification
{
    [[TGAudioPlayer _playerQueue] dispatchOnQueue:^{
        if (_currentItem == nil)
            return;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40300
        if ([notification.name isEqualToString:AVPlayerItemFailedToPlayToEndTimeNotification])
        {
            if (notification.object != _currentItem)
                return;
            TGLog(@"[TGNativeAudioPlayer failed to play to end: %@]", notification.userInfo[AVPlayerItemFailedToPlayToEndTimeErrorKey]);
        }
#endif
        [self recoverStream];
    }];
}

- (void)recoverStream
{
    TGLog(@"[TGNativeAudioPlayer stream failure at %.2f: %@]", self.streamPosition, _currentItem.error ?: _player.error);
    _streamGeneration++;
    _failureObserver = nil;
    _didPlayToEndObserver = nil;
    [_player pause];
    self.player = nil;
    _currentItem = nil;
    _seeking = false;
    _lastProgressTime = 0.0;
    _pendingSeek = self.streamPosition > 0.0;
    _pendingStart = true;
    if (!_streamPlaying)
        return;
    if (_retryCount >= 2)
    {
        _streamPlaying = false;
        [self _endAudioSession];
        [self _notifyPaused];
        return;
    }
    _retryPosition = self.streamPosition;
    _retryCount++;
    [self scheduleStreamCheck:_retryCount];
}

- (void)recordStreamPosition
{
    if (_currentItem.status != AVPlayerItemStatusReadyToPlay || _pendingSeek || _seeking)
        return;
    NSTimeInterval position = CMTimeGetSeconds(_currentItem.currentTime);
    if (isfinite(position) && position >= 0.0)
        self.streamPosition = position;
}

- (void)checkStream
{
    if (_currentItem == nil)
    {
        if (![self streamBufferReady])
            return;
        [self releaseStreamDemands];
        if (_player == nil || _player.status == AVPlayerStatusFailed)
            self.player = [[AVQueuePlayer alloc] initWithItems:@[]];
        _currentItem = [[AVPlayerItem alloc] initWithURL:_streamURL];
        if (_currentItem == nil || _player == nil)
        {
            [self recoverStream];
            return;
        }
        _didPlayToEndObserver = [self og_compat_endObserverForItem:_currentItem];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40300
        _failureObserver = [[TGObserverProxy alloc] initWithTarget:self targetSelector:@selector(streamFailed:) name:AVPlayerItemFailedToPlayToEndTimeNotification object:_currentItem];
#endif
        _player.actionAtItemEnd = AVPlayerActionAtItemEndPause;
        [(AVQueuePlayer *)_player insertItem:_currentItem afterItem:nil];
    }
    if (_currentItem.status == AVPlayerItemStatusFailed || _player.status == AVPlayerStatusFailed)
    {
        [self recoverStream];
        return;
    }
    if (_currentItem.status == AVPlayerItemStatusReadyToPlay)
    {
        if (_pendingSeek)
        {
            CMTime time = CMTimeMakeWithSeconds(self.streamPosition, NSEC_PER_SEC);
            _pendingSeek = false;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
            if (OGPlatformMajorVersion() >= 5)
            {
                _seeking = true;
                NSUInteger generation = _streamGeneration;
                __weak TGNativeAudioPlayer *weakSelf = self;
                [_currentItem seekToTime:time toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero completionHandler:^(BOOL finished){
                    [[TGAudioPlayer _playerQueue] dispatchOnQueue:^{
                        TGNativeAudioPlayer *player = weakSelf;
                        if (player == nil || player->_streamGeneration != generation)
                            return;
                        player->_seeking = false;
                        if (!finished)
                            [player recoverStream];
                    }];
                }];
            }
            else
#endif
                [_currentItem seekToTime:time toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
        }
        if (_pendingStart)
        {
            _pendingStart = false;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
            if (OGPlatformMajorVersion() >= 7)
                _currentItem.audioTimePitchAlgorithm = [TGOnegramSettings boolForKey:TGOnegramSettingPlayerPreservePitch] ? AVAudioTimePitchAlgorithmTimeDomain : AVAudioTimePitchAlgorithmVarispeed;
#endif
            _player.rate = (float)_rate;
        }
        else
        {
            [self recordStreamPosition];
            if (self.streamPosition > _retryPosition + 5.0)
                _retryCount = 0;
        }
    }
    if (!_streamPlaying || _currentItem == nil)
        return;
    if (_streamSession.isComplete && _rate > 0.0f)
    {
        NSTimeInterval now = OGPlatformSystemUptime();
        if (_lastProgressTime == 0.0 || self.streamPosition != _lastProgressPosition)
        {
            _lastProgressPosition = self.streamPosition;
            _lastProgressTime = now;
        }
        else if (now - _lastProgressTime >= 10.0)
        {
            TGLog(@"[TGNativeAudioPlayer no progress on complete stream]");
            [self recoverStream];
            return;
        }
    }
    [self scheduleStreamCheck:_currentItem.status == AVPlayerItemStatusReadyToPlay ? 0.5 : 0.1];
}
#endif

- (void)og_compat_forgetUpcoming
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    _upcomingEndObserver = nil;
#endif
    _upcomingItem = nil;
    _upcomingPath = nil;
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
- (AVPlayerItem *)og_compat_itemForPath:(NSString *)path
{
    AVPlayerItem *item = [[AVPlayerItem alloc] initWithURL:[NSURL fileURLWithPath:path]];
    if (_ogMusic)
        [TGOnegramPitchShifter applyCurrentPitchToPlayerItem:item];
    return item;
}

- (TGObserverProxy *)og_compat_endObserverForItem:(AVPlayerItem *)item
{
    return [[TGObserverProxy alloc] initWithTarget:self targetSelector:@selector(playerItemDidPlayToEndTime:) name:AVPlayerItemDidPlayToEndTimeNotification object:item];
}

- (void)og_compat_beginWithItem:(AVPlayerItem *)item
{
    _currentItem = item;
    if (item == nil)
        return;

    _player = [[AVQueuePlayer alloc] initWithItems:@[item]];
    _didPlayToEndObserver = [self og_compat_endObserverForItem:item];
}
#endif

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
- (void)og_compat_promoteUpcoming
{
    _currentItem = _upcomingItem;
    _activePath = _upcomingPath;
    _didPlayToEndObserver = _upcomingEndObserver;
    [self og_compat_forgetUpcoming];
}

- (bool)og_compat_restartQueueWithPath:(NSString *)path
{
    AVPlayerItem *freshItem = [self og_compat_itemForPath:path];
    if (freshItem == nil)
        return false;

    AVQueuePlayer *audioQueue = (AVQueuePlayer *)_player;
    [audioQueue removeAllItems];
    [audioQueue insertItem:freshItem afterItem:nil];

    _didPlayToEndObserver = nil;
    [self og_compat_forgetUpcoming];
    _currentItem = freshItem;
    _activePath = [path copy];
    _didPlayToEndObserver = [self og_compat_endObserverForItem:freshItem];
    return true;
}

- (bool)og_compat_stageUpcomingPath:(NSString *)path
{
    AVQueuePlayer *audioQueue = (AVQueuePlayer *)_player;
    if (_upcomingItem != nil)
    {
        [audioQueue removeItem:_upcomingItem];
        [self og_compat_forgetUpcoming];
    }

    AVPlayerItem *stagedItem = [self og_compat_itemForPath:path];
    if (stagedItem == nil || ![audioQueue canInsertItem:stagedItem afterItem:_currentItem])
        return false;

    [audioQueue insertItem:stagedItem afterItem:_currentItem];
    _upcomingItem = stagedItem;
    _upcomingPath = [path copy];
    _upcomingEndObserver = [self og_compat_endObserverForItem:stagedItem];
    return true;
}
#else
- (AVAudioPlayer *)og_compat_playerForPath:(NSString *)path
{
    NSError *error = nil;
    AVAudioPlayer *candidate = [[AVAudioPlayer alloc] initWithContentsOfURL:[NSURL fileURLWithPath:path] error:&error];
    if (candidate == nil || error != nil)
        return nil;
    return candidate;
}

- (void)og_compat_attachLegacyPlayer:(AVAudioPlayer *)player
{
    [player setDelegate:self];
    [player prepareToPlay];
    OGCompatApplyLegacyRate(player, _rate);
}

- (AVAudioPlayer *)og_compat_preparedPlayerForPath:(NSString *)path
{
    AVAudioPlayer *candidate = [self og_compat_playerForPath:path];
    if (candidate != nil)
        [self og_compat_attachLegacyPlayer:candidate];
    return candidate;
}

- (bool)og_compat_restartLegacyWithPath:(NSString *)path reusingUpcoming:(bool)reusingUpcoming
{
    if ([_activePath isEqualToString:path])
        return true;

    AVAudioPlayer *nextPlayer = reusingUpcoming ? _upcomingItem : [self og_compat_playerForPath:path];
    if (nextPlayer == nil)
        return false;

    [_player stop];
    [_player setDelegate:nil];
    _player = nextPlayer;
    [self og_compat_attachLegacyPlayer:_player];
    _activePath = [path copy];
    [self og_compat_forgetUpcoming];
    return true;
}
#endif

- (bool)swapToTrackAtPath:(NSString *)sourcePath
{
    NSString *resolvedPath = OGCompatPlayablePath(sourcePath);
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    if (_streamURL != nil)
        return false;
#endif
    if (_player == nil || resolvedPath.length == 0)
        return false;

    __block bool swapped = false;
    [[TGAudioPlayer _playerQueue] dispatchOnQueue:^
    {
        bool upcomingMatches = _upcomingItem != nil && [_upcomingPath isEqualToString:resolvedPath];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
        if (upcomingMatches && ((AVQueuePlayer *)_player).currentItem == _upcomingItem)
        {
            [self og_compat_promoteUpcoming];
            swapped = true;
            return;
        }
        swapped = [self og_compat_restartQueueWithPath:resolvedPath];
#else
        swapped = [self og_compat_restartLegacyWithPath:resolvedPath reusingUpcoming:upcomingMatches];
#endif
    } synchronous:true];
    return swapped;
}

- (bool)enqueueFollowingTrackAtPath:(NSString *)sourcePath
{
    NSString *resolvedPath = OGCompatPlayablePath(sourcePath);
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    if (_streamURL != nil)
        return false;
#endif
    if (_player == nil || resolvedPath.length == 0)
        return false;

    __block bool queued = false;
    [[TGAudioPlayer _playerQueue] dispatchOnQueue:^
    {
        if ([_activePath isEqualToString:resolvedPath] || [_upcomingPath isEqualToString:resolvedPath])
        {
            queued = true;
            return;
        }

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
        queued = [self og_compat_stageUpcomingPath:resolvedPath];
#else
        AVAudioPlayer *stagedPlayer = [self og_compat_preparedPlayerForPath:resolvedPath];
        if (stagedPlayer != nil)
        {
            _upcomingItem = stagedPlayer;
            _upcomingPath = [resolvedPath copy];
            queued = true;
        }
#endif
    } synchronous:true];
    return queued;
}

- (void)dealloc
{
    if (_ogPitchObserver != nil)
        [[NSNotificationCenter defaultCenter] removeObserver:_ogPitchObserver];
    [self cleanup];
}

- (void)og_observePitchChanges
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    if (!_ogMusic || _ogPitchObserver != nil || ![TGOnegramPitchShifter isAvailable])
        return;
    __weak TGNativeAudioPlayer *weakSelf = self;
    _ogPitchObserver = [[NSNotificationCenter defaultCenter] addObserverForName:TGOnegramSettingsDidChangeNotification object:nil queue:nil usingBlock:^(NSNotification *notification)
    {
        if (![notification.userInfo[TGOnegramSettingsChangedKey] isEqual:TGOnegramSettingPlayerPitch])
            return;
        [[TGAudioPlayer _playerQueue] dispatchOnQueue:^
        {
            __strong TGNativeAudioPlayer *strongSelf = weakSelf;
            if (strongSelf == nil || strongSelf->_activePath.length == 0)
                return;
            [TGOnegramPitchShifter applyCurrentPitchToPlayerItem:strongSelf->_currentItem];
            [TGOnegramPitchShifter applyCurrentPitchToPlayerItem:strongSelf->_upcomingItem];
        }];
    }];
#endif
}

- (void)cleanupWithError
{
    [self cleanup];
}

- (void)cleanup
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    [self releaseStreamDemands];
    AVPlayer *player = _player;
#else
    AVAudioPlayer *player = _player;
    [player setDelegate:nil];
    [_upcomingItem setDelegate:nil];
    [self og_compat_forgetUpcoming];
#endif
    _player = nil;
    
    [[TGAudioPlayer _playerQueue] dispatchOnQueue:^
    {
        [player pause];
    }];
    
    [self _endAudioSessionFinal];
}

- (void)playFromPosition:(NSTimeInterval)position
{
    [[TGAudioPlayer _playerQueue] dispatchOnQueue:^
    {
        [self _beginAudioSession];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
        if (_streamURL != nil)
        {
            if (!_streamPlaying)
                _retryCount = 0;
            _streamPlaying = true;
            _streamGeneration++;
            _lastProgressTime = 0.0;
            if (_seeking)
            {
                _seeking = false;
                _pendingSeek = true;
            }
            _pendingStart = true;
            if (position >= 0.0)
            {
                self.streamPosition = position;
                _pendingSeek = true;
            }
            [self checkStream];
            return;
        }
#endif
        
        if (position >= 0.0) {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
            CMTime targetTime = CMTimeMakeWithSeconds(position, NSEC_PER_SEC);
            [_currentItem seekToTime:targetTime toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
#else
            [_player setCurrentTime:MAX(0.0, MIN(position, [_player duration]))];
#endif
        }
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
        if (iosMajorVersion() >= 7)
            _currentItem.audioTimePitchAlgorithm = [TGOnegramSettings boolForKey:TGOnegramSettingPlayerPreservePitch] ? AVAudioTimePitchAlgorithmTimeDomain : AVAudioTimePitchAlgorithmVarispeed;
#endif
        if (_ogMusic && _activePath.length != 0)
        {
            [TGOnegramPitchShifter applyCurrentPitchToPlayerItem:_currentItem];
            [TGOnegramPitchShifter applyCurrentPitchToPlayerItem:_upcomingItem];
        }
        [_player play];
        _player.rate = (float)_rate;
#else
        OGCompatApplyLegacyRate(_player, _rate);
        [_player play];
#endif
    }];
}

- (void)pause:(void (^)())completion
{
    [[TGAudioPlayer _playerQueue] dispatchOnQueue:^
    {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
        if (_streamURL != nil)
        {
            _streamPlaying = false;
            _streamGeneration++;
            [self recordStreamPosition];
        }
#endif
        [_player pause];
        [self _endAudioSession];
        if (completion) {
            completion();
        }
    }];
}

- (void)stop
{
    [self pause:nil];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    if (_streamURL != nil)
    {
        [[TGAudioPlayer _playerQueue] dispatchOnQueue:^{
            [self releaseStreamDemands];
            _streamSession = nil;
            _resetObserver = nil;
            _failureObserver = nil;
            _didPlayToEndObserver = nil;
            [(AVQueuePlayer *)_player removeAllItems];
            _currentItem = nil;
        }];
    }
#endif
}

- (void)setRate:(CGFloat)rate
{
    [[TGAudioPlayer _playerQueue] dispatchOnQueue:^
    {
        _rate = rate;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
        bool playing = _streamURL != nil ? _streamPlaying && !_pendingStart : _player.rate > FLT_EPSILON;
        if (playing)
            [_player setRate:(float)rate];
#else
        OGCompatApplyLegacyRate(_player, rate);
        OGCompatApplyLegacyRate(_upcomingItem, rate);
#endif
    }];
}

- (void)setVolume:(float)volume
{
    [super setVolume:volume];
    [(id)_player setVolume:volume];
}

- (void)fadeFromVolume:(float)startVolume toVolume:(float)endVolume duration:(NSTimeInterval)duration
{
    if (endVolume <= 0.0f)
        [self discardUpcomingTrack];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    if (_player != nil && ![_player respondsToSelector:@selector(setVolume:)])
    {
        [[TGAudioPlayer _playerQueue] dispatchOnQueue:^
        {
            [self rampItemVolumeFrom:startVolume to:endVolume duration:duration];
        }];
        return;
    }
#endif
    [super fadeFromVolume:startVolume toVolume:endVolume duration:duration];
}

- (void)discardUpcomingTrack
{
    [[TGAudioPlayer _playerQueue] dispatchOnQueue:^
    {
        if (_upcomingItem == nil)
            return;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
        [(AVQueuePlayer *)_player removeItem:_upcomingItem];
#endif
        [self og_compat_forgetUpcoming];
    }];
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
- (void)rampItemVolumeFrom:(float)startVolume to:(float)endVolume duration:(NSTimeInterval)duration
{
    bool adjusts = duration > 0.0 || endVolume != 1.0f;
    if (!adjusts && !_itemVolumeAdjusted)
        return;
    NSArray *tracks = [_currentItem.asset tracksWithMediaType:AVMediaTypeAudio];
    if (tracks.count == 0)
        return;
    NSMutableDictionary *currentParameters = [[NSMutableDictionary alloc] init];
    for (AVAudioMixInputParameters *parameters in _currentItem.audioMix.inputParameters)
        currentParameters[@(parameters.trackID)] = parameters;
    CMTime currentTime = _currentItem.currentTime;
    CMTimeRange range = CMTimeRangeMake(CMTIME_IS_NUMERIC(currentTime) ? currentTime : kCMTimeZero, CMTimeMakeWithSeconds(duration * _rate, NSEC_PER_SEC));
    NSMutableArray *updatedParameters = [[NSMutableArray alloc] init];
    for (AVAssetTrack *track in tracks)
    {
        AVMutableAudioMixInputParameters *parameters = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
        if ([parameters respondsToSelector:@selector(setAudioTapProcessor:)])
            parameters.audioTapProcessor = [(AVAudioMixInputParameters *)currentParameters[@(track.trackID)] audioTapProcessor];
#endif
        if (duration > 0.0)
            [parameters setVolumeRampFromStartVolume:startVolume toEndVolume:endVolume timeRange:range];
        else
            [parameters setVolume:endVolume atTime:kCMTimeZero];
        [updatedParameters addObject:parameters];
    }
    AVMutableAudioMix *audioMix = [AVMutableAudioMix audioMix];
    audioMix.inputParameters = updatedParameters;
    _currentItem.audioMix = audioMix;
    _itemVolumeAdjusted = adjusts;
}
#endif

- (NSTimeInterval)currentPositionSync:(bool)sync
{
    __block NSTimeInterval result = 0.0;
    
    dispatch_block_t block = ^
    {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
        if (_streamURL != nil)
        {
            if (sync)
                [self recordStreamPosition];
            result = self.streamPosition;
        }
        else
            result = CMTimeGetSeconds(_currentItem.currentTime);
#else
        result = [_player currentTime];
#endif
    };
    
    if (sync)
        [[TGAudioPlayer _playerQueue] dispatchOnQueue:block synchronous:true];
    else
        block();
    
    return result;
}

- (NSTimeInterval)duration
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    if (_streamURL != nil)
    {
        AVPlayerItem *item = self.player.currentItem;
        return item.status == AVPlayerItemStatusReadyToPlay ? CMTimeGetSeconds(item.duration) : 0.0;
    }
    return CMTimeGetSeconds(_currentItem.duration);
#else
    return [_player duration];
#endif
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)__unused flag
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
    [[TGAudioPlayer _playerQueue] dispatchOnQueue:^
    {
        if (player != _player)
            return;
        if (_upcomingItem != nil)
        {
            [_player setDelegate:nil];
            _player = _upcomingItem;
            _activePath = _upcomingPath;
            [self og_compat_forgetUpcoming];
            [_player setDelegate:self];
            OGCompatApplyLegacyRate(_player, _rate);
            [_player play];
        }
        else
            [self _endAudioSession];
        [self _notifyFinished];
    }];
#endif
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
- (void)playerItemDidPlayToEndTime:(NSNotification *)notification
{
    if (_streamURL != nil)
    {
        [[TGAudioPlayer _playerQueue] dispatchOnQueue:^{
            if (notification.object != _currentItem || !_streamPlaying || _pendingSeek || _seeking)
                return;
            _streamPlaying = false;
            _streamGeneration++;
            [self _endAudioSession];
            dispatch_async(dispatch_get_main_queue(), ^{
                [self _notifyFinished];
            });
        }];
        return;
    }
    if (notification.object != _currentItem) return;
    if (_upcomingItem == nil)
    {
        [_player pause];
        [self _endAudioSession];
    }
    
    [self _notifyFinished];
}
#endif

@end
