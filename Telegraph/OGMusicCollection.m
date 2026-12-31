#import "OGMusicCollection.h"
#import "OGRuTracker.h"
#import "OGTorrentAlbum.h"
#import "TGMusicPlayer.h"
#import "TGMusicPlayerItemSignals.h"
#import "TGTelegraph.h"
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

NSString *const OGMusicCollectionChanged = @"OGMusicCollectionChanged";
NSString *const OGMusicTrackArtworkLoaded = @"OGMusicTrackArtworkLoaded";

static const NSUInteger OGMusicCollectionHistoryLimit = 100;
static const NSUInteger OGMusicCollectionRecentReleaseLimit = 16;
static const NSTimeInterval OGMusicCollectionListenedSeconds = 10.0;

static NSString *OGMusicCollectionHash(NSData *hash)
{
    const uint8_t *bytes = hash.bytes;
    NSMutableString *text = [NSMutableString stringWithCapacity:hash.length * 2];
    for (NSUInteger i = 0; i < hash.length; i++) [text appendFormat:@"%02x", bytes[i]];
    return text;
}

static NSString *OGMusicCollectionReleaseKey(OGRuTrackerTopic *topic)
{
    return topic.releaseKey;
}

static NSString *OGMusicCollectionFileKey(NSString *hash, NSUInteger file)
{
    return [NSString stringWithFormat:@"%@:%lu", hash, (unsigned long)file];
}

static NSString *OGMusicCollectionDocumentKey(int64_t documentId)
{
    return [NSString stringWithFormat:@"document:%lld", documentId];
}

static NSString *OGMusicCollectionPath(void)
{
    return [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"OnegramMusicCollection.plist"];
}

@interface OGMusicCollection ()
{
    NSMutableDictionary *_topics;
    NSMutableDictionary *_files;
    NSMutableArray *_history;
    NSMutableArray *_likes;
    NSMutableSet *_likedKeys;
    NSMutableArray *_likedReleases;
    dispatch_queue_t _writer;
    id<SDisposable> _status;
    TGMusicPlayerStatus *_playingStatus;
    NSString *_playingThumbnailKey;
    UIImage *_playingThumbnail;
    NSCache *_thumbnails;
    SMulticastSignalManager *_thumbnailRequests;
    SQueue *_thumbnailQueue;
    NSString *_listeningKey;
    bool _listeningRecorded;
}
+ (OGMusicCollection *)shared;
- (OGRuTrackerTopic *)topicOfRelease:(NSString *)release;
@end

@interface OGMusicCollectionTrack ()
{
    OGRuTrackerTopic *_origin;
    TGMusicPlayerItem *_chatItem;
}
@property (nonatomic, strong) NSDictionary *chatDocument;
@property (nonatomic, strong) OGRuTrackerTrack *track;
@property (nonatomic, strong) NSString *key;
@property (nonatomic, strong) NSString *releaseKey;
- (instancetype)initWithTopic:(OGRuTrackerTopic *)topic track:(OGRuTrackerTrack *)track;
- (instancetype)initWithChatDocument:(NSDictionary *)document;
@end

@implementation OGMusicCollectionTrack

- (instancetype)initWithTopic:(OGRuTrackerTopic *)topic track:(OGRuTrackerTrack *)track
{
    self = [super init];
    if (self) {
        _origin = topic;
        _track = track;
        _releaseKey = OGMusicCollectionReleaseKey(topic);
        _key = OGMusicCollectionFileKey(OGMusicCollectionHash(topic.infoHash), track.file);
    }
    return self;
}

- (instancetype)initWithChatDocument:(NSDictionary *)document
{
    self = [super init];
    if (self) {
        _chatDocument = document;
        _key = OGMusicCollectionDocumentKey([document[@"id"] longLongValue]);
    }
    return self;
}

- (bool)fromChat
{
    return _chatDocument != nil;
}

- (TGMusicPlayerItem *)chatItem
{
    if (!_chatItem && _chatDocument) _chatItem = [[OGMusicChatTrack trackWithDocument:_chatDocument] itemWithKey:@([_chatDocument[@"message"] intValue])];
    return _chatItem;
}

- (OGRuTrackerTopic *)topic
{
    OGRuTrackerTopic *known = [[OGMusicCollection shared] topicOfRelease:_releaseKey];
    return [known.infoHash isEqual:_origin.infoHash] ? known : _origin;
}

@end

@implementation OGMusicCollection

+ (void)observePlayback
{
    [self shared];
}

