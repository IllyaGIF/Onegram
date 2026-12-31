#import <Foundation/Foundation.h>
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGMusicPlayerPlaylist.h"
#import "TGMusicPlayerItem.h"

#import "TGAudioPlayer.h"

typedef struct {
    bool downloaded;
    bool downloading;
    CGFloat progress;
    bool playable;
} TGMusicPlayerDownloadingStatus;

typedef struct {
    NSUInteger index;
    NSUInteger count;
} TGMusicPlayerItemPosition;

typedef enum {
    TGMusicPlayerOrderTypeNewestFirst,
    TGMusicPlayerOrderTypeOldestFirst,
    TGMusicPlayerOrderTypeShuffle
} TGMusicPlayerOrderType;

typedef enum {
    TGMusicPlayerRepeatTypeNone,
    TGMusicPlayerRepeatTypeAll,
    TGMusicPlayerRepeatTypeOne,
    TGMusicPlayerRepeatTypeOnce
} TGMusicPlayerRepeatType;

@class OGTorrentTrack;

@interface TGMusicPlayerStatus : NSObject

@property (nonatomic, strong, readonly) TGAudioPlayer *player;
@property (nonatomic, strong, readonly) TGMusicPlayerItem *item;
@property (nonatomic, readonly) TGMusicPlayerItemPosition position;

@property (nonatomic, readonly) CGFloat rate;

@property (nonatomic, readonly) bool paused;
@property (nonatomic, readonly) CGFloat offset;
@property (nonatomic, readonly) TGMusicPlayerDownloadingStatus downloadedStatus;
@property (nonatomic, readonly) bool isVoice;
@property (nonatomic, readonly) bool isRoundMessage;

@property (nonatomic, readonly) CGFloat duration;

@property (nonatomic, readonly) NSTimeInterval timestamp;

@property (nonatomic, readonly) TGMusicPlayerOrderType orderType;
@property (nonatomic, readonly) TGMusicPlayerRepeatType repeatType;

@property (nonatomic, strong, readonly) SSignal *albumArt;
@property (nonatomic, strong, readonly) SSignal *albumArtSync;

@end

@interface TGMusicPlayer : NSObject

+ (double)mediaBitrateForItem:(TGMusicPlayerItem *)item;
- (double)currentStreamDownloadRate;
- (void)selectSource:(OGTorrentTrack *)track forItem:(TGMusicPlayerItem *)item;
+ (OGTorrentTrack *)manualDownloadForItem:(TGMusicPlayerItem *)item;
+ (void)toggleDownloadForItem:(TGMusicPlayerItem *)item;
+ (NSString *)formatForStatus:(TGMusicPlayerStatus *)status;

@property (nonatomic, strong, readonly) id playlistMetadata;

- (SSignal *)playingStatus;
- (SSignal *)playlistFinished;
- (SSignal *)playlist;

- (void)setPlaylist:(SSignal *)playlist initialItemKey:(id<NSCopying>)initialItemKey metadata:(id)metadata;
- (void)playMediaFromItem:(TGMusicPlayerItem *)item;

- (void)controlPlay;
- (void)controlPause;
- (void)controlPause:(void (^)())completion;
- (void)prepareForRecording:(void (^)())completion;
- (void)controlPlayPause;
- (void)controlNext;
- (void)controlPrevious;
- (void)controlSeekToPosition:(CGFloat)position;
- (void)controlSeekToSeconds:(NSTimeInterval)seconds forItem:(TGMusicPlayerItem *)item;
- (void)controlSetRate:(CGFloat)rate;

- (SSignal *)queuedItemKeys;
- (void)controlEnqueueItem:(TGMusicPlayerItem *)item;
- (void)controlRemoveQueuedItem:(TGMusicPlayerItem *)item;
- (void)controlMoveQueuedItem:(TGMusicPlayerItem *)item beforeItem:(TGMusicPlayerItem *)beforeItem;
- (void)controlClearQueue;
- (void)controlToggleRate;
- (void)_dispatch:(dispatch_block_t)block;

- (void)controlOrder;
- (void)controlRepeat;
- (void)controlSetOrderType:(TGMusicPlayerOrderType)orderType;
- (void)controlSetRepeatType:(TGMusicPlayerRepeatType)repeatType;
- (void)controlMoveItem:(TGMusicPlayerItem *)item beforeItem:(TGMusicPlayerItem *)beforeItem;

+ (bool)isHeadsetPluggedIn;
+ (BOOL)pluginControlForTrack:(NSString *)track action:(NSString *)action position:(double)position;

@end

FOUNDATION_EXPORT NSString *TGMusicPlayerCurrentLocalAudioPath(TGMusicPlayerStatus *status);
