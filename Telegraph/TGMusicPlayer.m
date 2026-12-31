#import "../OnegramPlatform/OGPlatformMedia.h"
#import "TGMusicPlayer.h"
#import "TGTelegraph.h"
#import "OGFeatureProbe.h"
#import "../OnegramPlatform/OGPlatformUIKit.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <MediaPlayer/MediaPlayer.h>

#import "TGPreparedLocalDocumentMessage.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGTimerTarget.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGObserverProxy.h"
#import "TGMusicPlayerPlaylist.h"

#import "TGAudioSessionManager.h"
#import "TGRemoteControlsManager.h"

#import "TGMusicPlayerItemSignals.h"

#import "TGModernConversationAudioPlayer.h"
#import "TGNativeAudioPlayer.h"
#import "OGMediaStreamServer.h"
#import "OGTorrentAlbum.h"
#import "OGMusicCollection.h"
#import "OGRuTracker.h"
#import "OGMediaFetchDescriptor+Telegraph.h"

#import "TGAppDelegate.h"
#import "TGOnegramSettings.h"
#import "TGOnegramSleepTimer.h"

#import "../OnegramRuntime/OGPluginAvailability.h"
#if OG_PLUGINS_AVAILABLE
#import "../OnegramPlugins/OGPluginMusicAudioTap.h"
#import "../OnegramPlugins/OGPluginUI.h"
#endif

NSString *TGMusicPlayerCurrentLocalAudioPath(TGMusicPlayerStatus *status)
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 40000
    if (![status.player isKindOfClass:[TGNativeAudioPlayer class]])
        return nil;
    AVPlayerItem *item = ((TGNativeAudioPlayer *)status.player).player.currentItem;
    if (![item.asset isKindOfClass:[AVURLAsset class]])
        return nil;
    NSURL *url = ((AVURLAsset *)item.asset).URL;
    if (![url isFileURL])
        return nil;
    NSString *path = [url path];
    return [[NSFileManager defaultManager] fileExistsAtPath:path] ? path : nil;
#else
    return nil;
#endif
}


static TGMusicPlayerDownloadingStatus TGMusicPlayerDownloadingStatusMake(bool downloaded, bool downloading, CGFloat progress)
{
    return (TGMusicPlayerDownloadingStatus){.downloaded = downloaded, .downloading = downloading, .progress = progress, .playable = downloaded};
}

static TGMusicPlayerDownloadingStatus TGMusicPlayerDownloadingStatusMakeStreaming(CGFloat progress)
{
    return (TGMusicPlayerDownloadingStatus){.downloaded = false, .downloading = true, .progress = progress, .playable = true};
}

static bool OGCompatNowPlayingAvailable(void)
{
    return iosMajorVersion() >= 5 && NSClassFromString(@"MPNowPlayingInfoCenter") != nil;
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
static void OGCompatFillPlaybackProgress(NSMutableDictionary *info, TGMusicPlayerStatus *status)
{
    [info setObject:@(status.paused ? 0.0f : status.rate) forKey:MPNowPlayingInfoPropertyPlaybackRate];
    [info setObject:@(status.offset * status.duration) forKey:MPNowPlayingInfoPropertyElapsedPlaybackTime];
    [info setObject:@(status.duration) forKey:MPMediaItemPropertyPlaybackDuration];
}
#endif

@interface TGMusicPlayerStatus ()

@end

@implementation TGMusicPlayerStatus

- (TGMusicPlayerStatus *)statusWithDownload:(TGMusicPlayerDownloadingStatus)download
{
    TGMusicPlayerStatus *status = [[TGMusicPlayerStatus alloc] initWithItem:_item player:_player position:_position paused:_paused offset:_offset duration:_duration rate:_rate albumArt:_albumArt albumArtSync:_albumArtSync downloadedStatus:download isVoice:_isVoice orderType:_orderType repeatType:_repeatType];
    status->_timestamp = _timestamp;
    return status;
}

- (instancetype)initWithItem:(TGMusicPlayerItem *)item player:(TGAudioPlayer *)player position:(TGMusicPlayerItemPosition)position paused:(bool)paused offset:(CGFloat)offset duration:(CGFloat)duration rate:(CGFloat)rate albumArt:(SSignal *)albumArt albumArtSync:(SSignal *)albumArtSync downloadedStatus:(TGMusicPlayerDownloadingStatus)downloadedStatus isVoice:(bool)isVoice orderType:(TGMusicPlayerOrderType)orderType repeatType:(TGMusicPlayerRepeatType)repeatType
{
    self = [super init];
    if (self != nil)
    {
        _item = item;
        _player = player;
        _position = position;
        _paused = paused;
        _offset = offset;
        _duration = duration;
        _rate = rate;
        _timestamp = CACurrentMediaTime();
        _albumArt = albumArt;
        _albumArtSync = albumArtSync;
        _downloadedStatus = downloadedStatus;
        _isVoice = isVoice;
        _orderType = orderType;
        _repeatType = repeatType;
    }
    return self;
}

@end

@class TGMusicPlayer;

@interface OGCompatMusicPlayerRef : NSObject
@property (nonatomic, weak) TGMusicPlayer *value;
@end

@implementation OGCompatMusicPlayerRef
@end

static TGMusicPlayer *OGCompatResolveMusicPlayer(OGCompatMusicPlayerRef *reference)
{
    TGMusicPlayer *result = nil;
    @synchronized (reference)
    {
        result = reference.value;
    }
    return result;
}

static void OGCompatRunOnMainSync(dispatch_block_t block)
{
    if ([NSThread isMainThread])
        block();
    else
        dispatch_sync(dispatch_get_main_queue(), block);
}

static const NSTimeInterval OGMusicTrackHandoffLeadTime = 8.0;
static const NSTimeInterval TGMusicPlayerMinimumCrossfade = 0.5;
static const NSUInteger TGMusicPlayerContinuationLimit = 10;

@interface OGMusicTrackHandoff : NSObject

- (instancetype)initWithQueue:(SQueue *)queue;
- (void)noteRemainingPlaybackTime:(NSTimeInterval)remaining;
- (void)holdIfInBackground;
- (void)finish;

@end

@implementation OGMusicTrackHandoff
{
    SQueue *_queue;
    OGPlatformBackgroundTaskIdentifier _task;
}

- (instancetype)initWithQueue:(SQueue *)queue
{
    self = [super init];
    if (self != nil)
    {
        _queue = queue;
        _task = OGPlatformBackgroundTaskInvalid;
    }
    return self;
}

- (void)noteRemainingPlaybackTime:(NSTimeInterval)remaining
{
    if (remaining > 0.0 && remaining <= OGMusicTrackHandoffLeadTime)
        [self holdIfInBackground];
}

- (void)holdIfInBackground
{
    if (_task != OGPlatformBackgroundTaskInvalid || [UIApplication sharedApplication].applicationState == UIApplicationStateActive)
        return;

    __block OGPlatformBackgroundTaskIdentifier task = OGPlatformBackgroundTaskInvalid;
    OGCompatRunOnMainSync(^
    {
        task = OGPlatformBeginBackgroundTask([UIApplication sharedApplication], ^
        {
            OGPlatformEndBackgroundTask([UIApplication sharedApplication], task);
            [_queue dispatch:^
            {
                if (_task == task)
                    _task = OGPlatformBackgroundTaskInvalid;
            }];
        });
    });
    _task = task;
}

- (void)finish
{
    if (_task == OGPlatformBackgroundTaskInvalid)
        return;

    OGPlatformBackgroundTaskIdentifier task = _task;
    _task = OGPlatformBackgroundTaskInvalid;
    TGDispatchOnMainThread(^{
        OGPlatformEndBackgroundTask([UIApplication sharedApplication], task);
    });
}

@end

@interface TGMusicPlayer () <TGModernConversationAudioPlayerDelegate>
{
    bool _initialized;
    SQueue *_queue;
    
    TGModernConversationAudioPlayer *_player;
    
    TGModernConversationAudioPlayer *_fadingPlayer;
    TGMusicPlayerItem *_crossfadeItem;
    STimer *_crossfadeTimer;
    NSTimeInterval _crossfadeDuration;
    
    STimer *_updateTimer;
    
    SPipe *_playingStatusPipe;
    SPipe *_playlistFinishedPipe;
    SPipe *_playlistPipe;
    TGMusicPlayerStatus *_currentStatus;
    SMetaDisposable *_currentItemDisposable;
    TGMusicPlayerItem *_currentNextItem;
    NSMutableArray *_queuedKeys;
    SPipe *_queuedKeysPipe;
    SMetaDisposable *_nextItemDisposable;
    
    SMetaDisposable *_currentAudioSession;
    id<SDisposable> _compatSessionLease;
    SMetaDisposable *_currentRemoteControls;
    
    SMetaDisposable *_currentAlbumArtDisposable;
    
    SMulticastSignalManager *_albumArtMulticastManager;
    
    SMetaDisposable *_currentPlaylistDisposable;
    TGMusicPlayerPlaylist *_currentPlaylist;
    
    TGMusicPlayerPlaylist *_currentTemporaryPlaylist;
    
    CGFloat _rate;
    
    id<SDisposable> _routeChangeDisposable;
    TGHolder *_proximityChangeHolder;
    TGObserverProxy *_proximityChangedNotification;
    bool _proximityState;
    bool _changingProximity;
    OGMusicTrackHandoff *_trackHandoff;
    OGCompatMusicPlayerRef *_compatSelfRef;
    
    OGRuTracker *_catalog;
    SMetaDisposable *_versionsRequest;
    SMetaDisposable *_probeRequest;
    NSArray *_versions;
    NSMutableSet *_testedSources;
    CFTimeInterval _lastSourceCheck;
    bool _probing;
    NSString *_sourceFailure;
    CFTimeInterval _slowSince;
    NSTimeInterval _sourcePosition;
    bool _sourcePaused;
    TGMusicPlayerItem *_selectedSource;
    bool _manualSource;
    SMetaDisposable *_continuationDisposable;
    id _continuationKey;
    NSArray *_continuationItems;
    NSArray *_arrangedKeys;
    bool _continuationPending;
    bool _awaitingContinuation;
#if OG_PLUGINS_AVAILABLE
    NSUInteger _startRequest;
#endif
    bool _advanceWhenReady;
}

@property (atomic, strong) OGMediaStream *activeStream;

@end

@implementation TGMusicPlayer

+ (BOOL)pluginControlForTrack:(NSString *)track action:(NSString *)action position:(double)position
{
    TGMusicPlayer *player = [TGTelegraphInstance musicPlayer];
    if (player == nil || track.length == 0 || action.length == 0)
        return NO;
    if (![action isEqualToString:@"toggle"] && ![action isEqualToString:@"play"] &&
        ![action isEqualToString:@"pause"] && ![action isEqualToString:@"previous"] &&
        ![action isEqualToString:@"next"] && ![action isEqualToString:@"seek"])
        return NO;
    if ([action isEqualToString:@"seek"] && (!isfinite(position) || position < 0 || position > 1))
        return NO;
    [player->_queue dispatch:^{
        TGMusicPlayerStatus *status = player->_currentStatus;
        if (status.item == nil || ![[status.item.key description] isEqualToString:track] || status.isVoice)
            return;
        if ([action isEqualToString:@"toggle"])
            [player controlPlayPause];
        else if ([action isEqualToString:@"play"])
            [player controlPlay];
        else if ([action isEqualToString:@"pause"])
            [player controlPause];
        else if ([action isEqualToString:@"previous"])
            [player controlPrevious];
        else if ([action isEqualToString:@"next"])
            [player controlNext];
        else if ([action isEqualToString:@"seek"])
            [player controlSeekToPosition:(CGFloat)position];
    }];
    return YES;
}

@synthesize playlistMetadata = _playlistMetadata;

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _rate = 1.0f;
        _compatSelfRef = [[OGCompatMusicPlayerRef alloc] init];
        _compatSelfRef.value = self;
        
        _playingStatusPipe = [[SPipe alloc] init];
        _playlistFinishedPipe = [[SPipe alloc] init];
        _playlistPipe = [[SPipe alloc] init];
        _queuedKeysPipe = [[SPipe alloc] init];
        _queuedKeys = [[NSMutableArray alloc] init];
        _queue = [[SQueue alloc] init];
        _trackHandoff = [[OGMusicTrackHandoff alloc] initWithQueue:_queue];
        _albumArtMulticastManager = [[SMulticastSignalManager alloc] init];
        _currentAudioSession = [[SMetaDisposable alloc] init];
        _currentRemoteControls = [[SMetaDisposable alloc] init];
        _currentPlaylistDisposable = [[SMetaDisposable alloc] init];
        _catalog = [[OGRuTracker alloc] init];
        _versionsRequest = [[SMetaDisposable alloc] init];
        _probeRequest = [[SMetaDisposable alloc] init];
        _continuationDisposable = [[SMetaDisposable alloc] init];
        
        OGCompatMusicPlayerRef *selfRef = _compatSelfRef;
        _routeChangeDisposable = [[[TGAudioSessionManager routeChange] deliverOn:_queue] startWithNext:^(id next)
        {
            TGMusicPlayer *strongSelf = OGCompatResolveMusicPlayer(selfRef);
            if (strongSelf != nil)
            {
                [strongSelf->_queue dispatch:^
                {
                    if (!strongSelf->_changingProximity) {
                        if ([next intValue] == TGAudioSessionRouteChangePause)
                            [strongSelf controlPause];
                        else if ([next intValue] == TGAudioSessionRouteChangeResume)
                        {
                            if (strongSelf->_currentStatus.item != nil && !strongSelf->_currentStatus.paused)
                            {
                                [strongSelf->_player pause];
                                [strongSelf->_player play];
                            }
                        }
                    }
                }];
            }
        }];
        
        _proximityChangedNotification = [[TGObserverProxy alloc] initWithTarget:self targetSelector:@selector(proximityChanged:) name:TGDeviceProximityStateChangedNotification object:nil];
        _proximityChangeHolder = [[TGHolder alloc] init];
    }
    return self;
}

