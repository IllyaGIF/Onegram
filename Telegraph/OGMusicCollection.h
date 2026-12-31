#import <Foundation/Foundation.h>

@class OGRuTrackerTopic;
@class OGRuTrackerTrack;
@class TGMusicPlayerItem;
@class TGMusicPlayerStatus;
@class UIImage;
@class SSignal;

extern NSString *const OGMusicCollectionChanged;
extern NSString *const OGMusicTrackArtworkLoaded;

@interface OGMusicCollectionTrack : NSObject
@property (nonatomic, readonly) OGRuTrackerTopic *topic;
@property (nonatomic, readonly) OGRuTrackerTrack *track;
@property (nonatomic, readonly) NSString *key;
@property (nonatomic, readonly) bool fromChat;
@property (nonatomic, readonly) TGMusicPlayerItem *chatItem;
@end

@interface OGMusicCollection : NSObject
+ (void)observePlayback;
+ (void)noteTrack:(OGRuTrackerTrack *)track ofRelease:(OGRuTrackerTopic *)topic;
+ (void)noteRelease:(OGRuTrackerTopic *)topic;
+ (NSArray *)recentReleases;
+ (NSArray *)recentTracks;
+ (NSArray *)likedTracks;
+ (NSArray *)likedReleases;
+ (bool)isReleaseLiked:(OGRuTrackerTopic *)topic;
+ (void)setLiked:(bool)liked release:(OGRuTrackerTopic *)topic;
+ (TGMusicPlayerStatus *)playingStatus;
+ (NSString *)thumbnailKeyForItem:(TGMusicPlayerItem *)item;
+ (UIImage *)cachedThumbnailForKey:(NSString *)key;
+ (SSignal *)thumbnailForItem:(TGMusicPlayerItem *)item;
+ (void)reloadThumbnailForItem:(TGMusicPlayerItem *)item;
+ (SSignal *)thumbnailForKey:(NSString *)key source:(SSignal *)source;
+ (NSString *)keyOfItem:(TGMusicPlayerItem *)item;
+ (OGMusicCollectionTrack *)trackForItem:(TGMusicPlayerItem *)item;
+ (OGMusicCollectionTrack *)trackOfTopic:(OGRuTrackerTopic *)topic track:(OGRuTrackerTrack *)track;
+ (bool)isLiked:(OGMusicCollectionTrack *)track;
+ (void)setLiked:(bool)liked track:(OGMusicCollectionTrack *)track;
+ (void)forgetRecentTrack:(OGMusicCollectionTrack *)track;
@end
