#import "OGTorrentAlbum.h"

@interface OGRuTrackerTrack : NSObject
@property (nonatomic, readonly) NSUInteger file;
@property (nonatomic, readonly) NSString *title;
@property (nonatomic, readonly) NSString *performer;
@property (nonatomic, readonly) NSString *album;
@property (nonatomic, readonly) int64_t length;
@property (nonatomic, readonly) NSInteger catalogAlbum;
@property (nonatomic, strong) UIImage *thumbnail;
+ (instancetype)trackWithDocument:(id)document;
- (NSDictionary *)document;
@end

@interface OGRuTrackerTopic : NSObject
@property (nonatomic, readonly) NSInteger identifier;
@property (nonatomic, readonly) NSInteger catalog;
@property (nonatomic, readonly) NSArray *edition;
@property (nonatomic, readonly) NSString *releaseKey;
@property (nonatomic, readonly) NSData *infoHash;
@property (nonatomic, readonly) NSString *title;
@property (nonatomic, readonly) NSString *artist;
@property (nonatomic, readonly) NSString *album;
@property (nonatomic, readonly) NSString *year;
@property (nonatomic, readonly) bool collection;
@property (nonatomic, readonly) NSString *formats;
@property (nonatomic, readonly) NSString *quality;
@property (nonatomic, readonly) NSString *source;
@property (nonatomic, readonly) int64_t size;
@property (nonatomic, readonly) NSInteger seeds;
@property (nonatomic, readonly) NSInteger peers;
@property (nonatomic, readonly) NSInteger trackCount;
@property (nonatomic, readonly) bool hasCover;
@property (nonatomic, readonly) NSArray *tracks;
@property (nonatomic, strong) UIImage *cover;
@property (nonatomic, strong) UIImage *thumbnail;
+ (instancetype)topicWithDocument:(id)document;
- (NSDictionary *)document;
- (OGRuTrackerTrack *)trackForFile:(NSUInteger)file;
- (void)applyDetails:(OGRuTrackerTopic *)details;
@end

@interface OGRuTrackerArtist : NSObject
@property (nonatomic, readonly) NSInteger identifier;
@property (nonatomic, readonly) NSString *name;
@property (nonatomic, readonly) NSInteger fans;
@property (nonatomic, strong) UIImage *picture;
@end

@interface OGRuTrackerHit : NSObject
@property (nonatomic, readonly) OGRuTrackerTopic *topic;
@property (nonatomic, readonly) OGRuTrackerTrack *track;
@property (nonatomic, readonly) OGTorrentTrack *localTrack;
@property (nonatomic, readonly) NSString *formatLabel;
@property (nonatomic, readonly) NSString *sourceKey;
@property (nonatomic, readonly) bool lossless;
+ (instancetype)hitWithTrack:(OGTorrentTrack *)track;
- (NSArray *)playbackTracksInAlbum:(OGTorrentAlbum *)album;
@end

@interface OGRuTrackerResults : NSObject
@property (nonatomic, readonly) NSArray *artists;
@property (nonatomic, readonly) NSArray *topics;
@property (nonatomic, readonly) NSArray *hits;
@property (nonatomic, readonly) NSArray *sources;
@property (nonatomic, readonly) bool resolving;
@end

@interface OGRuTracker : NSObject
- (SSignal *)versionsForAlbum:(NSString *)album artist:(NSString *)artist;
- (SSignal *)versionsForTrack:(OGTorrentTrack *)track artist:(NSString *)artist;
- (SSignal *)loadVersion:(OGRuTrackerHit *)hit;
- (SSignal *)search:(NSString *)query;
- (SSignal *)artist:(OGRuTrackerArtist *)artist;
- (SSignal *)details:(OGRuTrackerTopic *)topic;
- (SSignal *)picture:(OGRuTrackerArtist *)artist side:(CGFloat)side;
- (SSignal *)cover:(OGRuTrackerTopic *)topic track:(OGRuTrackerTrack *)track side:(CGFloat)side;
- (SSignal *)cover:(OGRuTrackerTopic *)topic side:(CGFloat)side;
- (SSignal *)coverForRelease:(NSInteger)identifier file:(NSUInteger)file side:(CGFloat)side;
- (SSignal *)cover:(OGRuTrackerTopic *)topic file:(NSUInteger)file side:(CGFloat)side;
- (SSignal *)album:(OGRuTrackerTopic *)topic;
- (SSignal *)tracksOfPerformer:(NSString *)performer excludingTitles:(NSArray *)titles limit:(NSUInteger)limit;
@end