- (void)dealloc
{
    @synchronized (_compatSelfRef)
    {
        _compatSelfRef.value = nil;
    }
    [_crossfadeTimer invalidate];
    [_trackHandoff finish];
    [_versionsRequest dispose];
    [_probeRequest dispose];
    [_currentAudioSession dispose];
    [_compatSessionLease dispose];
    [_currentRemoteControls dispose];
    [_routeChangeDisposable dispose];
}

- (void)og_compat_dropSessionLease
{
    [_compatSessionLease dispose];
    _compatSessionLease = nil;
}

- (void)og_publishQueue
{
    _queuedKeysPipe.sink([[NSArray alloc] initWithArray:_queuedKeys]);
}

- (TGMusicPlayerItem *)og_queuedItemInPlaylist
{
    if (_currentPlaylist == nil || _currentPlaylist.voice)
        return nil;
    bool changed = false;
    TGMusicPlayerItem *result = nil;
    while (_queuedKeys.count != 0 && result == nil)
    {
        id key = _queuedKeys[0];
        for (TGMusicPlayerItem *item in _currentPlaylist.items)
        {
            if (TGObjectCompare(item.key, key))
            {
                result = item;
                break;
            }
        }
        if (result == nil)
        {
            [_queuedKeys removeObjectAtIndex:0];
            changed = true;
        }
    }
    if (changed)
        [self og_publishQueue];
    return result;
}

- (SSignal *)queuedItemKeys
{
    OGCompatMusicPlayerRef *selfRef = _compatSelfRef;
    SSignal *current = [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        TGMusicPlayer *strongSelf = OGCompatResolveMusicPlayer(selfRef);
        if (strongSelf != nil)
        {
            [strongSelf->_queue dispatch:^
            {
                [subscriber putNext:[[NSArray alloc] initWithArray:strongSelf->_queuedKeys]];
                [subscriber putCompletion];
            }];
        }
        return nil;
    }];
    return [[current then:_queuedKeysPipe.signalProducer()] deliverOn:[SQueue mainQueue]];
}

- (void)controlEnqueueItem:(TGMusicPlayerItem *)item
{
    if (item.key == nil)
        return;
    [_queue dispatch:^
    {
        if (_currentPlaylist == nil || _currentPlaylist.voice || TGObjectCompare(_currentStatus.item.key, item.key))
            return;
        NSUInteger index = 0;
        for (id key in _queuedKeys)
        {
            if (TGObjectCompare(key, item.key))
            {
                [_queuedKeys removeObjectAtIndex:index];
                break;
            }
            index++;
        }
        [_queuedKeys addObject:item.key];
        [self og_publishQueue];
        [self updateNextItemAvailability];
    }];
}

- (void)controlRemoveQueuedItem:(TGMusicPlayerItem *)item
{
    if (item.key == nil)
        return;
    [_queue dispatch:^
    {
        NSUInteger index = 0;
        for (id key in _queuedKeys)
        {
            if (TGObjectCompare(key, item.key))
            {
                [_queuedKeys removeObjectAtIndex:index];
                [self og_publishQueue];
                [self updateNextItemAvailability];
                return;
            }
            index++;
        }
    }];
}

- (void)controlMoveQueuedItem:(TGMusicPlayerItem *)item beforeItem:(TGMusicPlayerItem *)beforeItem
{
    id key = item.key;
    id beforeKey = beforeItem.key;
    if (key == nil)
        return;
    [_queue dispatch:^
    {
        NSUInteger fromIndex = [_queuedKeys indexOfObject:key];
        if (fromIndex == NSNotFound || (beforeKey != nil && [beforeKey isEqual:key]))
            return;
        [_queuedKeys removeObjectAtIndex:fromIndex];
        NSUInteger toIndex = beforeKey != nil ? [_queuedKeys indexOfObject:beforeKey] : NSNotFound;
        if (toIndex == NSNotFound)
            [_queuedKeys addObject:key];
        else
            [_queuedKeys insertObject:key atIndex:toIndex];
        [self og_publishQueue];
        [self updateNextItemAvailability];
    }];
}

- (void)controlClearQueue
{
    [_queue dispatch:^
    {
        if (_queuedKeys.count == 0)
            return;
        [_queuedKeys removeAllObjects];
        [self og_publishQueue];
        [self updateNextItemAvailability];
    }];
}

- (void)og_clearContinuation
{
    _continuationItems = nil;
    _continuationKey = nil;
    _continuationPending = false;
    _awaitingContinuation = false;
    _advanceWhenReady = false;
    [_continuationDisposable setDisposable:nil];
}

- (bool)og_continuesPlaylist
{
    return _currentPlaylist != nil && !_currentPlaylist.voice && !_currentPlaylist.bounded && _currentStatus.item != nil && !_currentStatus.item.isVoice && _currentStatus.repeatType == TGMusicPlayerRepeatTypeNone;
}

- (bool)og_continuationAscending
{
    return _currentStatus.orderType == TGMusicPlayerOrderTypeOldestFirst;
}

- (void)og_requestContinuationIfLast
{
    TGMusicPlayerItem *item = _currentStatus.item;
    TGMusicPlayerPlaylistContinuation continuation = _currentPlaylist.continuation;
    if (![self og_continuesPlaylist] || (continuation == nil && item.performer.length == 0) || TGObjectCompare(_continuationKey, item.key) || [self og_queuedItemInPlaylist] != nil)
        return;
    NSArray *items = _currentStatus.orderType == TGMusicPlayerOrderTypeShuffle ? _currentPlaylist.shuffledItems : _currentPlaylist.items;
    NSUInteger index = [items indexOfObjectPassingTest:^BOOL(TGMusicPlayerItem *listed, __unused NSUInteger listedIndex, __unused BOOL *stop)
    {
        return TGObjectCompare(listed.key, item.key);
    }];
    if (index == NSNotFound)
        return;
    NSInteger nextIndex = [self nextIndexWithIndex:(NSInteger)index items:items forward:true isVoice:false allowReturn:false orderType:_currentStatus.orderType];
    if (nextIndex >= 0 && nextIndex < (NSInteger)items.count)
        return;
    
    _continuationKey = item.key;
    SSignal *tracksSignal = nil;
    if (continuation != nil)
        tracksSignal = continuation(item);
    else
    {
        NSMutableArray *titles = [[NSMutableArray alloc] init];
        for (TGMusicPlayerItem *listed in _currentPlaylist.items)
        {
            if (listed.title.length != 0)
                [titles addObject:listed.title];
        }
        tracksSignal = [_catalog tracksOfPerformer:item.performer excludingTitles:titles limit:TGMusicPlayerContinuationLimit];
    }
    if (tracksSignal == nil)
        return;
    _continuationPending = true;
    OGCompatMusicPlayerRef *selfRef = _compatSelfRef;
    [_continuationDisposable setDisposable:[[tracksSignal deliverOn:_queue] startWithNext:^(NSArray *tracks)
    {
        TGMusicPlayer *strongSelf = OGCompatResolveMusicPlayer(selfRef);
        if (strongSelf != nil)
            [strongSelf og_continueAfterItem:item withTracks:tracks];
    } error:^(id error)
    {
        TGLog(@"Music player continuation for %@ failed: %@", item.performer, error);
        TGMusicPlayer *strongSelf = OGCompatResolveMusicPlayer(selfRef);
        if (strongSelf != nil)
            [strongSelf og_continueAfterItem:item withTracks:@[]];
    } completed:nil]];
}

- (void)og_continueAfterItem:(TGMusicPlayerItem *)item withTracks:(NSArray *)tracks
{
    if (!_continuationPending || !TGObjectCompare(_continuationKey, item.key))
        return;
    _continuationPending = false;
    bool resume = _awaitingContinuation && _currentStatus.paused;
    bool advance = _advanceWhenReady;
    _awaitingContinuation = false;
    _advanceWhenReady = false;
    if (!TGObjectCompare(_currentStatus.item.key, item.key) || ![self og_continuesPlaylist])
        return;
    NSMutableSet *keys = [NSMutableSet set];
    for (TGMusicPlayerItem *listed in _currentPlaylist.items)
        if (listed.key != nil)
            [keys addObject:listed.key];
    NSMutableArray *items = [[NSMutableArray alloc] initWithArray:_continuationItems ?: @[]];
    for (OGTorrentTrack *track in tracks)
    {
        if (track.key == nil || [keys containsObject:track.key])
            continue;
        [keys addObject:track.key];
        [items addObject:[[TGMusicPlayerItem alloc] initWithKey:track.key media:track peerId:0 author:nil date:0 performer:track.performer title:track.title duration:0]];
    }
    bool extended = items.count > _continuationItems.count;
    if (extended)
    {
        _continuationItems = items;
        [self _setPlaylist:_currentPlaylist initialItemKey:nil forceRestart:false];
    }
    if (advance || (resume && extended))
        [self controlAdvance:true];
}

- (void)og_compat_stageNextItem
{
    if (_player == nil || _currentNextItem == nil)
        return;
    [_player preloadFollowingFilePath:[TGMusicPlayerItemSignals pathForItem:_currentNextItem]];
}

- (NSString *)og_compat_storedPathForItem:(TGMusicPlayerItem *)item
{
    NSString *path = [TGMusicPlayerItemSignals pathForItem:item];
    if (path.length == 0 || ![[NSFileManager defaultManager] fileExistsAtPath:path])
        return nil;
    return path;
}

- (SSignal *)currentPlaylistAsync
{
    OGCompatMusicPlayerRef *selfRef = _compatSelfRef;
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        TGMusicPlayer *strongSelf = OGCompatResolveMusicPlayer(selfRef);
        if (strongSelf != nil)
        {
            [strongSelf->_queue dispatch:^
            {
                [subscriber putNext:strongSelf->_currentPlaylist];
                [subscriber putCompletion];
            }];
        }
        return nil;
    }];
}


- (SSignal *)playlist
{
    return [[[self currentPlaylistAsync] then:_playlistPipe.signalProducer()] deliverOn:[SQueue mainQueue]];
}

