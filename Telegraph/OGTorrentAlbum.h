#import "OGMediaFetchSession.h"

extern NSString *const OGTorrentAlbumSavesChanged;

@class TGDocumentMediaAttachment;
@class TGMusicPlayerItem;

@interface OGMusicRequest : NSObject
@property (atomic) bool cancelled;
@property (nonatomic, readonly) NSInteger status;
@end

@interface OGMusicConnection : NSObject
- (NSData *)fetch:(NSURL *)url limit:(NSUInteger)limit request:(OGMusicRequest *)request;
@end

typedef NSData *(^OGTorrentPeerLookup)(OGMusicRequest *request);

@interface OGTorrentTrack : NSObject
@property (nonatomic, readonly) NSUInteger index;
@property (nonatomic, readonly) NSString *path;
@property (nonatomic, readonly) NSString *key;
@property (nonatomic, readonly) NSString *releaseHash;
@property (nonatomic) NSInteger releaseIdentifier;
@property (nonatomic, readonly) NSString *title;
@property (nonatomic, readonly) NSString *performer;
@property (nonatomic, readonly) NSString *mime;
@property (nonatomic, readonly) UIImage *cover;
@property (nonatomic, readonly) int64_t length;
@property (nonatomic, readonly) bool saved;
@property (atomic, copy) NSString *quality;
@property (nonatomic, copy) NSString *editionKey;
@property (nonatomic, readonly) NSString *albumTitle;
@property (nonatomic, readonly) NSString *formatLabel;
- (SSignal *)probeForDuration:(NSTimeInterval)duration;
- (OGMediaFetchDescriptor *)descriptor;
- (SSignal *)artwork;
- (void)adoptCover:(UIImage *)cover;
- (SSignal *)download;
- (SSignal *)downloadWithPriority:(OGMediaFetchPriority)priority;
- (NSNumber *)saveProgress;
- (SSignal *)save;
- (void)cancelSave;
- (NSDate *)savedDate;
- (void)removeSaved;
@end

@interface OGMusicChatTrack : NSObject
@property (nonatomic, readonly) TGDocumentMediaAttachment *document;
@property (nonatomic, readonly) int64_t peerId;
@property (nonatomic, readonly) int32_t messageId;
@property (nonatomic, readonly) NSString *title;
@property (nonatomic, readonly) NSString *performer;
@property (nonatomic, readonly) int32_t duration;
@property (nonatomic, readonly) NSDate *added;
+ (NSArray *)stored;
+ (bool)keepsItem:(TGMusicPlayerItem *)item;
+ (NSDictionary *)documentOfItem:(TGMusicPlayerItem *)item;
+ (instancetype)trackWithDocument:(NSDictionary *)stored;
+ (void)recordItem:(TGMusicPlayerItem *)item;
+ (void)recordItems:(NSArray *)items;
+ (void)forget:(OGMusicChatTrack *)track;
- (TGMusicPlayerItem *)itemWithKey:(NSNumber *)key;
@end

@interface OGTorrentAlbum : NSObject
@property (nonatomic, readonly) NSArray *tracks;
@property (nonatomic, readonly) NSString *title;
@property (nonatomic, readonly) UIImage *cover;
+ (NSArray *)downloads;
+ (NSArray *)downloadsMatching:(bool (^)(NSString *title, NSString *artist))matches;
+ (bool)savesPlayedTracks;
+ (void)setSavesPlayedTracks:(bool)saves;
+ (UIImage *)storedCoverForHash:(NSData *)hash file:(NSUInteger)file;
+ (NSIndexSet *)savedFilesOfHash:(NSData *)hash;
+ (NSString *)cacheDirectoryForHash:(NSData *)hash;
- (instancetype)initWithInfo:(NSData *)info hash:(NSData *)hash title:(NSString *)title cover:(UIImage *)cover connection:(OGMusicConnection *)connection peers:(OGTorrentPeerLookup)peers;
- (OGTorrentTrack *)trackAtIndex:(NSUInteger)index;
- (void)nameTrackAtIndex:(NSUInteger)index title:(NSString *)title performer:(NSString *)performer;
- (void)setArtwork:(SSignal *)artwork ofTrackAtIndex:(NSUInteger)index;
- (void)keepTracksInOrder:(NSArray *)indexes;
- (NSNumber *)saveProgress;
- (void)save;
- (void)cancelSave;
@end