+ (OGMusicCollection *)shared
{
    static OGMusicCollection *collection;
    if (!collection) {
        collection = [[OGMusicCollection alloc] init];
        [collection observePlayer];
    }
    return collection;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        _thumbnails = [[NSCache alloc] init];
        _thumbnails.countLimit = 100;
        _thumbnails.totalCostLimit = 8 * 1024 * 1024;
        _thumbnailRequests = [[SMulticastSignalManager alloc] init];
        _thumbnailQueue = [[SQueue alloc] init];
        _topics = [NSMutableDictionary dictionary];
        _files = [NSMutableDictionary dictionary];
        _history = [NSMutableArray array];
        _likes = [NSMutableArray array];
        _likedKeys = [NSMutableSet set];
        _likedReleases = [NSMutableArray array];
        _writer = dispatch_queue_create("org.onegram.music.collection", DISPATCH_QUEUE_SERIAL);
        [self load];
    }
    return self;
}

- (void)observePlayer
{
    __weak OGMusicCollection *weakSelf = self;
    _status = [[TGTelegraphInstance.musicPlayer playingStatus] startWithNext:^(TGMusicPlayerStatus *status) {
        [weakSelf playerChanged:status];
    }];
}

- (OGRuTrackerTopic *)topicOfRelease:(NSString *)release
{
    return release ? _topics[release] : nil;
}

- (void)registerTopic:(OGRuTrackerTopic *)topic
{
    NSString *release = OGMusicCollectionReleaseKey(topic);
    OGRuTrackerTopic *known = _topics[release];
    if (known && known != topic) {
        if (!topic.thumbnail && known.thumbnail) topic.thumbnail = known.thumbnail;
        if (!topic.cover && known.cover) topic.cover = known.cover;
    }
    _topics[release] = topic;
    NSString *hash = OGMusicCollectionHash(topic.infoHash);
    for (OGRuTrackerTrack *track in topic.tracks) _files[OGMusicCollectionFileKey(hash, track.file)] = release;
}

- (OGMusicCollectionTrack *)remember:(OGMusicCollectionTrack *)track topic:(OGRuTrackerTopic *)topic
{
    if (!_topics[track.releaseKey]) _topics[track.releaseKey] = topic;
    _files[track.key] = track.releaseKey;
    return track;
}