- (SSignal *)currentStatusAsync
{
    OGCompatMusicPlayerRef *selfRef = _compatSelfRef;
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        TGMusicPlayer *strongSelf = OGCompatResolveMusicPlayer(selfRef);
        if (strongSelf != nil)
        {
            [strongSelf->_queue dispatch:^
            {
                [subscriber putNext:strongSelf->_currentStatus];
                [subscriber putCompletion];
            }];
        }
        return nil;
    }];
}

- (SSignal *)playingStatus
{
    return [[[self currentStatusAsync] then:_playingStatusPipe.signalProducer()] deliverOn:[SQueue mainQueue]];
}

- (SSignal *)playlistFinished {
    return _playlistFinishedPipe.signalProducer();
}

- (void)updateAudioSession {
    [_queue dispatch:^{
        if (_currentPlaylist == nil) {
            [TGAppDelegateInstance.deviceProximityListeners removeHolder:_proximityChangeHolder];
            [_currentAudioSession setDisposable:nil];
        } else if (!_currentPlaylist.voice) {
            [TGAppDelegateInstance.deviceProximityListeners removeHolder:_proximityChangeHolder];
            [_currentAudioSession setDisposable:nil];
            if (_currentStatus != nil && !_currentStatus.paused && _compatSessionLease == nil) {
                TGMusicPlayer *player = self;
                _compatSessionLease = [[TGAudioSessionManager instance] requestSessionWithType:TGAudioSessionTypePlayMusic interrupted:^{
                    [player pauseMedia];
                }];
            }
        } else {
            TGMusicPlayer *player = self;
            bool headset = [TGMusicPlayer isHeadsetPluggedIn];
            bool overridePort = _proximityState && !headset;
            if (!headset) {
                [TGAppDelegateInstance.deviceProximityListeners addHolder:_proximityChangeHolder];
            } else {
                [TGAppDelegateInstance.deviceProximityListeners removeHolder:_proximityChangeHolder];
            }
            [_currentAudioSession setDisposable:[[TGAudioSessionManager instance] requestSessionWithType:overridePort ? TGAudioSessionTypePlayAndRecordHeadphones : (!headset ? TGAudioSessionTypePlayAndRecord : TGAudioSessionTypePlayMusic) interrupted:^{
                if (!player->_changingProximity) {
                    [player pauseMedia];
                }
            }]];
        }
    }];
}

- (void)requestControlsWithPlay:(bool)play
{
    [_queue dispatch:^
    {
        if (_currentPlaylist.voice || _currentPlaylist == nil) {
            [_currentRemoteControls setDisposable:nil];
        } else {
            OGCompatMusicPlayerRef *selfRef = _compatSelfRef;
            [_currentRemoteControls setDisposable:[[TGRemoteControlsManager instance] requestControlsWithPrevious:^
            {
                TGMusicPlayer *strongSelf = OGCompatResolveMusicPlayer(selfRef);
                if (strongSelf != nil)
                    [strongSelf controlPrevious];
            } next:^
            {
                TGMusicPlayer *strongSelf = OGCompatResolveMusicPlayer(selfRef);
                if (strongSelf != nil)
                    [strongSelf controlNext];
            } play:play ? ^
            {
                TGMusicPlayer *strongSelf = OGCompatResolveMusicPlayer(selfRef);
                if (strongSelf != nil)
                    [strongSelf controlPlayPause];
            } : nil pause: !play ? ^
            {
                TGMusicPlayer *strongSelf = OGCompatResolveMusicPlayer(selfRef);
                if (strongSelf != nil)
                    [strongSelf controlPlayPause];
            } : nil
            position:^(NSTimeInterval position)
            {
                TGMusicPlayer *strongSelf = OGCompatResolveMusicPlayer(selfRef);
                if (strongSelf != nil)
                {
                    NSTimeInterval fracPosition = strongSelf->_player.duration > FLT_EPSILON ? position / strongSelf->_player.duration : 0.0f;
                    [strongSelf controlSeekToPosition:fracPosition];
                }
            }]];
        }
    }];
}

- (void)cancelAudioSessionRequest
{
    [_queue dispatch:^
    {
        [_currentAudioSession setDisposable:nil];
        [_currentRemoteControls setDisposable:nil];
    }];
}

- (void)pauseMedia
{
    [self pauseMedia:nil];
}

- (void)pauseMedia:(void (^)(void))completion
{
    [_queue dispatch:^
    {
#if OG_PLUGINS_AVAILABLE
        _startRequest++;
#endif
        _advanceWhenReady = false;
        _awaitingContinuation = false;
        [self cancelCrossfade];
        if (_currentStatus != nil && !_currentStatus.paused)
        {
            [_updateTimer invalidate];
            _updateTimer = nil;
            
            CGFloat duration = _player.duration;
            CGFloat position = (CGFloat)_player.absolutePlaybackPosition;
            CGFloat offset = 0.0f;
            if (duration != duration || duration < FLT_EPSILON)
                duration = [[TGMusicPlayer attributesForItem:_currentStatus.item][@"duration"] intValue];
            if (!isnan(duration) && duration > FLT_EPSILON)
            {
                if (!isnan(position) && position > FLT_EPSILON)
                    offset = position / duration;
                else
                    offset = 0.0f;
            }
            else
                duration = 0.0f;
            
            [self setCurrentStatus:[[TGMusicPlayerStatus alloc] initWithItem:_currentStatus.item player:_player.audioPlayer position:_currentStatus.position paused:true offset:offset duration:duration rate:_currentStatus.rate albumArt:_currentStatus.albumArt albumArtSync:_currentStatus.albumArtSync downloadedStatus:_currentStatus.downloadedStatus isVoice:_currentStatus.isVoice orderType:_currentStatus.orderType repeatType:_currentStatus.repeatType]];
        }
        
        void (^paused)(void) = ^{
            [_queue dispatch:^{
                if (_currentStatus == nil || _currentStatus.paused)
                {
                    [_currentAudioSession setDisposable:nil];
                    [self og_compat_dropSessionLease];
                    [self requestControlsWithPlay:true];
                }
                if (completion != nil)
                    completion();
            }];
        };
        if (_player != nil)
            [_player pause:paused];
        else
            paused();
    }];
}

- (CGFloat)updatePositionTimerTimeout
{
    return 10.0 / 60.0f;
}

- (void)startUpdatePositionTimer
{
    [_updateTimer invalidate];
    
    OGCompatMusicPlayerRef *selfRef = _compatSelfRef;
    _updateTimer = [[STimer alloc] initWithTimeout:[self updatePositionTimerTimeout] repeat:true completion:^
    {
        TGMusicPlayer *strongSelf = OGCompatResolveMusicPlayer(selfRef);
        if (strongSelf != nil)
            [strongSelf updateScrubbingPosition];
    } queue:_queue];
    [self updateScrubbingPosition];
    [_updateTimer start];
}

- (void)selectSource:(OGTorrentTrack *)track forItem:(TGMusicPlayerItem *)item
{
    [_queue dispatch:^{
        if ([_currentStatus.item.key isEqual:item.key])
            [self switchSource:track manual:true];
    }];
}

- (void)switchSource:(OGTorrentTrack *)track manual:(bool)manual
{
    TGMusicPlayerItem *item = _currentStatus.item;
    if (!track || ![item.media isKindOfClass:[OGTorrentTrack class]]) return;
    _manualSource = manual;
    _probing = false;
    _sourceFailure = nil;
    [_versionsRequest setDisposable:nil];
    [_probeRequest setDisposable:nil];
    _versions = nil;
    if ([track.key isEqual:item.key]) return;
    _sourcePosition = _player.absolutePlaybackPosition;
    if (!isfinite(_sourcePosition) || _sourcePosition <= 0)
        _sourcePosition = _currentStatus.offset * _currentStatus.duration;
    if (!isfinite(_sourcePosition) || _sourcePosition < 0) _sourcePosition = 0;
    _sourcePaused = _currentStatus.paused;
    _selectedSource = [[TGMusicPlayerItem alloc] initWithKey:track.key media:track peerId:0 author:nil date:0 performer:item.performer title:item.title duration:0];
    _currentPlaylist = [_currentPlaylist playlistReplacingItem:item withItem:_selectedSource];
    if (_continuationItems.count) {
        NSMutableArray *updated = [_continuationItems mutableCopy];
        for (NSUInteger i = 0; i < updated.count; i++) {
            TGMusicPlayerItem *entry = updated[i];
            if ([entry.key isEqual:item.key]) updated[i] = _selectedSource;
            else if ([entry.key isEqual:_selectedSource.key]) updated[i] = item;
        }
        _continuationItems = updated;
    }
    _playlistPipe.sink(_currentPlaylist);
    _currentNextItem = nil;
    [self playMediaFromItem:_selectedSource force:true];
}

- (void)observeSourcesForItem:(TGMusicPlayerItem *)item
{
    OGTorrentTrack *track = item.media;
    [_testedSources addObject:[[OGRuTrackerHit hitWithTrack:track] sourceKey]];
    OGCompatMusicPlayerRef *reference = _compatSelfRef;
    [_versionsRequest setDisposable:[[[_catalog versionsForTrack:track artist:item.performer] deliverOn:_queue] startWithNext:^(NSArray *versions) {
        TGMusicPlayer *owner = OGCompatResolveMusicPlayer(reference);
        if (!owner || owner->_currentStatus.item != item || owner->_manualSource) return;
        owner->_versions = versions;
        [owner checkSources];
    } error:^(id error) {
        TGLog(@"MUSIC versions unavailable: %@", error);
    } completed:nil]];
}

- (void)checkSources
{
    if (!_versions.count || _manualSource || (_currentStatus.paused && !_sourceFailure)) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - _lastSourceCheck < 0.5) return;
    _lastSourceCheck = now;
    if (_probing) return;
    OGMediaStream *stream = self.activeStream;
    if (!stream || (stream.isComplete && _currentStatus.offset * _currentStatus.duration >= 5)) {
        _versions = nil;
        return;
    }
    TGMusicPlayerItem *item = _currentStatus.item;
    OGTorrentTrack *track = item.media;
    BOOL lossless = [[OGRuTrackerHit hitWithTrack:track] lossless];
    double duration = isfinite(_currentStatus.duration) ? _currentStatus.duration : 0;
    double position = duration * _currentStatus.offset;
    double needed = duration > 0 ? track.length / duration * MAX(_rate, 0.1) : 0;
    int64_t cursor = (int64_t)(track.length * (double)_currentStatus.offset);
    double buffered = needed > 0 ? [stream.session availableLengthAtOffset:cursor] / needed : 0;
    double rate = stream.downloadRate;
    bool slow = !stream.isComplete && buffered < 3 && (needed > 0 ? rate < needed : rate <= 0);
    if (!slow) _slowSince = 0;
    else if (!_slowSince) _slowSince = now;
    bool rescue = _sourceFailure || (slow && now - _slowSince >= 4);
    bool upgrade = !lossless && position < 4 && _testedSources.count <= 2;
    if ((!upgrade && !rescue) || _testedSources.count >= 4 || (!_sourceFailure && duration > 0 && duration - position < 8)) return;
    OGRuTrackerHit *choice = nil;
    double best = -DBL_MAX;
    for (OGRuTrackerHit *hit in _versions) {
        if ([_testedSources containsObject:hit.sourceKey]) continue;
        if (hit.localTrack) {
            if (rescue || hit.lossless) {
                [self switchSource:hit.localTrack manual:false];
                return;
            }
            continue;
        }
        if (!rescue && !hit.lossless) {
            if (![hit.topic.formats isEqualToString:@"MP3"] || ![track.path.pathExtension.lowercaseString isEqualToString:@"mp3"] ||
                hit.track.length < track.length * 1.20 || hit.track.length > track.length * 2.65) continue;
        }
        if (rescue && !_sourceFailure && hit.track.length > track.length && rate > 0) continue;
        double score = log1p(MAX(0, hit.topic.seeds)) - 0.3 * log1p(MAX(0, hit.topic.peers));
        if (rescue) {
            score -= 3 * (double)hit.track.length / MAX(1, track.length);
        } else if (hit.lossless) {
            score += 8;
            if ([hit.topic.quality hasPrefix:@"16/"]) score += 1;
            double expected = duration > 0 ? duration * 120000 : track.length * 3.5;
            score -= fabs(log(hit.track.length / MAX(1.0, expected)));
        } else {
            score += log((double)hit.track.length / MAX(1, track.length));
        }
        if (score > best) {
            choice = hit;
            best = score;
        }
    }
    if (!choice) return;
    [_testedSources addObject:choice.sourceKey];
    _probing = true;
    OGCompatMusicPlayerRef *reference = _compatSelfRef;
    SSignal *probe = [[_catalog loadVersion:choice] mapToSignal:^SSignal *(OGTorrentTrack *candidate) {
        return [[candidate probeForDuration:duration] map:^id(NSNumber *margin) {
            return @[candidate, margin];
        }];
    }];
    probe = [probe timeout:rescue ? 8.0 : 5.0 onQueue:_queue orSignal:[SSignal fail:@"timeout"]];
    [_probeRequest setDisposable:[[probe deliverOn:_queue] startWithNext:^(NSArray *result) {
        TGMusicPlayer *owner = OGCompatResolveMusicPlayer(reference);
        if (!owner || owner->_currentStatus.item != item || owner->_manualSource) return;
        owner->_probing = false;
        TGMusicPlayerStatus *status = owner->_currentStatus;
        if ([result[1] doubleValue] < MAX(1.0, status.rate) * 1.25) {
            if (owner->_sourceFailure) [owner recoverSource];
            return;
        }
        if (owner->_sourceFailure) {
            [owner switchSource:result[0] manual:false];
            return;
        }
        if (status.paused || (rescue && owner.activeStream.isComplete)) return;
        if (rescue && needed > 0) {
            int64_t offset = (int64_t)(track.length * (double)status.offset);
            if (owner.activeStream.downloadRate >= needed || [owner.activeStream.session availableLengthAtOffset:offset] >= 3 * needed) return;
        }
        if (!rescue && status.offset * status.duration >= 5) return;
        [owner switchSource:result[0] manual:false];
    } error:^(id error) {
        TGLog(@"MUSIC source probe failed: %@", error);
        TGMusicPlayer *owner = OGCompatResolveMusicPlayer(reference);
        if (owner && owner->_currentStatus.item == item) {
            owner->_probing = false;
            if (owner->_sourceFailure) [owner recoverSource];
        }
    } completed:nil]];
}

- (void)recoverSource
{
    if (!_sourceFailure || _probing) return;
    _lastSourceCheck = 0;
    [self checkSources];
    if (_probing || !_sourceFailure) return;
    NSString *reason = _sourceFailure;
    _sourceFailure = nil;
    [self playMediaFromItem:nil];
    dispatch_async(dispatch_get_main_queue(), ^{
        [[[UIAlertView alloc] initWithTitle:@"RuTracker" message:reason delegate:nil cancelButtonTitle:TGLocalized(@"Common.OK") otherButtonTitles:nil] show];
    });
}

- (void)playMediaFromItem:(TGMusicPlayerItem *)item
{
    [self playMediaFromItem:item force:false];
}

- (void)playMediaFromItem:(TGMusicPlayerItem *)item force:(bool)force
{
#if OG_PLUGINS_AVAILABLE
    [_queue dispatch:^
    {
        NSUInteger request = ++_startRequest;
        bool pausesCurrentItem = !force && !_currentStatus.paused && [_currentStatus.item.key isEqual:item.key];
        int32_t messageId = [item.key isKindOfClass:[NSNumber class]] ? [(NSNumber *)item.key intValue] : 0;
        int64_t peerId = item.peerId != 0 ? item.peerId : item.conversationId;
        if (messageId == 0 || peerId == 0 || pausesCurrentItem || !OGPluginUIWants(OGPluginUIInterestPlayback))
        {
            [self startMediaFromItem:item force:force];
            return;
        }
        OGPluginUIPlaybackStartAsync(messageId, peerId, ^(bool allowed)
        {
            [_queue dispatch:^
            {
                if (request != _startRequest)
                    return;
                if (allowed)
                    [self startMediaFromItem:item force:force];
                else
                {
                    [_trackHandoff finish];
                    if (_player == nil || [_player isPlaybackFinished])
                        [self pauseMedia];
                }
            }];
        });
    }];
#else
    [self startMediaFromItem:item force:force];
#endif
}

- (void)startMediaFromItem:(TGMusicPlayerItem *)item force:(bool)force
{
    [_queue dispatch:^
    {
        _awaitingContinuation = false;
        _advanceWhenReady = false;
        NSTimeInterval crossfade = item != nil && item == _crossfadeItem && ![_player isPlaybackFinished] ? [self crossfadeDurationAtCurrentPosition] : 0.0;
        _crossfadeItem = nil;
        [self cancelCrossfade];
        if (item != nil)
        {
            NSUInteger queuedIndex = 0;
            for (id key in _queuedKeys)
            {
                if (TGObjectCompare(key, item.key))
                {
                    [_queuedKeys removeObjectAtIndex:queuedIndex];
                    [self og_publishQueue];
                    break;
                }
                queuedIndex++;
            }
        }
        if (_currentStatus != nil && [_currentStatus.item.key isEqual:item.key] && !force)
        {
            if (_currentStatus.downloadedStatus.playable)
            {
                if (_currentStatus.paused)
                {
                    CGFloat duration = _player.duration;
                    CGFloat position = _player.absolutePlaybackPosition;
                    CGFloat offset = 0.0f;
                    if (duration != duration || duration < FLT_EPSILON)
                        duration = [[TGMusicPlayer attributesForItem:item][@"duration"] intValue];
                    if (!isnan(duration) && duration > FLT_EPSILON)
                    {
                        if (!isnan(position) && position > FLT_EPSILON)
                            offset = position / duration;
                        else
                            offset = 0.0f;
                    }
                    else
                        duration = 0.0f;
                    
                    [self setCurrentStatus:[[TGMusicPlayerStatus alloc] initWithItem:_currentStatus.item player:_player.audioPlayer position:_currentStatus.position paused:false offset:offset duration:duration rate:_currentStatus.rate albumArt:_currentStatus.albumArt albumArtSync:_currentStatus.albumArtSync downloadedStatus:_currentStatus.downloadedStatus isVoice:_currentStatus.isVoice orderType:_currentStatus.orderType repeatType:_currentStatus.repeatType]];
                    
                    [self requestControlsWithPlay:false];
                    [self updateAudioSession];
                    [_player play];
                    
                    [self startUpdatePositionTimer];
                }
                else
                {
                    [_updateTimer invalidate];
                    _updateTimer = nil;
                    
                    CGFloat duration = _player.duration;
                    CGFloat position = (CGFloat)_player.absolutePlaybackPosition;
                    CGFloat offset = 0.0f;
                    if (duration != duration || duration < FLT_EPSILON)
                        duration = [[TGMusicPlayer attributesForItem:item][@"duration"] intValue];
                    if (!isnan(duration) && duration > FLT_EPSILON)
                    {
                        if (!isnan(position) && position > FLT_EPSILON)
                            offset = position / duration;
                        else
                            offset = 0.0f;
                    }
                    else
                        duration = 0.0f;
                    
                    [self setCurrentStatus:[[TGMusicPlayerStatus alloc] initWithItem:_currentStatus.item player:_player.audioPlayer position:_currentStatus.position paused:true offset:offset duration:duration rate:_currentStatus.rate albumArt:_currentStatus.albumArt albumArtSync:_currentStatus.albumArtSync downloadedStatus:_currentStatus.downloadedStatus isVoice:_currentStatus.isVoice orderType:_currentStatus.orderType repeatType:_currentStatus.repeatType]];
                    
                    if (_player != nil) {
                        [_player pause:^{
                            [self requestControlsWithPlay:true];
                        }];
                    } else {
                        [self requestControlsWithPlay:true];
                    }
                }
            }
        }
        else
        {
            [_updateTimer invalidate];
            _updateTimer = nil;
            
            [_versionsRequest setDisposable:nil];
            [_probeRequest setDisposable:nil];
            _versions = nil;
            _sourceFailure = nil;
            _slowSince = _lastSourceCheck = 0;
            _probing = false;
            if (item == nil || item != _selectedSource) {
                _selectedSource = nil;
                _manualSource = false;
                _sourcePaused = false;
                _sourcePosition = 0;
                _testedSources = [NSMutableSet set];
            }
            if (item == nil)
            {
                [_currentItemDisposable setDisposable:nil];
                [self setCurrentStatus:nil];
                
                if (_player != nil) {
                    [_player pause:^{
                        [self cancelAudioSessionRequest];
                    }];
                } else {
                    [self cancelAudioSessionRequest];
                }
                _player = nil;
                
                [self updateNextItemAvailability];
            }
        else
        {
            bool keepFinishedPlayer = !_currentPlaylist.voice && [_player isPlaybackFinished];
            if (crossfade > 0.0)
                [self retirePlayerWithCrossfade:crossfade];
            else if (!keepFinishedPlayer)
            {
                [_player stop];
                _player = nil;
            }
                
                OGCompatMusicPlayerRef *selfRef = _compatSelfRef;
                
                CGFloat duration = [[TGMusicPlayer attributesForItem:item][@"duration"] intValue];
                TGMusicPlayerItemPosition itemPosition = [TGMusicPlayer itemPosition:item inArray:_currentPlaylist.items];
                
                [_nextItemDisposable setDisposable:nil];
                
                if (!item.isVoice)
                    dispatch_async(dispatch_get_main_queue(), ^{ [OGMusicCollection observePlayback]; });
                
                if (_currentItemDisposable == nil)
                    _currentItemDisposable = [[SMetaDisposable alloc] init];
                __block bool streaming = false;
                if (![[NSFileManager defaultManager] fileExistsAtPath:[TGMusicPlayerItemSignals pathForItem:item]] && (_player == nil || [_player isPlaybackFinished]))
                    streaming = [self playItemStreaming:item];
                bool allowDownload = [item.media isKindOfClass:[OGTorrentTrack class]] || !(streaming && [(NSNumber *)item.key intValue] == 0);
                [_currentItemDisposable setDisposable:[[[TGMusicPlayerItemSignals itemAvailability:item priority:true allowDownload:allowDownload keepDownload:!item.isVoice] deliverOn:_queue] startWithNext:^(id next)
                {
                    TGMusicPlayerItemAvailability availability = TGMusicPlayerItemAvailabilityUnpack([next longLongValue]);
                    TGMusicPlayer *strongSelf = OGCompatResolveMusicPlayer(selfRef);
                    if (availability.downloaded)
                        [OGMusicChatTrack recordItem:item];
                    if (availability.downloaded && [item.media isKindOfClass:[OGTorrentTrack class]] && [OGTorrentAlbum savesPlayedTracks])
                    {
                        OGTorrentTrack *track = item.media;
                        dispatch_async(dispatch_get_main_queue(), ^{
                            if (!track.saved) [track save];
                        });
                    }
                    if (strongSelf != nil)
                    {
                        if (!availability.downloaded && !streaming && (strongSelf->_player == nil || [strongSelf->_player isPlaybackFinished]))
                            streaming = [strongSelf playItemStreaming:item];
                        if (availability.downloaded || streaming)
                        {
                            if (!streaming && (strongSelf->_player == nil || [strongSelf->_player isPlaybackFinished]))
                            {
                                [strongSelf playItem:item];
                            }
                            if (streaming && [strongSelf->_currentStatus.item.key isEqual:item.key])
                            {
                                TGMusicPlayerDownloadingStatus download = availability.downloaded ? TGMusicPlayerDownloadingStatusMake(true, false, 1.0f) : TGMusicPlayerDownloadingStatusMakeStreaming(availability.progress);
                                [strongSelf setCurrentStatus:[strongSelf->_currentStatus statusWithDownload:download]];
                            }
                        }
                        else
                        {
                            [strongSelf setCurrentStatus:[[TGMusicPlayerStatus alloc] initWithItem:item player:strongSelf->_player.audioPlayer position:itemPosition paused:true offset:0.0f duration:duration rate:strongSelf->_currentStatus.rate albumArt:nil albumArtSync:nil downloadedStatus:TGMusicPlayerDownloadingStatusMake(false, availability.downloading, availability.progress) isVoice:item.isVoice orderType:!item.isVoice ? [strongSelf storedOrderTypeValue] : TGMusicPlayerOrderTypeOldestFirst repeatType:!item.isVoice ? [strongSelf storedRepeatTypeValue] : TGMusicPlayerRepeatTypeNone]];
                        }
                    }
                } error:^(id error)
                {
                    TGMusicPlayer *owner = OGCompatResolveMusicPlayer(selfRef);
                    if (owner == nil || ![item.media isKindOfClass:[OGTorrentTrack class]] || ![owner->_currentStatus.item.key isEqual:item.key])
                        return;
                    owner->_sourceFailure = error ?: TGLocalized(@"OnegramMusic.TransferError");
                    [owner recoverSource];
                } completed:nil]];
                
                [self updateNextItemAvailability];
            }
        }
    }];
}