- (NSArray *)tracksFromEntries:(id)entries releases:(NSDictionary *)releases
{
    NSMutableArray *tracks = [NSMutableArray array];
    if (![entries isKindOfClass:[NSArray class]]) return tracks;
    for (NSDictionary *entry in entries) {
        if (![entry isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *chat = entry[@"chat"];
        if ([chat isKindOfClass:[NSDictionary class]] && [chat[@"id"] isKindOfClass:[NSNumber class]] && [chat[@"document"] isKindOfClass:[NSData class]]) {
            [tracks addObject:[[OGMusicCollectionTrack alloc] initWithChatDocument:chat]];
            continue;
        }
        if (![entry[@"release"] isKindOfClass:[NSString class]]) continue;
        NSString *release = entry[@"release"];
        OGRuTrackerTopic *topic = _topics[release];
        if (!topic) {
            topic = [OGRuTrackerTopic topicWithDocument:releases[release]];
            if (!topic || ![OGMusicCollectionReleaseKey(topic) isEqualToString:release]) continue;
            [self registerTopic:topic];
        }
        OGRuTrackerTrack *track = [OGRuTrackerTrack trackWithDocument:entry[@"track"]];
        if (track) [tracks addObject:[self remember:[[OGMusicCollectionTrack alloc] initWithTopic:topic track:track] topic:topic]];
    }
    return tracks;
}

- (void)load
{
    NSDictionary *stored = [NSDictionary dictionaryWithContentsOfFile:OGMusicCollectionPath()];
    if (![stored isKindOfClass:[NSDictionary class]]) return;
    NSDictionary *releases = [stored[@"releases"] isKindOfClass:[NSDictionary class]] ? stored[@"releases"] : @{};
    NSMutableSet *listed = [NSMutableSet set];
    for (OGMusicCollectionTrack *track in [self tracksFromEntries:stored[@"history"] releases:releases]) {
        if ([listed containsObject:track.key]) continue;
        [listed addObject:track.key];
        [_history addObject:track];
    }
    for (OGMusicCollectionTrack *track in [self tracksFromEntries:stored[@"likes"] releases:releases]) {
        if ([_likedKeys containsObject:track.key]) continue;
        [_likedKeys addObject:track.key];
        [_likes addObject:track];
    }
    NSArray *albums = [stored[@"albums"] isKindOfClass:[NSArray class]] ? stored[@"albums"] : @[];
    for (NSString *release in albums) {
        if (![release isKindOfClass:[NSString class]] || [_likedReleases containsObject:release]) continue;
        if (!_topics[release]) {
            OGRuTrackerTopic *topic = [OGRuTrackerTopic topicWithDocument:releases[release]];
            if (!topic || ![OGMusicCollectionReleaseKey(topic) isEqualToString:release]) continue;
            [self registerTopic:topic];
        }
        [_likedReleases addObject:release];
    }
}

- (NSArray *)entriesOf:(NSArray *)tracks releases:(NSMutableDictionary *)releases
{
    NSMutableArray *entries = [NSMutableArray arrayWithCapacity:tracks.count];
    for (OGMusicCollectionTrack *track in tracks) {
        if (track.fromChat) {
            [entries addObject:@{@"chat": track.chatDocument}];
            continue;
        }
        OGRuTrackerTopic *topic = _topics[track.releaseKey];
        if (topic && !releases[track.releaseKey]) releases[track.releaseKey] = [topic document];
        [entries addObject:@{@"release": track.releaseKey, @"track": [track.track document]}];
    }
    return entries;
}

- (void)save
{
    NSMutableDictionary *releases = [NSMutableDictionary dictionary];
    for (NSString *release in _likedReleases) {
        OGRuTrackerTopic *topic = _topics[release];
        if (topic && !releases[release]) releases[release] = [topic document];
    }
    NSDictionary *stored = @{@"history": [self entriesOf:_history releases:releases], @"likes": [self entriesOf:_likes releases:releases], @"albums": [_likedReleases copy], @"releases": releases};
    dispatch_async(_writer, ^{
        NSString *path = OGMusicCollectionPath();
        NSError *error = nil;
        if (![[NSFileManager defaultManager] createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:&error])
            TGLog(@"OnegramMusic: cannot create %@: %@", path.stringByDeletingLastPathComponent, error);
        else if (![stored writeToFile:path atomically:YES])
            TGLog(@"OnegramMusic: cannot write %@", path);
    });
    [[NSNotificationCenter defaultCenter] postNotificationName:OGMusicCollectionChanged object:nil];
}

- (OGMusicCollectionTrack *)trackForItem:(TGMusicPlayerItem *)item
{
    NSString *key = [OGMusicCollection keyOfItem:item];
    OGRuTrackerTopic *topic = key ? _topics[_files[key] ?: @""] : nil;
    if (!topic) return nil;
    OGTorrentTrack *media = item.media;
    if (![OGMusicCollectionHash(topic.infoHash) isEqual:media.releaseHash]) topic = nil;
    OGRuTrackerTrack *track = [topic trackForFile:media.index];
    if (!track) {
        for (OGMusicCollectionTrack *entry in _history)
            if ([entry.key isEqual:key]) return entry;
        for (OGMusicCollectionTrack *entry in _likes)
            if ([entry.key isEqual:key]) return entry;
        if (!topic) return nil;
        NSMutableDictionary *document = [@{@"file": @(media.index), @"title": item.title.length ? item.title : media.title ?: @"", @"length": @(MAX((int64_t)0, media.length))} mutableCopy];
        NSString *performer = item.performer.length ? item.performer : media.performer;
        if (performer.length) document[@"performer"] = performer;
        track = [OGRuTrackerTrack trackWithDocument:document];
    }
    return track ? [[OGMusicCollectionTrack alloc] initWithTopic:topic track:track] : nil;
}

- (NSUInteger)indexOfKey:(NSString *)key in:(NSArray *)tracks
{
    return [tracks indexOfObjectPassingTest:^BOOL(OGMusicCollectionTrack *listed, __unused NSUInteger position, __unused BOOL *stop) {
        return [listed.key isEqualToString:key];
    }];
}

- (void)playerChanged:(TGMusicPlayerStatus *)status
{
    if (_playingStatus.item != status.item) {
        NSString *artKey = [OGMusicCollection thumbnailKeyForItem:status.item];
        if (!TGObjectCompare(artKey, _playingThumbnailKey)) {
            _playingThumbnailKey = artKey;
            _playingThumbnail = artKey ? [_thumbnails objectForKey:artKey] : nil;
        }
    }
    _playingStatus = status;
    bool fromChat = [OGMusicChatTrack keepsItem:status.item] && !TGPeerIdIsSecretChat(status.item.conversationId);
    NSString *key = fromChat || [status.item.media isKindOfClass:[OGTorrentTrack class]] ? _playingThumbnailKey : nil;
    if (!key || ![key isEqualToString:_listeningKey]) {
        _listeningKey = key;
        _listeningRecorded = false;
    }
    if (!key || _listeningRecorded || status.paused) return;
    NSTimeInterval threshold = status.duration > 0 ? MIN(OGMusicCollectionListenedSeconds, status.duration / 2) : OGMusicCollectionListenedSeconds;
    if (status.offset * status.duration < threshold) return;
    OGMusicCollectionTrack *track = fromChat ? [[OGMusicCollectionTrack alloc] initWithChatDocument:[OGMusicChatTrack documentOfItem:status.item]] : [self trackForItem:status.item];
    if (!track) return;
    _listeningRecorded = true;
    NSUInteger index = [self indexOfKey:track.key in:_history];
    if (index != NSNotFound) [_history removeObjectAtIndex:index];
    [_history insertObject:track atIndex:0];
    if (_history.count > OGMusicCollectionHistoryLimit) [_history removeObjectsInRange:NSMakeRange(OGMusicCollectionHistoryLimit, _history.count - OGMusicCollectionHistoryLimit)];
    [self save];
}

+ (void)noteTrack:(OGRuTrackerTrack *)track ofRelease:(OGRuTrackerTopic *)topic
{
    dispatch_async(dispatch_get_main_queue(), ^{
        OGMusicCollectionTrack *entry = [self trackOfTopic:topic track:track];
        if (entry) [[self shared] remember:entry topic:topic];
    });
}

+ (void)noteRelease:(OGRuTrackerTopic *)topic
{
    if (!topic.infoHash.length) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [[self shared] registerTopic:topic];
    });
}