- (TGMusicPlayerOrderType)storedOrderTypeValue
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSNumber *storedOrderType = [defaults objectForKey:@"musicPlayerOrderType_v2"];
    if (storedOrderType != nil)
        return (TGMusicPlayerOrderType)[storedOrderType integerValue];
    
    bool shuffle = [[defaults objectForKey:@"musicPlayerShuffle_v1"] boolValue] || [[defaults objectForKey:@"musicPlayerOrderType_v1"] integerValue] == TGMusicPlayerOrderTypeShuffle;
    TGMusicPlayerOrderType orderType = shuffle ? TGMusicPlayerOrderTypeShuffle : TGMusicPlayerOrderTypeOldestFirst;
    [defaults removeObjectForKey:@"musicPlayerShuffle_v1"];
    [defaults removeObjectForKey:@"musicPlayerOrderType_v1"];
    [defaults setObject:@(orderType) forKey:@"musicPlayerOrderType_v2"];
    return orderType;
}

- (TGMusicPlayerRepeatType)storedRepeatTypeValue
{
    return (TGMusicPlayerRepeatType)[[[NSUserDefaults standardUserDefaults] objectForKey:@"musicPlayerRepeatType_v1"] integerValue];
}

- (bool)playItemStreaming:(TGMusicPlayerItem *)item
{
    NSString *publishPath = nil;
    NSString *pathExtension = nil;
    NSString *mimeType = nil;
    OGMediaFetchDescriptor *descriptor = nil;
    if ([item.media isKindOfClass:[OGTorrentTrack class]])
    {
        OGTorrentTrack *track = item.media;
        descriptor = track.descriptor;
        publishPath = track.path;
        pathExtension = track.path.pathExtension;
        mimeType = track.mime;
    }
    else if ([item.media isKindOfClass:[TGVideoMediaAttachment class]])
    {
        if (![OGMediaFetchDescriptor isStreamableVideoAttachment:item.media])
            return false;
        descriptor = [OGMediaFetchDescriptor descriptorForVideoAttachment:item.media publishPath:&publishPath];
        mimeType = @"video/mp4";
        pathExtension = @"mp4";
    }
    else if ([item.media isKindOfClass:[TGDocumentMediaAttachment class]])
    {
        TGDocumentMediaAttachment *document = item.media;
        if (![OGMediaFetchDescriptor isStreamableDocument:document])
            return false;
        descriptor = [OGMediaFetchDescriptor descriptorForDocument:document publishPath:&publishPath];
        mimeType = [OGMediaFetchDescriptor streamMimeTypeForDocument:document pathExtension:&pathExtension];
    }
    if (descriptor == nil || mimeType == nil)
        return false;
    if ([(NSNumber *)item.key intValue] == 0)
    {
        publishPath = [TGMusicPlayerItemSignals pathForItem:item];
        if (publishPath.length == 0)
            return false;
        descriptor.storePath = [publishPath stringByAppendingString:@".parts"];
    }
    OGMediaStream *stream = [[OGMediaStreamServer sharedServer] streamWithDescriptor:descriptor publishPath:publishPath mimeType:mimeType pathExtension:pathExtension];
    if (stream == nil)
        return false;
    NSTimeInterval duration = [[TGMusicPlayer attributesForItem:item][@"duration"] doubleValue];
    TGModernConversationAudioPlayer *player = [[TGModernConversationAudioPlayer alloc] initWithStream:stream pathExtension:pathExtension duration:duration music:!_currentPlaylist.voice controlAudioSession:false];
    if (player.audioPlayer == nil)
    {
        [stream invalidate];
        return false;
    }
    [_player stop];
    _player = player;
    self.activeStream = stream;
    [self startPlayer:item path:publishPath];
    return true;
}

- (void)playItem:(TGMusicPlayerItem *)item
{
    NSString *path = [TGMusicPlayerItemSignals pathForItem:item];
    if ([path pathExtension].length == 0 && item.isVideo)
    {
        [[NSFileManager defaultManager] createSymbolicLinkAtPath:[path stringByAppendingString:@".mov"] withDestinationPath:[path lastPathComponent] error:nil];
        path = [path stringByAppendingString:@".mov"];
    }
    if (!([_player isPlaybackFinished] && [_player switchToFilePath:path]))
    {
        [_player stop];
        _player = [[TGModernConversationAudioPlayer alloc] initWithFilePath:path music:!_currentPlaylist.voice controlAudioSession:false];
    }
    self.activeStream = nil;
    [self startPlayer:item path:path];
}

- (void)startPlayer:(TGMusicPlayerItem *)item path:(NSString *)path
{
    if (_currentPlaylist.markItemAsViewed) {
        _currentPlaylist.markItemAsViewed(item);
    }
    
    [_player setRate:_rate];
    _player.delegate = self;

    if (!_currentPlaylist.voice && _compatSessionLease == nil)
    {
        TGMusicPlayer *player = self;
        _compatSessionLease = [[TGAudioSessionManager instance] requestSessionWithType:TGAudioSessionTypePlayMusic interrupted:^
        {
            [player pauseMedia];
        }];
    }
    
    CGFloat duration = _player.duration;
    CGFloat position = (CGFloat)_player.absolutePlaybackPosition;
    CGFloat offset = 0.0f;
    
    if (isnan(duration) || duration < FLT_EPSILON)
        duration = [[TGMusicPlayer attributesForItem:item][@"duration"] intValue];
    
    if (!isnan(duration) && duration > FLT_EPSILON)
    {
        if (!isnan(position) && position > FLT_EPSILON)
            offset = position / duration;
        else
            offset = 0.0f;
    }
    else
        duration = 0.0f;
    
    TGMusicPlayerOrderType orderType = [self storedOrderTypeValue];
    TGMusicPlayerRepeatType repeatType = [self storedRepeatTypeValue];
    
    NSURL *itemUrl = [NSURL fileURLWithPath:path];
    bool torrent = [item.media isKindOfClass:[OGTorrentTrack class]];
    UIImage *cover = torrent ? [(OGTorrentTrack *)item.media cover] : nil;
    SSignal *art = torrent ? [TGMusicPlayerItemSignals albumArtForItem:item thumbnail:false] : [TGMusicPlayerItemSignals _albumArtForUrl:itemUrl multicastManager:_albumArtMulticastManager];
    SSignal *artSync = cover ? [SSignal single:cover] : [TGMusicPlayerItemSignals _albumArtSyncForUrl:itemUrl];
    TGMusicPlayerItemPosition itemPosition = [TGMusicPlayer itemPosition:item inArray:_currentPlaylist.items];
    [self setCurrentStatus:[[TGMusicPlayerStatus alloc] initWithItem:item player:_player.audioPlayer position:itemPosition paused:false offset:offset duration:duration rate:_rate albumArt:art albumArtSync:artSync downloadedStatus:[_player isStreaming] ? TGMusicPlayerDownloadingStatusMakeStreaming(0.0f) : TGMusicPlayerDownloadingStatusMake(true, false, 1.0f) isVoice:item.isVoice orderType:!item.isVoice ? orderType : TGMusicPlayerOrderTypeOldestFirst repeatType:!item.isVoice ? repeatType : TGMusicPlayerRepeatTypeNone]];
    
    [self requestControlsWithPlay:false];
    if (_fadingPlayer != nil)
        [_player fadeFromVolume:0.0f toVolume:1.0f duration:_crossfadeDuration];
    if (_sourcePosition > 0)
        [_player playFromSeconds:_sourcePosition];
    else
        [_player play];
    _sourcePosition = 0;
    _selectedSource = nil;
    [_trackHandoff finish];
    
    [self startUpdatePositionTimer];
    if (_sourcePaused) {
        _sourcePaused = false;
        [self pauseMedia];
    }
    if (torrent && !_manualSource && ![(OGTorrentTrack *)item.media editionKey] && [_player isStreaming])
        [self observeSourcesForItem:item];
}

- (void)updateNextItemAvailability
{
    TGMusicPlayerItem *nextItem = _currentStatus.repeatType == TGMusicPlayerRepeatTypeOne ? nil : [self og_queuedItemInPlaylist];
    
    NSArray *items = (_currentStatus.orderType == TGMusicPlayerOrderTypeShuffle  ? _currentPlaylist.shuffledItems : _currentPlaylist.items);
    
    if (nextItem == nil && _currentStatus.item != nil)
    {
        NSInteger index = -1;
        for (TGMusicPlayerItem *item in items)
        {
            index++;
            if (TGObjectCompare(_currentStatus.item.key, item.key))
            {
                NSInteger nextIndex = [self nextIndexWithIndex:index items:items forward:true isVoice:item.isVoice allowReturn:_currentStatus.repeatType == TGMusicPlayerRepeatTypeAll orderType:_currentStatus.orderType];
                if (nextIndex >= 0 && nextIndex < (NSInteger)items.count)
                    nextItem = items[nextIndex];
                break;
            }
        }
    }
    
    if (!TGObjectCompare(nextItem.key, _currentNextItem.key))
    {
        _currentNextItem = nextItem;
        
        if (_currentNextItem != nil)
        {
            if (_nextItemDisposable == nil)
                _nextItemDisposable = [[SMetaDisposable alloc] init];
            
            [_nextItemDisposable setDisposable:nil];
            SSignal *nextSignal = [TGMusicPlayerItemSignals itemAvailability:_currentNextItem priority:false allowDownload:!OGPlatformMediaDownloadsRequireUserAction()];
            if ([_currentNextItem.media isKindOfClass:[OGTorrentTrack class]] && [_currentStatus.item.media isKindOfClass:[OGTorrentTrack class]])
            {
                nextSignal = [[[[TGMusicPlayerItemSignals itemAvailability:_currentStatus.item priority:true allowDownload:true] filter:^bool(id next)
                {
                    return TGMusicPlayerItemAvailabilityUnpack([next longLongValue]).downloaded;
                }] take:1] mapToSignal:^SSignal *(__unused id next)
                {
                    return nextSignal;
                }];
            }
            SSignal *downloadedSignal = [[nextSignal deliverOn:_queue] filter:^bool(id next)
            {
                return TGMusicPlayerItemAvailabilityUnpack([next longLongValue]).downloaded;
            }];
            [_nextItemDisposable setDisposable:[downloadedSignal startWithNext:^(__unused id next)
            {
                [self og_compat_stageNextItem];
            }]];
        }
        else {
            [_nextItemDisposable setDisposable:nil];
        }
    }
}

+ (TGMusicPlayerItemPosition)itemPosition:(TGMusicPlayerItem *)item inArray:(NSArray *)array
{
    NSInteger index = -1;
    for (TGMusicPlayerItem *listItem in array)
    {
        index++;
        if (TGObjectCompare(listItem.key, item.key))
            return (TGMusicPlayerItemPosition){.index = (NSUInteger)index, .count = array.count};
    }
    return (TGMusicPlayerItemPosition){.index = 0, .count = 1};
}

- (id)playlistMetadata {
    id result = nil;
    @synchronized(self) {
        result = _playlistMetadata;
    }
    return result;
}

- (void)setPlaylist:(SSignal *)playlist initialItemKey:(id<NSCopying>)initialItemKey metadata:(id)metadata {
    @synchronized(self) {
        _playlistMetadata = metadata;
    }
    
    [_queue dispatch:^{
        [_currentPlaylistDisposable setDisposable:nil];
        
        if (playlist == nil) {
            _rate = 1.0f;
            [self _setPlaylist:nil initialItemKey:nil forceRestart:true];
        }
        else
        {
            OGCompatMusicPlayerRef *selfRef = _compatSelfRef;
            id<SDisposable> delayedSwitchItemDisposable = [[[[SSignal complete] onStart:^
            {
                TGMusicPlayer *strongSelf = OGCompatResolveMusicPlayer(selfRef);
                if (strongSelf != nil)
                    [strongSelf playMediaFromItem:nil];
            }] delay:1.0 onQueue:_queue] startWithNext:nil];
            __block bool firstValue = true;
            [_currentPlaylistDisposable setDisposable:[[playlist deliverOn:_queue] startWithNext:^(TGMusicPlayerPlaylist *value)
            {
                [delayedSwitchItemDisposable dispose];
                
                TGMusicPlayer *strongSelf = OGCompatResolveMusicPlayer(selfRef);
                if (strongSelf != nil)
                {
                    [strongSelf _setPlaylist:value initialItemKey:initialItemKey forceRestart:firstValue];
                    firstValue = false;
                }
            }]];
        }
    }];
}

- (void)_setPlaylist:(TGMusicPlayerPlaylist *)incomingPlaylist initialItemKey:(id<NSCopying>)initialItemKey forceRestart:(bool)forceRestart
{
    [_queue dispatch:^
    {
        if ((forceRestart || incomingPlaylist == nil || incomingPlaylist.voice) && _queuedKeys.count != 0)
        {
            [_queuedKeys removeAllObjects];
            [self og_publishQueue];
        }
        TGMusicPlayerPlaylist *playlist = incomingPlaylist;
        if (forceRestart || playlist == nil || playlist.voice)
        {
            [self og_clearContinuation];
            _arrangedKeys = nil;
        }
        else if (_continuationItems.count != 0)
            playlist = [playlist playlistContinuedWithItems:_continuationItems ascending:[self og_continuationAscending]];
        if (_arrangedKeys != nil)
            playlist = [playlist playlistArrangedByKeys:_arrangedKeys];
        if (!TGObjectCompare(_currentPlaylist, playlist))
        {
            TGMusicPlayerPlaylist *previousPlaylist = _currentPlaylist;
            if (previousPlaylist != nil && playlist != nil && previousPlaylist.voice != playlist.voice)
                _rate = 1.0f;
            bool shuffle = [self storedOrderTypeValue] == TGMusicPlayerOrderTypeShuffle;
            
            _currentPlaylist = (previousPlaylist.items.count == 0 && shuffle) ? [playlist playlistWithShuffledItems] : playlist;
            if (_currentPlaylist.voice)
                [self og_compat_dropSessionLease];
            if (playlist != nil) {
                [self updateAudioSession];
            }
            
            if (_currentPlaylist == nil || _currentPlaylist.items.count == 0)
                [self playMediaFromItem:nil];
            else
            {
                bool currentItemFound = false;
                id<NSObject> nextItemKey = nil;
                if (!forceRestart && _currentStatus != nil)
                {
                    bool match = false;
                    bool found = false;
                    for (TGMusicPlayerItem *previousItem in previousPlaylist.items)
                    {
                        if ([previousItem.key isEqual:_currentStatus.item.key]) {
                            match = true;
                        }
                        
                        if (match) {
                            for (TGMusicPlayerItem *item in _currentPlaylist.items)
                            {
                                if ([item.key isEqual:_currentStatus.item.key])
                                {
                                    if (shuffle)
                                        _currentPlaylist = [_currentPlaylist playlistWithShuffleFromPlaylist:previousPlaylist currentItem:item];
                                    
                                    TGMusicPlayerItemPosition itemPosition = [TGMusicPlayer itemPosition:item inArray:_currentPlaylist.items];
                                    
                                    [self setCurrentStatus:[[TGMusicPlayerStatus alloc] initWithItem:item player:_player.audioPlayer position:itemPosition paused:_currentStatus.paused offset:_currentStatus.offset duration:_currentStatus.duration rate:_currentStatus.rate albumArt:_currentStatus.albumArt albumArtSync:_currentStatus.albumArtSync downloadedStatus:_currentStatus.downloadedStatus isVoice:_currentStatus.isVoice orderType:_currentStatus.orderType repeatType:_currentStatus.repeatType]];
                                    
                                    currentItemFound = true;
                                    found = true;
                                    break;
                                } else if ([item.key isEqual:previousItem.key]) {
                                    nextItemKey = item.key;
                                    found = true;
                                    break;
                                }
                            }
                        }
                        
                        if (found) {
                            break;
                        }
                    }
                    
                    if (!currentItemFound)
                    {
                        id<NSObject, NSCopying> aliasKey = _currentPlaylist.itemKeyAliases[_currentStatus.item.key];
                        if (aliasKey != nil)
                        {
                            for (TGMusicPlayerItem *item in _currentPlaylist.items)
                            {
                                if ([aliasKey isEqual:_currentStatus.item.key])
                                {
                                    if (shuffle)
                                        _currentPlaylist = [_currentPlaylist playlistWithShuffleFromPlaylist:previousPlaylist currentItem:item];
                                    
                                    TGMusicPlayerItemPosition itemPosition = [TGMusicPlayer itemPosition:item inArray:_currentPlaylist.items];
                                    
                                    [self setCurrentStatus:[[TGMusicPlayerStatus alloc] initWithItem:item player:_player.audioPlayer position:itemPosition paused:_currentStatus.paused offset:_currentStatus.offset duration:_currentStatus.duration rate:_currentStatus.rate albumArt:_currentStatus.albumArt albumArtSync:_currentStatus.albumArtSync downloadedStatus:_currentStatus.downloadedStatus isVoice:_currentStatus.isVoice orderType:_currentStatus.orderType repeatType:_currentStatus.repeatType]];
                                    
                                    currentItemFound = true;
                                    break;
                                }
                            }
                        }
                    }
                }
                
                if (!currentItemFound) {
                    if (shuffle)
                        _currentPlaylist = [_currentPlaylist playlistWithShuffledItems];
                    
                    if (nextItemKey != nil) {
                        for (TGMusicPlayerItem *item in _currentPlaylist.items)
                        {
                            if ([item.key isEqual:nextItemKey])
                            {
                                [self playMediaFromItem:item];
                                currentItemFound = true;
                                break;
                            }
                        }
                    } else if (initialItemKey != nil) {
                        for (TGMusicPlayerItem *item in _currentPlaylist.items)
                        {
                            if ([item.key isEqual:initialItemKey])
                            {
                                [self playMediaFromItem:item];
                                currentItemFound = true;
                                break;
                            }
                        }
                    }
                }
                
                NSArray *items = shuffle ? _currentPlaylist.shuffledItems : _currentPlaylist.items;
                
                if (!currentItemFound)
                    [self playMediaFromItem:items.firstObject];
            }
            
            if (_continuationItems.count != 0 && _currentPlaylist != nil)
            {
                _currentPlaylist = [_currentPlaylist playlistContinuedWithItems:_continuationItems ascending:[self og_continuationAscending]];
                if (_arrangedKeys != nil)
                    _currentPlaylist = [_currentPlaylist playlistArrangedByKeys:_arrangedKeys];
                if (_currentStatus.item != nil)
                    [self setCurrentStatus:[[TGMusicPlayerStatus alloc] initWithItem:_currentStatus.item player:_player.audioPlayer position:[TGMusicPlayer itemPosition:_currentStatus.item inArray:_currentPlaylist.items] paused:_currentStatus.paused offset:_currentStatus.offset duration:_currentStatus.duration rate:_currentStatus.rate albumArt:_currentStatus.albumArt albumArtSync:_currentStatus.albumArtSync downloadedStatus:_currentStatus.downloadedStatus isVoice:_currentStatus.isVoice orderType:_currentStatus.orderType repeatType:_currentStatus.repeatType]];
            }
            
            [self updateNextItemAvailability];
            
            if (playlist == nil) {
                [self og_compat_dropSessionLease];
                [self updateAudioSession];
                [_currentRemoteControls setDisposable:nil];
            }
            
            _playlistPipe.sink(_currentPlaylist);
            [self og_requestContinuationIfLast];
        }
    }];
}

- (void)controlPlay
{
    [_queue dispatch:^
    {
        TGMusicPlayerStatus *status = _currentStatus;
        if (status != nil && status.paused)
            [self playMediaFromItem:status.item force:_player == nil];
    }];
}

- (void)controlPlayPause {
    [_queue dispatch:^ {
        if (_currentStatus != nil) {
            if (_currentStatus.paused) {
                [self playMediaFromItem:_currentStatus.item force:_player == nil];
            } else {
                [self playMediaFromItem:_currentStatus.item];
            }
        }
    }];
}

- (void)controlPause {
    [self controlPause:nil];
}

- (void)controlPause:(void (^)())completion
{
    [self pauseMedia:completion];
}

- (void)prepareForRecording:(void (^)())completion
{
    [_queue dispatch:^
    {
        if (_currentPlaylist.voice || [TGOnegramSettings boolForKey:TGOnegramSettingPauseMusicOnRecording])
            [self pauseMedia:completion];
        else if (completion != nil)
            completion();
    }];
}

- (NSInteger)nextIndexWithIndex:(NSInteger)index items:(NSArray *)items forward:(bool)forward isVoice:(bool)isVoice allowReturn:(bool)allowReturn orderType:(TGMusicPlayerOrderType)orderType
{
    if (isVoice)
        orderType = TGMusicPlayerOrderTypeOldestFirst;
    
    NSInteger nextIndex = 0;
    if (orderType == TGMusicPlayerOrderTypeOldestFirst)
    {
        if (forward)
        {
            nextIndex = index + 1;
            if (allowReturn && nextIndex >= (NSInteger)items.count)
                nextIndex = 0;
        }
        else
        {
            if (_currentStatus.duration == _currentStatus.duration && _currentStatus.duration > FLT_EPSILON && _currentStatus.offset * _currentStatus.duration > 5.0)
            {
                nextIndex = index;
            }
            else
            {
                nextIndex = index - 1;
                if (allowReturn && nextIndex < 0)
                    nextIndex = items.count - 1;
            }
        }
    }
    else
    {
        if (forward)
        {
            nextIndex = index - 1;
            if (allowReturn && nextIndex < 0)
                nextIndex = items.count - 1;
        }
        else
        {
            if (_currentStatus.duration == _currentStatus.duration && _currentStatus.duration > FLT_EPSILON && _currentStatus.offset * _currentStatus.duration > 5.0)
            {
                nextIndex = index;
            }
            else
            {
                nextIndex = index + 1;
                if (allowReturn && nextIndex >= (NSInteger)items.count)
                    nextIndex = 0;
            }
        }
    }
    return nextIndex;
}

- (void)controlAdvance:(bool)forward
{
    [_queue dispatch:^
    {
        _advanceWhenReady = false;
        _awaitingContinuation = false;
        if (forward)
        {
            TGMusicPlayerItem *queuedItem = [self og_queuedItemInPlaylist];
            if (queuedItem != nil)
            {
                [self playMediaFromItem:queuedItem];
                return;
            }
        }
        NSArray *items = _currentStatus.orderType == TGMusicPlayerOrderTypeShuffle ? _currentPlaylist.shuffledItems : _currentPlaylist.items;
        
        if (items.count != 0)
        {
            if (_currentStatus.item != nil)
            {
                NSInteger index = -1;
                for (TGMusicPlayerItem *item in items)
                {
                    index++;
                    
                    if (TGObjectCompare(item.key, _currentStatus.item.key))
                    {
                        if (forward && [self og_continuesPlaylist] && [_currentStatus.item.media isKindOfClass:[OGTorrentTrack class]])
                        {
                            NSInteger following = [self nextIndexWithIndex:index items:items forward:true isVoice:false allowReturn:false orderType:_currentStatus.orderType];
                            if (following < 0 || following >= (NSInteger)items.count)
                            {
                                [self og_requestContinuationIfLast];
                                if (_continuationPending && TGObjectCompare(_continuationKey, item.key))
                                {
                                    _advanceWhenReady = true;
                                    return;
                                }
                            }
                        }
                        NSInteger nextIndex = [self nextIndexWithIndex:index items:items forward:forward isVoice:_currentStatus.isVoice allowReturn:true orderType:_currentStatus.orderType];
                        if (nextIndex == index)
                        {
                            [self _seekToPosition:0.0];
                            [self controlPlay];
                        }
                        else
                            [self playMediaFromItem:items[nextIndex]];
                        break;
                    }
                }
            }
            else
                [self playMediaFromItem:items.firstObject];
        }
    }];
}