+ (NSArray *)recentReleases
{
    OGMusicCollection *collection = [self shared];
    NSMutableArray *releases = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (OGMusicCollectionTrack *track in collection->_history) {
        if (track.fromChat || [seen containsObject:track.releaseKey]) continue;
        [seen addObject:track.releaseKey];
        [releases addObject:track.topic];
        if (releases.count == OGMusicCollectionRecentReleaseLimit) break;
    }
    return releases;
}

+ (NSArray *)recentTracks
{
    return [[self shared]->_history copy];
}

+ (NSArray *)likedTracks
{
    return [[self shared]->_likes copy];
}

+ (NSArray *)likedReleases
{
    OGMusicCollection *collection = [self shared];
    NSMutableArray *topics = [NSMutableArray arrayWithCapacity:collection->_likedReleases.count];
    for (NSString *release in collection->_likedReleases) {
        OGRuTrackerTopic *topic = collection->_topics[release];
        if (topic) [topics addObject:topic];
    }
    return topics;
}

+ (bool)isReleaseLiked:(OGRuTrackerTopic *)topic
{
    return topic.infoHash.length && [[self shared]->_likedReleases containsObject:OGMusicCollectionReleaseKey(topic)];
}

+ (void)setLiked:(bool)liked release:(OGRuTrackerTopic *)topic
{
    if (!topic.infoHash.length) return;
    OGMusicCollection *collection = [self shared];
    NSString *release = OGMusicCollectionReleaseKey(topic);
    if (liked == [collection->_likedReleases containsObject:release]) return;
    if (liked) {
        [collection registerTopic:topic];
        [collection->_likedReleases insertObject:release atIndex:0];
    } else [collection->_likedReleases removeObject:release];
    [collection save];
}

+ (TGMusicPlayerStatus *)playingStatus
{
    return [self shared]->_playingStatus;
}

+ (NSString *)thumbnailKeyForItem:(TGMusicPlayerItem *)item
{
    if (!item || item.isVoice) return nil;
    if ([item.media isKindOfClass:[OGTorrentTrack class]]) return [self keyOfItem:item];
    if ([item.media isKindOfClass:[TGDocumentMediaAttachment class]]) {
        TGDocumentMediaAttachment *document = item.media;
        if (document.documentId) return OGMusicCollectionDocumentKey(document.documentId);
        if (document.localDocumentId) return [NSString stringWithFormat:@"local:%lld", document.localDocumentId];
    }
    return item.key ? [NSString stringWithFormat:@"message:%lld:%lld:%@", TGTelegraphInstance.clientUserId, item.conversationId, item.key] : nil;
}