- (void)controlNext
{
    [self controlAdvance:true];
}

- (void)controlPrevious
{
    [self controlAdvance:false];
}

- (void)controlSeekToPosition:(CGFloat)position
{
    [_queue dispatch:^
    {
        _advanceWhenReady = false;
        _awaitingContinuation = false;
        CGFloat duration = _player.duration;
        if (!isnan(duration) && duration > FLT_EPSILON)
            [self _seekToPosition:duration * position];
    }];
}

- (void)controlSeekToSeconds:(NSTimeInterval)seconds forItem:(TGMusicPlayerItem *)item
{
    [_queue dispatch:^{
        TGMusicPlayerItem *current = _currentStatus.item;
        if (!current || ![current.key isEqual:item.key] || current.peerId != item.peerId || current.conversationId != item.conversationId)
            return;
        NSTimeInterval duration = _player.duration;
        if (!isfinite(seconds) || !isfinite(duration) || seconds < 0 || seconds >= duration)
            return;
        _advanceWhenReady = false;
        _awaitingContinuation = false;
        if (_currentStatus.paused) {
            [self requestControlsWithPlay:false];
            [self updateAudioSession];
        }
        if (_probing && !_sourceFailure) {
            [_probeRequest setDisposable:nil];
            _probing = false;
        }
        _slowSince = 0;
        _lastSourceCheck = CACurrentMediaTime();
        [self _seekToPosition:seconds];
        if (!_updateTimer) [self startUpdatePositionTimer];
    }];
}

- (void)controlSetRate:(CGFloat)rate
{
    _rate = rate;
    
    [_queue dispatch:^
    {
        [_player setRate:rate];
        [self setCurrentStatus:[[TGMusicPlayerStatus alloc] initWithItem:_currentStatus.item player:_player.audioPlayer position:_currentStatus.position paused:_currentStatus.paused offset:_currentStatus.offset duration:_currentStatus.duration rate:rate albumArt:_currentStatus.albumArt albumArtSync:_currentStatus.albumArtSync downloadedStatus:_currentStatus.downloadedStatus isVoice:_currentStatus.isVoice orderType:_currentStatus.orderType repeatType:_currentStatus.repeatType]];
    }];
}

- (void)controlToggleRate
{
    CGFloat targetRate = 1.0f;
    
    if (_rate < 1.75f)
        targetRate = 1.8f;
    else
        targetRate = 1.0f;
    
    [self controlSetRate:targetRate];
}

- (void)_dispatch:(dispatch_block_t)block {
    [_queue dispatch:^{
        if (block) {
            block();
        }
    }];
}

- (void)controlOrder {
    [_queue dispatch:^{
        TGMusicPlayerOrderType orderType = _currentStatus.orderType;
        
        switch (orderType) {
            case TGMusicPlayerOrderTypeOldestFirst:
                orderType = TGMusicPlayerOrderTypeNewestFirst;
                break;
                
            case TGMusicPlayerOrderTypeNewestFirst:
                orderType = TGMusicPlayerOrderTypeShuffle;
                break;
                
            default:
                orderType = TGMusicPlayerOrderTypeOldestFirst;
                break;
        }
        
        [self controlSetOrderType:orderType];
    }];
}

- (void)controlSetOrderType:(TGMusicPlayerOrderType)orderType {
    [_queue dispatch:^{
        [[NSUserDefaults standardUserDefaults] setObject:@(orderType) forKey:@"musicPlayerOrderType_v2"];
        
        if (orderType == TGMusicPlayerOrderTypeShuffle && ![_currentPlaylist hasShuffle])
            [self _setPlaylist:[_currentPlaylist playlistWithShuffledItems] initialItemKey:nil forceRestart:false];
        
        [self setCurrentStatus:[[TGMusicPlayerStatus alloc] initWithItem:_currentStatus.item player:_player.audioPlayer position:_currentStatus.position paused:_currentStatus.paused offset:_currentStatus.offset duration:_currentStatus.duration rate:_currentStatus.rate albumArt:_currentStatus.albumArt albumArtSync:_currentStatus.albumArtSync downloadedStatus:_currentStatus.downloadedStatus isVoice:_currentStatus.isVoice orderType:orderType repeatType:_currentStatus.repeatType]];
    }];
}

- (void)controlMoveItem:(TGMusicPlayerItem *)item beforeItem:(TGMusicPlayerItem *)beforeItem
{
    id key = item.key;
    id beforeKey = beforeItem.key;
    if (key == nil || [key isEqual:beforeKey])
        return;
    [_queue dispatch:^
    {
        if (_currentPlaylist == nil || _currentPlaylist.voice)
            return;
        NSMutableArray *keys = [[NSMutableArray alloc] init];
        for (TGMusicPlayerItem *listed in _currentPlaylist.items)
        {
            if (listed.key != nil)
                [keys addObject:listed.key];
        }
        NSUInteger fromIndex = [keys indexOfObject:key];
        if (fromIndex == NSNotFound)
            return;
        [keys removeObjectAtIndex:fromIndex];
        NSUInteger toIndex = beforeKey != nil ? [keys indexOfObject:beforeKey] : NSNotFound;
        [keys insertObject:key atIndex:toIndex != NSNotFound ? toIndex : keys.count];
        _arrangedKeys = keys;
        [self _setPlaylist:_currentPlaylist initialItemKey:nil forceRestart:false];
    }];
}

- (void)controlRepeat {
    [_queue dispatch:^ {
        TGMusicPlayerRepeatType repeatType = _currentStatus.repeatType;
        switch (repeatType) {
            case TGMusicPlayerRepeatTypeNone:
                repeatType = TGMusicPlayerRepeatTypeAll;
                break;
                 
            case TGMusicPlayerRepeatTypeAll:
                repeatType = TGMusicPlayerRepeatTypeOne;
                break;
                 
            default:
                repeatType = TGMusicPlayerRepeatTypeNone;
                break;
        }
        
        [self controlSetRepeatType:repeatType];
    }];
}

- (void)controlSetRepeatType:(TGMusicPlayerRepeatType)repeatType {
    [_queue dispatch:^{
        [[NSUserDefaults standardUserDefaults] setObject:@(repeatType) forKey:@"musicPlayerRepeatType_v1"];
         
        [self setCurrentStatus:[[TGMusicPlayerStatus alloc] initWithItem:_currentStatus.item player:_player.audioPlayer position:_currentStatus.position paused:_currentStatus.paused offset:_currentStatus.offset duration:_currentStatus.duration rate:_currentStatus.rate albumArt:_currentStatus.albumArt albumArtSync:_currentStatus.albumArtSync downloadedStatus:_currentStatus.downloadedStatus isVoice:_currentStatus.isVoice orderType:_currentStatus.orderType repeatType:repeatType]];
    }];
}

- (void)setCurrentStatus:(TGMusicPlayerStatus *)currentStatus
{
    TGMusicPlayerStatus *previousStatus = _currentStatus;
    _currentStatus = currentStatus;
    if (!TGObjectCompare(currentStatus.item.key, previousStatus.item.key) || currentStatus.repeatType != previousStatus.repeatType || currentStatus.orderType != previousStatus.orderType)
    {
        if (_continuationPending)
        {
            [_continuationDisposable setDisposable:nil];
            _continuationPending = false;
            _continuationKey = nil;
            _advanceWhenReady = false;
            _awaitingContinuation = false;
        }
        [self og_requestContinuationIfLast];
    }
#if OG_PLUGINS_AVAILABLE && __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
    if (!currentStatus.paused && [currentStatus.player isKindOfClass:[TGNativeAudioPlayer class]])
    {
        AVPlayerItem *item = ((TGNativeAudioPlayer *)currentStatus.player).player.currentItem;
        if (item.status == AVPlayerItemStatusReadyToPlay)
            OGPluginMusicAudioTapAttach(item);
    }
#endif
    _playingStatusPipe.sink(currentStatus);
    
    if (!TGObjectCompare(currentStatus.item.key, previousStatus.item.key))
    {
        if (currentStatus.item == nil)
        {
            [_currentAlbumArtDisposable dispose];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
            if (OGCompatNowPlayingAvailable())
            {
                TGDispatchOnMainThread(^{
                    [[MPNowPlayingInfoCenter defaultCenter] setNowPlayingInfo:nil];
                });
            }
#endif
        }
        else
        {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
            NSDictionary *attributes = [TGMusicPlayer attributesForItem:currentStatus.item];

            if (OGCompatNowPlayingAvailable())
            {
                if (_currentAlbumArtDisposable == nil)
                    _currentAlbumArtDisposable = [[SMetaDisposable alloc] init];

                [_currentAlbumArtDisposable setDisposable:[[[[SSignal single:nil] then:[TGMusicPlayerItemSignals albumArtForItem:currentStatus.item thumbnail:false]] deliverOn:[SQueue mainQueue]] startWithNext:^(UIImage *image)
                {
                NSMutableDictionary *songInfo = [[NSMutableDictionary alloc] init];
                
                if (image != nil)
                {
                    MPMediaItemArtwork *albumArt = [[MPMediaItemArtwork alloc] initWithImage:image];
                    [songInfo setObject:albumArt forKey:MPMediaItemPropertyArtwork];
                }
                
                NSString *title = @"";
                NSString *performer = @"";
                
                if (attributes[@"title"] != nil)
                    title = attributes[@"title"];
                if (attributes[@"performer"] != nil)
                    performer = attributes[@"performer"];
                
                if (title.length == 0)
                {
                    if ([currentStatus.item.media isKindOfClass:[TGDocumentMediaAttachment class]]) {
                        title = ((TGDocumentMediaAttachment *)currentStatus.item.media).fileName;
                        
                        for (id attribute in ((TGDocumentMediaAttachment *)currentStatus.item.media).attributes) {
                            if ([attribute isKindOfClass:[TGDocumentAttributeAudio class]]) {
                                if (((TGDocumentAttributeAudio *)attribute).isVoice) {
                                    title = TGLocalized(@"MusicPlayer.VoiceNote");
                                    performer = @"Telegram";
                                }
                                break;
                            }
                        }
                    }
                }
                
                if (title.length == 0)
                    title = @"Unknown Track";
                
                if (performer.length == 0)
                    performer = @"Unknown Artist";
                
                [songInfo setObject:title forKey:MPMediaItemPropertyTitle];
                [songInfo setObject:performer forKey:MPMediaItemPropertyArtist];
                OGCompatFillPlaybackProgress(songInfo, currentStatus);
                
                    [[MPNowPlayingInfoCenter defaultCenter] setNowPlayingInfo:songInfo];
                }]];
            }
            else
            {
                [_currentAlbumArtDisposable setDisposable:nil];
            }
#else
            [_currentAlbumArtDisposable setDisposable:nil];
#endif
        }
    }

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    bool sameTrack = TGObjectCompare(previousStatus.item.key, currentStatus.item.key);
    bool samePauseState = previousStatus == nil || currentStatus == nil || previousStatus.paused == currentStatus.paused;
    bool needsProgressRefresh = currentStatus.item != nil && !(sameTrack && samePauseState);
    if (needsProgressRefresh && OGCompatNowPlayingAvailable())
    {
        TGDispatchOnMainThread(^{
            MPNowPlayingInfoCenter *infoCenter = [MPNowPlayingInfoCenter defaultCenter];
            NSMutableDictionary *songInfo = [[infoCenter nowPlayingInfo] mutableCopy];
            if (songInfo != nil)
            {
                OGCompatFillPlaybackProgress(songInfo, currentStatus);
                [infoCenter setNowPlayingInfo:songInfo];
            }
        });
    }
#endif
}