+ (UIImage *)cachedThumbnailForKey:(NSString *)key
{
    if (!key) return nil;
    OGMusicCollection *collection = [self shared];
    if ([collection->_playingThumbnailKey isEqual:key] && collection->_playingThumbnail)
        return collection->_playingThumbnail;
    return [collection->_thumbnails objectForKey:key];
}

+ (SSignal *)thumbnailForItem:(TGMusicPlayerItem *)item
{
    SSignal *art = [SSignal defer:^SSignal *{
        return [TGMusicPlayerItemSignals albumArtForItem:item thumbnail:true];
    }];
    return [self thumbnailForKey:[self thumbnailKeyForItem:item] source:art];
}

+ (void)reloadThumbnailForItem:(TGMusicPlayerItem *)item
{
    NSString *key = [self thumbnailKeyForItem:item];
    if (![self cachedThumbnailForKey:key]) return;
    OGMusicCollection *collection = [self shared];
    [collection->_thumbnails removeObjectForKey:key];
    if ([collection->_playingThumbnailKey isEqual:key]) collection->_playingThumbnail = nil;
    [[self thumbnailForItem:item] startWithNext:nil];
}

+ (SSignal *)thumbnailForKey:(NSString *)key source:(SSignal *)source
{
    if (!key || !source) return [SSignal fail:nil];
    UIImage *cached = [self cachedThumbnailForKey:key];
    if (cached) return [SSignal single:cached];
    OGMusicCollection *collection = [self shared];
    return [collection->_thumbnailRequests multicastedSignalForKey:key producer:^SSignal *{
        SSignal *images = [[[[source startOn:[SQueue concurrentDefaultQueue]] take:1] deliverOn:collection->_thumbnailQueue] map:^id(UIImage *image) {
            if (MAX(image.size.width, image.size.height) * image.scale <= 160) return image;
            return TGScaleImageToPixelSize(image, CGSizeMake(160, 160));
        }];
        return [[images deliverOn:[SQueue mainQueue]] onNext:^(UIImage *image) {
            if (!image) return;
            NSUInteger cost = image.CGImage ? CGImageGetBytesPerRow(image.CGImage) * CGImageGetHeight(image.CGImage) : 160 * 160 * 4;
            [collection->_thumbnails setObject:image forKey:key cost:cost];
            if ([collection->_playingThumbnailKey isEqual:key]) collection->_playingThumbnail = image;
            [[NSNotificationCenter defaultCenter] postNotificationName:OGMusicTrackArtworkLoaded object:key userInfo:@{@"image": image}];
        }];
    }];
}

+ (NSString *)keyOfItem:(TGMusicPlayerItem *)item
{
    if (![item.media isKindOfClass:[OGTorrentTrack class]]) return nil;
    OGTorrentTrack *media = item.media;
    return media.releaseHash.length ? OGMusicCollectionFileKey(media.releaseHash, media.index) : nil;
}

+ (OGMusicCollectionTrack *)trackForItem:(TGMusicPlayerItem *)item
{
    return [[self shared] trackForItem:item];
}

+ (OGMusicCollectionTrack *)trackOfTopic:(OGRuTrackerTopic *)topic track:(OGRuTrackerTrack *)track
{
    if (!topic.infoHash.length || !track) return nil;
    return [[OGMusicCollectionTrack alloc] initWithTopic:topic track:track];
}

+ (bool)isLiked:(OGMusicCollectionTrack *)track
{
    return track.key && [[self shared]->_likedKeys containsObject:track.key];
}

+ (void)setLiked:(bool)liked track:(OGMusicCollectionTrack *)track
{
    OGMusicCollection *collection = [self shared];
    if (!track.key || liked == [collection->_likedKeys containsObject:track.key]) return;
    if (liked) {
        [collection->_likedKeys addObject:track.key];
        [collection->_likes insertObject:[collection remember:track topic:track.topic] atIndex:0];
    } else {
        [collection->_likedKeys removeObject:track.key];
        NSUInteger index = [collection indexOfKey:track.key in:collection->_likes];
        if (index != NSNotFound) [collection->_likes removeObjectAtIndex:index];
    }
    [collection save];
}

+ (void)forgetRecentTrack:(OGMusicCollectionTrack *)track
{
    OGMusicCollection *collection = [self shared];
    NSUInteger index = [collection indexOfKey:track.key in:collection->_history];
    if (index == NSNotFound) return;
    [collection->_history removeObjectAtIndex:index];
    [collection save];
}

@end