- (void)_seekToPosition:(NSTimeInterval)position
{
    if (!_player || !isfinite(position) || position < 0) return;
    [self cancelCrossfade];
    [_player playFromSeconds:position];
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    if (OGCompatNowPlayingAvailable())
    {
        TGDispatchOnMainThread(^{
            NSMutableDictionary *info = [[[MPNowPlayingInfoCenter defaultCenter] nowPlayingInfo] mutableCopy];
            if (info != nil)
            {
                info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = @(position);
                [[MPNowPlayingInfoCenter defaultCenter] setNowPlayingInfo:info];
            }
        });
    }
#endif
}

- (void)updateScrubbingPosition
{
    if (_player != nil)
    {
        CGFloat duration = _player.duration;
        CGFloat position = _player.absolutePlaybackPosition;
        CGFloat offset = 0.0f;
        if (duration != duration || duration < FLT_EPSILON)
            duration = [[TGMusicPlayer attributesForItem:_currentStatus.item][@"duration"] intValue];
        if (!isnan(duration) && duration > FLT_EPSILON)
        {
            if (!isnan(position) && position > FLT_EPSILON)
                offset = position / duration;
            else
                offset = 0.0f;

            [_trackHandoff noteRemainingPlaybackTime:duration - position];
        }
        
        [self setCurrentStatus:[[TGMusicPlayerStatus alloc] initWithItem:_currentStatus.item player:_player.audioPlayer position:_currentStatus.position paused:false offset:offset duration:duration rate:_currentStatus.rate albumArt:_currentStatus.albumArt albumArtSync:_currentStatus.albumArtSync downloadedStatus:_currentStatus.downloadedStatus isVoice:_currentStatus.isVoice orderType:_currentStatus.orderType repeatType:_currentStatus.repeatType]];
        [self checkSources];
        [self crossfadeIfNeeded];
    }
}

- (NSTimeInterval)crossfadeDurationAtCurrentPosition
{
    NSTimeInterval duration = _player.duration;
    NSTimeInterval position = _player.absolutePlaybackPosition;
    NSTimeInterval limit = [TGOnegramSettings integerForKey:TGOnegramSettingPlayerCrossfade];
    if (limit <= 0.0 || !isfinite(duration) || !isfinite(position) || duration < limit * 2.0)
        return 0.0;
    NSTimeInterval remaining = (duration - position) / MAX(_rate, 0.1f);
    return remaining >= TGMusicPlayerMinimumCrossfade && remaining <= limit ? remaining : 0.0;
}

- (void)crossfadeIfNeeded
{
    TGMusicPlayerItem *nextItem = _currentNextItem;
    if (nextItem == nil || nextItem == _crossfadeItem || nextItem.isVoice || _currentPlaylist.voice || _currentStatus.isVoice || _currentStatus.paused || _currentStatus.repeatType == TGMusicPlayerRepeatTypeOne || _currentStatus.repeatType == TGMusicPlayerRepeatTypeOnce)
        return;
    if (TGObjectCompare(nextItem.key, _currentStatus.item.key) || [_player isPlaybackFinished] || [self crossfadeDurationAtCurrentPosition] <= 0.0)
        return;
    if ([self og_compat_storedPathForItem:nextItem] == nil || [[TGOnegramSleepTimer instance] isUntilEndOfTrack])
        return;
    _crossfadeItem = nextItem;
    [self playMediaFromItem:nextItem];
}

- (void)retirePlayerWithCrossfade:(NSTimeInterval)duration
{
    _fadingPlayer = _player;
    _fadingPlayer.delegate = nil;
    _player = nil;
    _crossfadeDuration = duration;
    [_fadingPlayer fadeFromVolume:1.0f toVolume:0.0f duration:duration];
    
    OGCompatMusicPlayerRef *selfRef = _compatSelfRef;
    _crossfadeTimer = [[STimer alloc] initWithTimeout:duration repeat:false completion:^
    {
        [OGCompatResolveMusicPlayer(selfRef) finishCrossfade];
    } queue:_queue];
    [_crossfadeTimer start];
}

- (void)finishCrossfade
{
    [_crossfadeTimer invalidate];
    _crossfadeTimer = nil;
    [_fadingPlayer stop];
    _fadingPlayer = nil;
}

- (void)cancelCrossfade
{
    [self finishCrossfade];
    [_player fadeFromVolume:1.0f toVolume:1.0f duration:0.0];
}

- (void)og_pauseFinishedTrack
{
    [self _seekToPosition:0.0f];
    
    if (_player != nil) {
        [_player pause:^{
            [self requestControlsWithPlay:true];
        }];
    } else {
        [self requestControlsWithPlay:true];
    }
    
    [_updateTimer invalidate];
    _updateTimer = nil;
    
    CGFloat duration = _player.duration;
    if (isnan(duration) || duration < FLT_EPSILON)
        duration = 0.0f;
    
    [self setCurrentStatus:[[TGMusicPlayerStatus alloc] initWithItem:_currentStatus.item player:_player.audioPlayer position:_currentStatus.position paused:true offset:0.0f duration:duration rate:_currentStatus.rate albumArt:_currentStatus.albumArt albumArtSync:_currentStatus.albumArtSync downloadedStatus:_currentStatus.downloadedStatus isVoice:_currentStatus.isVoice orderType:_currentStatus.orderType repeatType:_currentStatus.repeatType]];
}

- (void)audioPlayerDidPause
{
    [_queue dispatch:^{
        if ([_player isPaused] && !_currentStatus.paused)
            [self pauseMedia];
    }];
}

- (void)audioPlayerDidFinish
{
    [_queue dispatch:^
    {
        if (!_currentPlaylist.voice && ![_player isPlaybackFinished]) return;
        bool waitsForManualDownload = OGPlatformMediaDownloadsRequireUserAction() && _currentNextItem != nil && _currentStatus.repeatType != TGMusicPlayerRepeatTypeOne && _currentStatus.repeatType != TGMusicPlayerRepeatTypeOnce;
        if (waitsForManualDownload && [self og_compat_storedPathForItem:_currentNextItem] == nil)
        {
            [self controlPause];
            return;
        }
        if (_currentStatus.item != nil && _currentPlaylist.voice && [TGOnegramSettings boolForKey:TGOnegramSettingMessagesNoAutoNextVoice])
        {
            id metadata = [self playlistMetadata];
            [self setPlaylist:nil initialItemKey:nil metadata:nil];
            [self requestControlsWithPlay:true];
            _playlistFinishedPipe.sink(metadata);
            _rate = 1.0f;
            return;
        }
        if (_currentStatus.item != nil && !_currentPlaylist.voice && [[TGOnegramSleepTimer instance] consumeEndOfTrack])
        {
            [self og_pauseFinishedTrack];
            return;
        }
        if (_currentStatus.item != nil && !_currentPlaylist.voice && _currentStatus.repeatType == TGMusicPlayerRepeatTypeOnce)
        {
            [self og_pauseFinishedTrack];
            return;
        }
        [_trackHandoff holdIfInBackground];
        if (_currentStatus.item != nil)
        {
            if (_currentStatus.repeatType != TGMusicPlayerRepeatTypeOne && [self og_queuedItemInPlaylist] != nil)
            {
                TGModernConversationAudioPlayer *retired = _player;
                _player = nil;
                [retired pause:^{}];
                [self controlAdvance:true];
            }
            else if (_currentStatus.repeatType == TGMusicPlayerRepeatTypeOne)
            {
                [self playMediaFromItem:_currentStatus.item force:true];
            }
            else
            {
                NSArray *items = _currentStatus.orderType == TGMusicPlayerOrderTypeShuffle && !_currentPlaylist.voice ? _currentPlaylist.shuffledItems : _currentPlaylist.items;
                NSInteger index = -1;
                for (TGMusicPlayerItem *item in items)
                {
                    index++;
                    if (TGObjectCompare(item.key, _currentStatus.item.key))
                    {
                        NSInteger lastIndex = item.isVoice || _currentStatus.orderType == TGMusicPlayerOrderTypeOldestFirst ? (NSInteger)items.count - 1 : 0;
                        if (index == lastIndex)
                        {
                            if (_currentPlaylist.voice) {
                                id metadata = [self playlistMetadata];
                                [self setPlaylist:nil initialItemKey:nil metadata:nil];
								[self requestControlsWithPlay:true];
                                
                                _playlistFinishedPipe.sink(metadata);
                                _rate = 1.0f;
                            } else {
                                if (_currentStatus.repeatType == TGMusicPlayerRepeatTypeNone)
                                {
                                    [self og_pauseFinishedTrack];
                                    _awaitingContinuation = _continuationPending && TGObjectCompare(_continuationKey, _currentStatus.item.key);
                                }
                                else
                                {
                                    bool force = !_currentPlaylist.voice && items.count == 1;
                                    [self playMediaFromItem:_currentPlaylist.voice || _currentStatus.orderType == TGMusicPlayerOrderTypeOldestFirst ? items.firstObject : items.lastObject force:force];
                                }
                            }
                        }
                        else
                        {
                            TGModernConversationAudioPlayer *retired = _player;
                            _player = nil;
                            [retired pause:^{}];
                            [self controlAdvance:true];
                        }
                        break;
                    }
                }
            }
        }
    }];
}

+ (OGTorrentTrack *)manualDownloadForItem:(TGMusicPlayerItem *)item
{
    if (![item.media isKindOfClass:[OGTorrentTrack class]] || [OGTorrentAlbum savesPlayedTracks]) return nil;
    OGTorrentTrack *track = item.media;
    return track.saveProgress || !track.saved ? track : nil;
}

+ (void)toggleDownloadForItem:(TGMusicPlayerItem *)item
{
    OGTorrentTrack *track = [self manualDownloadForItem:item];
    if (track.saveProgress) [track cancelSave];
    else if (track) [track save];
}

+ (NSString *)formatForStatus:(TGMusicPlayerStatus *)status
{
    if (![status.item.media isKindOfClass:[OGTorrentTrack class]]) return nil;
    OGTorrentTrack *track = status.item.media;
    if (track.quality.length || status.duration <= 0 || !isfinite(status.duration)) return track.formatLabel;
    return [NSString stringWithFormat:@"%@ · %.0f kbps", track.formatLabel, track.length * 0.008 / status.duration];
}

+ (double)mediaBitrateForItem:(TGMusicPlayerItem *)item
{
    double duration = [[self attributesForItem:item][@"duration"] doubleValue];
    if ([item.media isKindOfClass:[OGTorrentTrack class]] && duration > 0.0)
        return (double)[(OGTorrentTrack *)item.media length] * 8.0 / duration;
    if (![item.media isKindOfClass:[TGDocumentMediaAttachment class]] || duration <= 0.0)
        return 0.0;
    return (double)((TGDocumentMediaAttachment *)item.media).size * 8.0 / duration;
}

- (double)currentStreamDownloadRate
{
    OGMediaStream *stream = self.activeStream;
    if (stream == nil || [stream isComplete])
        return -1.0;
    return [stream downloadRate];
}

+ (NSDictionary *)attributesForItem:(TGMusicPlayerItem *)item
{
    NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];
    
    if (item.performer.length != 0) {
        dict[@"performer"] = item.performer;
    }
    
    if (item.title.length != 0) {
        dict[@"title"] = item.title;
    }
    
    dict[@"duration"] = @(item.duration);
    
    return dict;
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
            if ([[desc portType] isEqualToString:AVAudioSessionPortBluetoothA2DP])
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

- (void)proximityChanged:(NSNotification *)__unused notification
{
    bool proximityState = TGAppDelegateInstance.deviceProximityState;
    [_queue dispatch:^{
        _proximityState = proximityState;
        if (_currentPlaylist.voice && _currentStatus != nil && ![TGMusicPlayer isHeadsetPluggedIn]) {
            _changingProximity = true;
            [self updateAudioSession];
            _changingProximity = false;
            
            if (_proximityState) {
                if (_currentStatus.paused) {
                    [self controlPlay];
                }
            } else {
                [self controlPause];
            }
        }
    }];
}

@end
