#import "OGRuTracker.h"
#import "OGMusicCollection.h"
#import "../OnegramCore/OGCoreHTTPSFetch.h"
#import "../OnegramCore/OGCoreJSON.h"
#import "../OnegramCore/OGSignature.h"
#import "../OnegramPlatform/OGPlatformGraphics.h"
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import <strings.h>

static const char *const OGMusicCatalogHost = "46.175.148.17";
static const uint16_t OGMusicCatalogPort = 8091;
static const uint8_t OGMusicCatalogKey[OGSignatureKeyLength] = {
    0x15, 0x76, 0x8f, 0x59, 0x59, 0x5e, 0x75, 0xc5, 0x40, 0x21, 0xe6, 0x98, 0xe9, 0x91, 0x47, 0x2d,
    0xf9, 0x97, 0x54, 0x2f, 0x03, 0xb3, 0x60, 0xb2, 0x56, 0xd2, 0x50, 0xc5, 0x09, 0xe5, 0xbd, 0x0d
};
static const char OGMusicCatalogContext[] = "onegram-music-response\n";
static const int OGMusicCatalogIdleTimeoutSeconds = 60;
static const NSUInteger OGMusicCatalogDocumentLimit = 2 * 1024 * 1024;
static const NSUInteger OGMusicCatalogInfoLimit = 8 * 1024 * 1024;
static const NSUInteger OGMusicCatalogCoverLimit = 1024 * 1024;
static const NSUInteger OGMusicCatalogQueryLimit = 200;
static const CGFloat OGMusicCatalogArtworkSide = 640;
static const NSUInteger OGMusicPerformerReleaseLimit = 3;

static NSString *OGMusicEscape(NSString *value)
{
    return (__bridge_transfer NSString *)CFURLCreateStringByAddingPercentEscapes(kCFAllocatorDefault, (__bridge CFStringRef)value, NULL,
        CFSTR("!*'();:@&=+$,/?%#[]\"<>\\^`{|}~ "), kCFStringEncodingUTF8);
}

static NSString *OGMusicMatchingKey(NSString *text)
{
    NSString *folded = [text.decomposedStringWithCompatibilityMapping lowercaseString];
    NSMutableString *key = [NSMutableString stringWithCapacity:folded.length];
    NSCharacterSet *alphanumerics = [NSCharacterSet alphanumericCharacterSet];
    for (NSUInteger i = 0; i < folded.length; i++) {
        unichar character = [folded characterAtIndex:i];
        if ([alphanumerics characterIsMember:character]) [key appendFormat:@"%C", character];
    }
    return key;
}

static NSString *OGMusicPrimaryArtist(NSString *performer)
{
    NSUInteger end = performer.length;
    for (NSString *separator in @[@" feat. ", @" feat ", @" ft. ", @" ft ", @" featuring ", @"; ", @" vs. ", @" vs "]) {
        NSRange range = [performer rangeOfString:separator options:NSCaseInsensitiveSearch];
        if (range.location != NSNotFound && range.location > 0 && range.location < end) end = range.location;
    }
    return [[performer substringToIndex:end] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}
static NSString *OGMusicArtistKey(NSString *performer)
{
    NSString *key = OGMusicMatchingKey(OGMusicPrimaryArtist(performer ?: @""));
    if ([@[@"va", @"various", @"variousartists", @"unknownartist", @"разныеисполнители", @"сборник"] containsObject:key])
        return @"";
    return key;
}

static NSString *OGMusicSongKey(NSString *title)
{
    NSString *name = title ?: @"";
    while (name.length) {
        NSRange opening = [name rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"(["] options:NSBackwardsSearch];
        if (opening.location == NSNotFound || opening.location == 0 || (![name hasSuffix:@")"] && ![name hasSuffix:@"]"])) break;
        NSString *suffix = OGMusicMatchingKey([name substringFromIndex:opening.location]);
        if (![suffix hasPrefix:@"feat"] && ![suffix hasPrefix:@"ft"] && ![suffix hasPrefix:@"remaster"] &&
            ![suffix hasSuffix:@"remastered"] && ![suffix hasSuffix:@"version"] && ![suffix hasSuffix:@"mix"] &&
            ![suffix hasSuffix:@"edit"] && ![suffix isEqualToString:@"live"]) break;
        name = [[name substringToIndex:opening.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
    return OGMusicMatchingKey(name);
}

static NSString *const OGMusicCatalogErrorDomain = @"OnegramMusic.Catalog";

static NSError *OGMusicFailure(NSString *key)
{
    return [NSError errorWithDomain:OGMusicCatalogErrorDomain code:1 userInfo:@{NSLocalizedDescriptionKey: TGLocalized(key)}];
}

@interface OGMusicCatalogResponse : NSObject
{
@public
    NSMutableData *_body;
    NSString *_signature;
    OGMusicRequest *_request;
}
@end

@implementation OGMusicCatalogResponse
@end

static int OGMusicCatalogCancelled(void *context)
{
    return ((__bridge OGMusicCatalogResponse *)context)->_request.cancelled;
}

static int OGMusicCatalogReceive(void *context, const uint8_t *bytes, size_t length, int64_t __unused expected)
{
    OGMusicCatalogResponse *response = (__bridge OGMusicCatalogResponse *)context;
    [response->_body appendBytes:bytes length:length];
    return response->_request.cancelled;
}

static void OGMusicCatalogHeader(void *context, const char *name, const char *value)
{
    if (strcasecmp(name, "X-Onegram-Signature") == 0)
        ((__bridge OGMusicCatalogResponse *)context)->_signature = [[NSString alloc] initWithUTF8String:value];
}

static bool OGMusicCatalogVerify(NSString *path, NSData *body, NSString *signature)
{
    NSData *raw = signature.length ? [[NSData alloc] initWithBase64EncodedString:signature options:0] : nil;
    if (raw.length != OGSignatureLength) return false;
    NSMutableData *message = [NSMutableData dataWithBytes:OGMusicCatalogContext length:strlen(OGMusicCatalogContext)];
    [message appendData:[path dataUsingEncoding:NSUTF8StringEncoding]];
    [message appendBytes:"\n" length:1];
    [message appendData:body];
    return OGSignatureVerify(OGMusicCatalogKey, message.bytes, message.length, raw.bytes);
}

static id OGMusicCatalogLoad(NSString *path, NSUInteger limit, OGMusicRequest *request)
{
    OGMusicCatalogResponse *response = [[OGMusicCatalogResponse alloc] init];
    response->_body = [NSMutableData data];
    response->_request = request;
    const char *headers[] = {"User-Agent: Onegram/1.0", NULL};
    OGCoreFetchRequest fetch = {0};
    fetch.host = OGMusicCatalogHost;
    fetch.port = OGMusicCatalogPort;
    fetch.path = path.UTF8String;
    fetch.headers = headers;
    fetch.cleartext = 1;
    fetch.receivesEveryBody = 1;
    fetch.maximumBodyLength = limit;
    fetch.idleTimeoutSeconds = OGMusicCatalogIdleTimeoutSeconds;
    fetch.isCancelled = OGMusicCatalogCancelled;
    fetch.receiveBody = OGMusicCatalogReceive;
    fetch.receiveHeader = OGMusicCatalogHeader;
    fetch.context = (__bridge void *)response;
    OGCoreFetchHead head = {0};
    OGCoreFetchStatus status = OGCoreHTTPSFetch(&fetch, &head);
    if (request.cancelled) return nil;
    if (status != OGCoreFetchStatusOK) {
        TGLog(@"MUSIC catalog.failed %@ status=%d", path, (int)status);
        return OGMusicFailure(@"OnegramMusic.NetworkError");
    }
    if (!OGMusicCatalogVerify(path, response->_body, response->_signature)) {
        TGLog(@"MUSIC catalog.signature_rejected %@ http=%d", path, head.statusCode);
        return OGMusicFailure(@"OnegramMusic.CatalogError");
    }
    if (head.statusCode == 404) return OGMusicFailure(@"OnegramMusic.Unavailable");
    if (head.statusCode == 429 || head.statusCode == 503) return OGMusicFailure(@"OnegramMusic.Busy");
    if (head.statusCode != 200) return OGMusicFailure(@"OnegramMusic.CatalogError");
    return response->_body;
}

static NSNumber *OGMusicNumber(id value)
{
    return [value isKindOfClass:[NSNumber class]] && CFGetTypeID((__bridge CFTypeRef)value) != CFBooleanGetTypeID() ? value : nil;
}

static NSString *OGMusicText(id value)
{
    return [value isKindOfClass:[NSString class]] && [value length] ? value : nil;
}

static NSData *OGMusicHash(id value)
{
    NSString *text = OGMusicText(value);
    if (text.length != 40) return nil;
    NSMutableData *hash = [NSMutableData dataWithLength:20];
    uint8_t *bytes = hash.mutableBytes;
    for (NSUInteger i = 0; i < 40; i++) {
        unichar c = [text characterAtIndex:i];
        int digit = c >= '0' && c <= '9' ? c - '0' : c >= 'a' && c <= 'f' ? c - 'a' + 10 : -1;
        if (digit < 0) return nil;
        bytes[i / 2] = (uint8_t)(bytes[i / 2] << 4 | digit);
    }
    return hash;
}

@interface OGRuTrackerTrack ()
@property (nonatomic) NSUInteger file;
@property (nonatomic, strong) NSString *title;
@property (nonatomic, strong) NSString *performer;
@property (nonatomic, strong) NSString *album;
@property (nonatomic) int64_t length;
@property (nonatomic) NSInteger catalogAlbum;
@end

@implementation OGRuTrackerTrack

+ (instancetype)trackWithDocument:(id)document
{
    if (![document isKindOfClass:[NSDictionary class]]) return nil;
    NSNumber *file = OGMusicNumber(document[@"file"]);
    NSNumber *length = OGMusicNumber(document[@"length"]);
    NSString *title = OGMusicText(document[@"title"]);
    if (!file || file.longLongValue < 0 || !length || length.longLongValue < 0 || !title) return nil;
    OGRuTrackerTrack *track = [[OGRuTrackerTrack alloc] init];
    track.file = file.unsignedIntegerValue;
    track.title = title;
    track.performer = OGMusicText(document[@"performer"]);
    track.album = OGMusicText(document[@"album"]);
    track.length = length.longLongValue;
    track.catalogAlbum = MAX(0, OGMusicNumber(document[@"catalog_album"]).integerValue);
    return track;
}

- (NSDictionary *)document
{
    NSMutableDictionary *document = [@{@"file": @(_file), @"title": _title, @"length": @(_length)} mutableCopy];
    if (_performer) document[@"performer"] = _performer;
    if (_album) document[@"album"] = _album;
    if (_catalogAlbum) document[@"catalog_album"] = @(_catalogAlbum);
    return document;
}

@end

@interface OGRuTrackerTopic ()
@property (nonatomic) NSInteger identifier;
@property (nonatomic) NSInteger catalog;
@property (nonatomic, strong) NSData *infoHash;
@property (nonatomic, copy) NSString *hashText;
@property (nonatomic, strong) NSString *title;
@property (nonatomic, strong) NSString *artist;
@property (nonatomic, strong) NSString *album;
@property (nonatomic, strong) NSString *year;
@property (nonatomic) bool collection;
@property (nonatomic, strong) NSString *formats;
@property (nonatomic, strong) NSString *quality;
@property (nonatomic, strong) NSString *source;
@property (nonatomic) int64_t size;
@property (nonatomic) NSInteger seeds;
@property (nonatomic) NSInteger peers;
@property (nonatomic) NSInteger trackCount;
@property (nonatomic) bool hasCover;
@property (nonatomic, strong) NSArray *tracks;
@end

@implementation OGRuTrackerTopic

+ (instancetype)topicWithDocument:(id)document
{
    if (![document isKindOfClass:[NSDictionary class]]) return nil;
    NSNumber *identifier = OGMusicNumber(document[@"id"]);
    NSData *hash = OGMusicHash(document[@"hash"]);
    NSString *title = OGMusicText(document[@"title"]);
    NSNumber *size = OGMusicNumber(document[@"size"]);
    NSNumber *seeds = OGMusicNumber(document[@"seeders"]);
    NSNumber *peers = OGMusicNumber(document[@"leechers"]);
    NSNumber *count = OGMusicNumber(document[@"count"]);
    if (identifier.longLongValue <= 0 || !hash || !title || !size || !seeds || !peers || !count || ![document[@"cover"] isKindOfClass:[NSNumber class]] ||
        CFGetTypeID((__bridge CFTypeRef)document[@"cover"]) != CFBooleanGetTypeID())
        return nil;
    OGRuTrackerTopic *topic = [[OGRuTrackerTopic alloc] init];
    topic.identifier = identifier.integerValue;
    topic.catalog = MAX(0, OGMusicNumber(document[@"catalog"]).integerValue);
    if (document[@"edition"]) {
        NSArray *files = document[@"edition"];
        if (![files isKindOfClass:[NSArray class]] || !files.count || files.count != count.unsignedIntegerValue) return nil;
        for (id file in files)
            if (!OGMusicNumber(file) || [file longLongValue] < 0) return nil;
        topic->_edition = [files copy];
    }
    topic.infoHash = hash;
    topic.hashText = document[@"hash"];
    topic.title = title;
    topic.artist = OGMusicText(document[@"artist"]);
    topic.album = OGMusicText(document[@"album"]);
    topic.year = OGMusicText(document[@"year"]);
    topic.collection = [document[@"collection"] isKindOfClass:[NSNumber class]] && [document[@"collection"] boolValue];
    topic.formats = [document[@"formats"] isKindOfClass:[NSString class]] ? document[@"formats"] : @"";
    topic.quality = OGMusicText(document[@"quality"]);
    topic.source = OGMusicText(document[@"source"]);
    topic.size = size.longLongValue;
    topic.seeds = seeds.integerValue;
    topic.peers = peers.integerValue;
    topic.trackCount = count.integerValue;
    topic.hasCover = [document[@"cover"] boolValue];
    id tracks = document[@"tracks"];
    if ([tracks isKindOfClass:[NSArray class]]) {
        NSMutableArray *items = [NSMutableArray array];
        for (id item in tracks) {
            OGRuTrackerTrack *track = [OGRuTrackerTrack trackWithDocument:item];
            if (!track) return nil;
            [items addObject:track];
        }
        topic.tracks = items;
    }
    return topic;
}

- (NSDictionary *)document
{
    NSMutableDictionary *document = [@{@"id": @(_identifier), @"hash": _hashText, @"title": _title, @"collection": @(_collection), @"formats": _formats ?: @"",
        @"size": @(_size), @"seeders": @(_seeds), @"leechers": @(_peers), @"count": @(_trackCount), @"cover": @(_hasCover)} mutableCopy];
    if (_edition) document[@"edition"] = _edition;
    if (_catalog) document[@"catalog"] = @(_catalog);
    if (_artist) document[@"artist"] = _artist;
    if (_album) document[@"album"] = _album;
    if (_year) document[@"year"] = _year;
    if (_quality) document[@"quality"] = _quality;
    if (_source) document[@"source"] = _source;
    return document;
}

- (NSString *)releaseKey
{
    if (_catalog) return [NSString stringWithFormat:@"catalog:%ld", (long)_catalog];
    return _edition.count ? [NSString stringWithFormat:@"%@:%@", _hashText, _edition.firstObject] : _hashText;
}

- (OGRuTrackerTrack *)trackForFile:(NSUInteger)file
{
    for (OGRuTrackerTrack *track in _tracks)
        if (track.file == file) return track;
    return nil;
}

- (void)applyDetails:(OGRuTrackerTopic *)details
{
    if (_edition.count) {
        NSSet *files = [NSSet setWithArray:_edition];
        NSMutableArray *tracks = [NSMutableArray array];
        for (OGRuTrackerTrack *track in details.tracks)
            if ([files containsObject:@(track.file)]) [tracks addObject:track];
        _tracks = tracks;
        _seeds = details.seeds;
        _peers = details.peers;
        return;
    }
    _identifier = details.identifier;
    _infoHash = details.infoHash;
    _hashText = details.hashText;
    _title = details.title;
    _artist = details.artist;
    _album = details.album;
    _year = details.year;
    _collection = details.collection;
    _formats = details.formats;
    _quality = details.quality;
    _source = details.source;
    _size = details.size;
    _seeds = details.seeds;
    _peers = details.peers;
    _trackCount = details.trackCount;
    _hasCover = details.hasCover;
    _tracks = details.tracks;
}

@end

@interface OGRuTrackerArtist ()
@property (nonatomic) NSInteger identifier;
@property (nonatomic, strong) NSString *name;
@property (nonatomic) NSInteger fans;
@end

@implementation OGRuTrackerArtist

+ (instancetype)artistWithDocument:(id)document
{
    if (![document isKindOfClass:[NSDictionary class]]) return nil;
    NSNumber *identifier = OGMusicNumber(document[@"id"]);
    NSString *name = OGMusicText(document[@"name"]);
    if (identifier.longLongValue <= 0 || !name) return nil;
    OGRuTrackerArtist *artist = [[OGRuTrackerArtist alloc] init];
    artist.identifier = identifier.integerValue;
    artist.name = name;
    artist.fans = MAX(0, OGMusicNumber(document[@"fans"]).integerValue);
    return artist;
}

@end

@interface OGRuTrackerHit ()
@property (nonatomic, strong) OGRuTrackerTopic *topic;
@property (nonatomic, strong) OGRuTrackerTrack *track;
@end

@implementation OGRuTrackerHit

+ (instancetype)hitWithTrack:(OGTorrentTrack *)track
{
    OGRuTrackerHit *hit = [[OGRuTrackerHit alloc] init];
    hit->_localTrack = track;
    return hit;
}

- (NSString *)sourceKey
{
    NSString *hash = _localTrack ? _localTrack.releaseHash : _topic.hashText;
    return [NSString stringWithFormat:@"%@:%lu", hash, (unsigned long)(_localTrack ? _localTrack.index : _track.file)];
}

- (NSString *)formatLabel
{
    if (_localTrack) return _localTrack.formatLabel;
    if (!_topic.quality.length) return _topic.formats;
    return [NSString stringWithFormat:@"%@ · %@", _topic.formats, _topic.quality];
}

- (bool)lossless
{
    NSString *format = _localTrack ? _localTrack.path.pathExtension.uppercaseString : _topic.formats.uppercaseString;
    return [@[@"FLAC", @"ALAC", @"WAV"] containsObject:format];
}

- (NSArray *)playbackTracksInAlbum:(OGTorrentAlbum *)album
{
    OGTorrentTrack *selected = [album trackAtIndex:_track.file];
    if (!selected) return @[];
    NSString *artist = OGMusicArtistKey(_track.performer ?: selected.performer ?: _topic.artist);
    if (!artist.length) return @[selected];
    NSMutableArray *tracks = [NSMutableArray arrayWithObject:selected];
    NSMutableSet *titles = [NSMutableSet setWithObjects:OGMusicSongKey(selected.title), OGMusicSongKey(_track.title), nil];
    NSUInteger start = [album.tracks indexOfObjectIdenticalTo:selected];
    for (NSUInteger i = 1; i < album.tracks.count; i++) {
        OGTorrentTrack *candidate = album.tracks[(start + i) % album.tracks.count];
        if (![OGMusicArtistKey(candidate.performer) isEqualToString:artist]) continue;
        NSString *key = OGMusicSongKey(candidate.title);
        if (!key.length || [titles containsObject:key]) continue;
        [titles addObject:key];
        [tracks addObject:candidate];
    }
    return tracks;
}

@end

@interface OGRuTrackerResults ()
@property (nonatomic, strong) NSArray *artists;
@property (nonatomic, strong) NSArray *topics;
@property (nonatomic, strong) NSArray *hits;
@property (nonatomic, strong) NSArray *sources;
@property (nonatomic) bool resolving;
@end

@implementation OGRuTrackerResults

+ (NSArray *)topicsWithDocuments:(id)documents known:(NSMutableDictionary *)known
{
    if (!documents) return @[];
    if (![documents isKindOfClass:[NSArray class]]) return nil;
    NSMutableArray *topics = [NSMutableArray array];
    for (id item in documents) {
        OGRuTrackerTopic *topic = [OGRuTrackerTopic topicWithDocument:item];
        if (!topic) return nil;
        [topics addObject:topic];
        if (known && !topic.catalog) known[@(topic.identifier)] = topic;
    }
    return topics;
}

+ (instancetype)resultsWithDocument:(id)document
{
    if (![document isKindOfClass:[NSDictionary class]] || ![document[@"releases"] isKindOfClass:[NSArray class]] || ![document[@"tracks"] isKindOfClass:[NSArray class]])
        return nil;
    NSMutableArray *artists = [NSMutableArray array];
    id artistDocuments = document[@"artist"] ? @[document[@"artist"]] : document[@"artists"];
    if (artistDocuments && ![artistDocuments isKindOfClass:[NSArray class]]) return nil;
    for (id item in artistDocuments) {
        OGRuTrackerArtist *artist = [OGRuTrackerArtist artistWithDocument:item];
        if (!artist) return nil;
        [artists addObject:artist];
    }
    NSMutableDictionary *known = [NSMutableDictionary dictionary];
    NSArray *topics = [self topicsWithDocuments:document[@"releases"] known:known];
    NSArray *sources = [self topicsWithDocuments:document[@"sources"] known:known];
    if (!topics || !sources) return nil;
    NSMutableArray *hits = [NSMutableArray array];
    for (id item in document[@"tracks"]) {
        OGRuTrackerHit *hit = [[OGRuTrackerHit alloc] init];
        hit.track = [OGRuTrackerTrack trackWithDocument:item];
        OGRuTrackerTopic *topic = [item isKindOfClass:[NSDictionary class]] ? [OGRuTrackerTopic topicWithDocument:item[@"release"]] : nil;
        if (!hit.track || !topic) return nil;
        OGRuTrackerTopic *shared = known[@(topic.identifier)];
        hit.topic = [shared.infoHash isEqualToData:topic.infoHash] ? shared : topic;
        known[@(topic.identifier)] = hit.topic;
        [hits addObject:hit];
    }
    OGRuTrackerResults *results = [[OGRuTrackerResults alloc] init];
    results.artists = artists;
    results.topics = topics;
    results.hits = hits;
    results.sources = sources;
    results.resolving = [document[@"resolving"] isKindOfClass:[NSNumber class]] && [document[@"resolving"] boolValue];
    return results;
}

@end

static void OGMusicStore(NSData *data, NSString *file)
{
    NSError *error = nil;
    if (![[NSFileManager defaultManager] createDirectoryAtPath:file.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:&error] ||
        ![data writeToFile:file options:NSAtomicWrite error:&error])
        TGLog(@"MUSIC catalog.store_failed %@: %@", file, error);
}

@implementation OGRuTracker
{
    OGMusicConnection *_connection;
    NSOperationQueue *_covers;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        _connection = [[OGMusicConnection alloc] init];
        _covers = [[NSOperationQueue alloc] init];
        _covers.maxConcurrentOperationCount = 6;
    }
    return self;
}

#if __IPHONE_OS_VERSION_MIN_REQUIRED < 40000
+ (void)performCoverRequest:(dispatch_block_t)work
{
    work();
}
#endif

- (SSignal *)load:(NSString *)path limit:(NSUInteger)limit queue:(NSOperationQueue *)queue parse:(id (^)(NSData *data, OGMusicRequest *request))parse
{
    return [self load:path limit:limit queue:queue storedAt:nil permanent:false parse:parse];
}

- (SSignal *)load:(NSString *)path limit:(NSUInteger)limit queue:(NSOperationQueue *)queue storedAt:(NSString *)file permanent:(bool)permanent parse:(id (^)(NSData *data, OGMusicRequest *request))parse
{
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber) {
        OGMusicRequest *request = [[OGMusicRequest alloc] init];
        void (^work)(void) = ^{
            @autoreleasepool {
                if (request.cancelled) return;
                NSData *stored = file ? [NSData dataWithContentsOfFile:file] : nil;
                id value = permanent && stored ? parse(stored, request) : nil;
                if (!value || [value isKindOfClass:[NSError class]]) {
                    id loaded = OGMusicCatalogLoad(path, limit, request);
                    if (request.cancelled) return;
                    bool received = [loaded isKindOfClass:[NSData class]];
                    value = received ? parse(loaded, request) : loaded;
                    if (file && received && value && ![value isKindOfClass:[NSError class]]) OGMusicStore(loaded, file);
                    else if (stored && !received && !permanent) value = parse(stored, request) ?: loaded;
                }
                if (request.cancelled) return;
                if ([value isKindOfClass:[NSError class]]) [subscriber putError:value];
                else if (!value) [subscriber putError:OGMusicFailure(@"OnegramMusic.CatalogError")];
                else {
                    [subscriber putNext:value];
                    [subscriber putCompletion];
                }
            }
        };
        if (queue) {
#if __IPHONE_OS_VERSION_MIN_REQUIRED < 40000
            [queue addOperation:[[NSInvocationOperation alloc] initWithTarget:[OGRuTracker class] selector:@selector(performCoverRequest:) object:[work copy]]];
#else
            [queue addOperationWithBlock:work];
#endif
        }
        else dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), work);
        return [[SBlockDisposable alloc] initWithBlock:^{ request.cancelled = true; }];
    }];
}

- (SSignal *)versionsForAlbum:(NSString *)album artist:(NSString *)artist
{
    NSString *path = [NSString stringWithFormat:@"/v1/music/versions?artist=%@&album=%@", OGMusicEscape(artist), OGMusicEscape(album)];
    return [self load:path limit:OGMusicCatalogDocumentLimit queue:nil parse:^id(NSData *data, __unused OGMusicRequest *request) {
        OGRuTrackerResults *results = [OGRuTrackerResults resultsWithDocument:OGCoreJSONObjectWithData(data, NULL)];
        return results.topics;
    }];
}

- (SSignal *)versionsForTrack:(OGTorrentTrack *)track artist:(NSString *)artist
{
    NSString *title = track.title;
    NSString *performer = OGMusicPrimaryArtist(artist ?: @"");
    NSString *artistKey = OGMusicArtistKey(performer);
    NSString *songKey = OGMusicMatchingKey(title);
    OGRuTrackerHit *current = [OGRuTrackerHit hitWithTrack:track];
    if (!artistKey.length || !songKey.length) return [SSignal single:@[current]];
    return [[SSignal defer:^SSignal *{
        NSMutableArray *versions = [NSMutableArray arrayWithObject:current];
        NSMutableSet *keys = [NSMutableSet setWithObject:current.sourceKey];
        NSArray *albums = [OGTorrentAlbum downloadsMatching:^bool(NSString *name, NSString *credit) {
            return [OGMusicArtistKey(credit) isEqual:artistKey] && [OGMusicMatchingKey(name) isEqual:songKey];
        }];
        for (OGTorrentAlbum *album in albums) {
            for (OGTorrentTrack *saved in album.tracks) {
                OGRuTrackerHit *hit = [OGRuTrackerHit hitWithTrack:saved];
                if ([keys containsObject:hit.sourceKey]) continue;
                [keys addObject:hit.sourceKey];
                [versions addObject:hit];
            }
        }
        NSString *path = [NSString stringWithFormat:@"/v1/music/versions?artist=%@&title=%@", OGMusicEscape(performer), OGMusicEscape(title)];
        SSignal *remote = [self load:path limit:OGMusicCatalogDocumentLimit queue:nil parse:^id(NSData *data, __unused OGMusicRequest *request) {
            OGRuTrackerResults *results = [OGRuTrackerResults resultsWithDocument:OGCoreJSONObjectWithData(data, NULL)];
            if (!results) return nil;
            NSMutableArray *combined = [versions mutableCopy];
            NSMutableDictionary *indexes = [NSMutableDictionary dictionary];
            for (NSUInteger i = 0; i < versions.count; i++)
                indexes[[versions[i] sourceKey]] = @(i);
            for (OGRuTrackerHit *hit in results.hits) {
                NSString *key = hit.sourceKey;
                NSNumber *index = indexes[key];
                if (index) {
                    OGRuTrackerHit *local = versions[index.unsignedIntegerValue];
                    OGRuTrackerHit *matched = [OGRuTrackerHit hitWithTrack:local.localTrack];
                    matched.topic = hit.topic;
                    matched.track = hit.track;
                    combined[index.unsignedIntegerValue] = matched;
                } else if (![keys containsObject:key]) {
                    [keys addObject:key];
                    [combined addObject:hit];
                }
            }
            return combined;
        }];
        return [[SSignal single:versions] then:remote];
    }] startOn:[SQueue concurrentDefaultQueue]];
}

- (SSignal *)loadVersion:(OGRuTrackerHit *)hit
{
    if (hit.localTrack) return [SSignal single:hit.localTrack];
    return [[self album:hit.topic] mapToSignal:^SSignal *(OGTorrentAlbum *album) {
        OGTorrentTrack *track = [album trackAtIndex:hit.track.file];
        if (!track || track.length != hit.track.length) return [SSignal fail:OGMusicFailure(@"OnegramMusic.InvalidFile")];
        [album nameTrackAtIndex:track.index title:hit.track.title performer:hit.track.performer ?: hit.topic.artist];
        [OGMusicCollection noteTrack:hit.track ofRelease:hit.topic];
        UIImage *known = hit.track.thumbnail ?: hit.topic.cover ?: hit.topic.thumbnail;
        [album setArtwork:[[self cover:hit.topic track:hit.track side:OGMusicCatalogArtworkSide] catch:^SSignal *(__unused id error) {
            return known ? [SSignal single:known] : [self cover:hit.topic side:OGMusicCatalogArtworkSide];
        }] ofTrackAtIndex:track.index];
        return [SSignal single:track];
    }];
}

- (SSignal *)search:(NSString *)query
{
    NSString *trimmed = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!trimmed.length || trimmed.length > OGMusicCatalogQueryLimit) return [SSignal fail:OGMusicFailure(@"OnegramMusic.QueryError")];
    NSString *escaped = OGMusicEscape(trimmed);
    if (!escaped.length) return [SSignal fail:OGMusicFailure(@"OnegramMusic.QueryError")];
    return [self load:[@"/v1/music/search?q=" stringByAppendingString:escaped] limit:OGMusicCatalogDocumentLimit queue:nil parse:^id(NSData *data, __unused OGMusicRequest *request) {
        return [OGRuTrackerResults resultsWithDocument:OGCoreJSONObjectWithData(data, NULL)];
    }];
}

- (SSignal *)artist:(OGRuTrackerArtist *)artist
{
    NSString *path = [NSString stringWithFormat:@"/v1/music/artists/%ld", (long)artist.identifier];
    return [self load:path limit:OGMusicCatalogDocumentLimit queue:nil parse:^id(NSData *data, __unused OGMusicRequest *request) {
        OGRuTrackerResults *results = [OGRuTrackerResults resultsWithDocument:OGCoreJSONObjectWithData(data, NULL)];
        OGRuTrackerArtist *loaded = results.artists.firstObject;
        return loaded.identifier == artist.identifier ? results : nil;
    }];
}

- (SSignal *)details:(OGRuTrackerTopic *)topic
{
    NSString *path = topic.catalog ? [NSString stringWithFormat:@"/v1/music/albums/%ld", (long)topic.catalog] : [NSString stringWithFormat:@"/v1/music/releases/%ld", (long)topic.identifier];
    NSString *name = topic.catalog ? [NSString stringWithFormat:@"catalog-%ld.json", (long)topic.catalog] : @"release.json";
    NSString *file = [[OGTorrentAlbum cacheDirectoryForHash:topic.infoHash] stringByAppendingPathComponent:name];
    return [self load:path limit:OGMusicCatalogDocumentLimit queue:nil storedAt:file permanent:false parse:^id(NSData *data, __unused OGMusicRequest *request) {
        OGRuTrackerTopic *details = [OGRuTrackerTopic topicWithDocument:OGCoreJSONObjectWithData(data, NULL)];
        if (!details.tracks) return nil;
        if (topic.catalog) return details.catalog == topic.catalog ? details : nil;
        return details.identifier == topic.identifier && [details.infoHash isEqualToData:topic.infoHash] ? details : nil;
    }];
}

- (SSignal *)picture:(OGRuTrackerArtist *)artist side:(CGFloat)side
{
    int requested = side > 160 ? 640 : 160;
    return [self coverAtPath:[NSString stringWithFormat:@"/v1/music/art/artist/%ld/%d", (long)artist.identifier, requested] side:requested];
}

- (SSignal *)cover:(OGRuTrackerTopic *)topic track:(OGRuTrackerTrack *)track side:(CGFloat)side
{
    if (!track.catalogAlbum) return [self cover:topic file:track.file side:side];
    int requested = side > 160 ? 640 : 160;
    return [[self coverAtPath:[NSString stringWithFormat:@"/v1/music/art/album/%ld/%d", (long)track.catalogAlbum, requested] side:requested] catch:^SSignal *(__unused id error) {
        return [self cover:topic file:track.file side:side];
    }];
}

- (SSignal *)cover:(OGRuTrackerTopic *)topic side:(CGFloat)side
{
    int requested = side > 160 ? 640 : 160;
    if (topic.edition.count) return [self cover:topic file:[topic.edition.firstObject unsignedIntegerValue] side:side];
    if (topic.catalog) return [self coverAtPath:[NSString stringWithFormat:@"/v1/music/art/album/%ld/%d", (long)topic.catalog, requested] side:requested];
    return [self coverAtPath:[NSString stringWithFormat:@"/v1/music/releases/%ld/cover/%d", (long)topic.identifier, requested] side:requested];
}

- (SSignal *)cover:(OGRuTrackerTopic *)topic file:(NSUInteger)file side:(CGFloat)side
{
    return [self coverForRelease:topic.identifier file:file side:side];
}

- (SSignal *)coverForRelease:(NSInteger)identifier file:(NSUInteger)file side:(CGFloat)side
{
    int requested = side > 160 ? 640 : 160;
    return [self coverAtPath:[NSString stringWithFormat:@"/v1/music/releases/%ld/files/%lu/cover/%d", (long)identifier, (unsigned long)file, requested] side:requested];
}

- (SSignal *)coverAtPath:(NSString *)path side:(int)requested
{
    return [self load:path limit:OGMusicCatalogCoverLimit queue:_covers parse:^id(NSData *data, __unused OGMusicRequest *request) {
        UIImage *art = [UIImage imageWithData:data];
        if (!(art.size.width > 0 && art.size.height > 0) || MAX(art.size.width, art.size.height) > requested) return nil;
        return OGPlatformRenderImage(art.size, 1.0f, false, ^(CGContextRef context) {
            OGPlatformDrawImageInRect(context, art, (CGRect){CGPointZero, art.size});
        });
    }];
}

- (SSignal *)tracksOfPerformer:(NSString *)performer excludingTitles:(NSArray *)titles limit:(NSUInteger)limit
{
    NSString *artist = OGMusicPrimaryArtist(performer ?: @"");
    NSString *artistKey = OGMusicArtistKey(artist);
    if (!artistKey.length || !limit) return [SSignal single:@[]];
    NSMutableSet *excluded = [NSMutableSet set];
    for (NSString *title in titles) [excluded addObject:OGMusicSongKey(title)];
    return [[self search:artist] mapToSignal:^SSignal *(OGRuTrackerResults *results) {
        NSMutableArray *topics = [NSMutableArray array];
        NSMutableArray *picks = [NSMutableArray array];
        NSMutableSet *seen = [excluded mutableCopy];
        for (OGRuTrackerHit *hit in results.hits) {
            if (picks.count >= limit) break;
            if (![OGMusicArtistKey(hit.track.performer ?: hit.topic.artist) isEqualToString:artistKey]) continue;
            NSString *titleKey = OGMusicSongKey(hit.track.title);
            if (!titleKey.length || [seen containsObject:titleKey]) continue;
            NSUInteger topicIndex = [topics indexOfObjectPassingTest:^BOOL(OGRuTrackerTopic *topic, __unused NSUInteger index, __unused BOOL *stop) {
                return topic.identifier == hit.topic.identifier;
            }];
            if (topicIndex == NSNotFound) {
                if (topics.count >= OGMusicPerformerReleaseLimit) continue;
                topicIndex = topics.count;
                [topics addObject:hit.topic];
            }
            [seen addObject:titleKey];
            [picks addObject:@[@(topicIndex), @(hit.track.file)]];
        }
        if (!picks.count) return [SSignal single:@[]];
        NSMutableArray *albums = [NSMutableArray array];
        for (OGRuTrackerTopic *topic in topics) {
            [albums addObject:[[[self details:topic] mapToSignal:^SSignal *(OGRuTrackerTopic *details) {
                [topic applyDetails:details];
                return [self album:topic];
            }] catch:^SSignal *(id error) {
                TGLog(@"OnegramMusic: release %ld is unavailable for continuation: %@", (long)topic.identifier, error);
                return [SSignal single:[NSNull null]];
            }]];
        }
        return [[SSignal combineSignals:albums] map:^id(NSArray *loaded) {
            NSMutableArray *tracks = [NSMutableArray array];
            NSMutableSet *accepted = [excluded mutableCopy];
            for (NSArray *pick in picks) {
                OGTorrentAlbum *album = loaded[[pick[0] unsignedIntegerValue]];
                OGTorrentTrack *track = [album isKindOfClass:[OGTorrentAlbum class]] ? [album trackAtIndex:[pick[1] unsignedIntegerValue]] : nil;
                if (!track || ![OGMusicArtistKey(track.performer) isEqualToString:artistKey]) continue;
                NSString *key = OGMusicSongKey(track.title);
                if (!key.length || [accepted containsObject:key]) continue;
                [accepted addObject:key];
                [tracks addObject:track];
            }
            return tracks;
        }];
    }];
}

- (SSignal *)album:(OGRuTrackerTopic *)topic
{
    NSString *path = [NSString stringWithFormat:@"/v1/music/releases/%ld/info", (long)topic.identifier];
    OGMusicConnection *connection = _connection;
    NSString *file = [[OGTorrentAlbum cacheDirectoryForHash:topic.infoHash] stringByAppendingPathComponent:@"metadata.info"];
    return [self load:path limit:OGMusicCatalogInfoLimit queue:nil storedAt:file permanent:true parse:^id(NSData *data, __unused OGMusicRequest *request) {
        NSString *peersPath = [NSString stringWithFormat:@"/v1/music/releases/%ld/peers", (long)topic.identifier];
        OGTorrentPeerLookup peers = ^NSData *(OGMusicRequest *lookup) {
            id loaded = OGMusicCatalogLoad(peersPath, OGMusicCatalogDocumentLimit, lookup);
            if ([loaded isKindOfClass:[NSData class]]) return loaded;
            TGLog(@"MUSIC peers.unavailable %@: %@", peersPath, loaded);
            return nil;
        };
        OGTorrentAlbum *album = [[OGTorrentAlbum alloc] initWithInfo:data hash:topic.infoHash title:topic.album ?: topic.title cover:topic.cover connection:connection peers:peers];
        if (!album) return OGMusicFailure(@"OnegramMusic.InvalidFile");
        NSString *edition = topic.edition.count ? topic.releaseKey : nil;
        for (OGTorrentTrack *track in album.tracks) {
            track.releaseIdentifier = topic.identifier;
            track.editionKey = edition;
            if ([topic.formats.uppercaseString isEqualToString:track.path.pathExtension.uppercaseString])
                track.quality = topic.quality;
        }
        NSMutableArray *files = [NSMutableArray array];
        SSignal *releaseCover = [[SSignal defer:^SSignal *{
            UIImage *cover = topic.cover ?: topic.thumbnail;
            return cover ? [SSignal single:cover] : [self cover:topic side:OGMusicCatalogArtworkSide];
        }] startOn:[SQueue mainQueue]];
        for (OGRuTrackerTrack *track in topic.tracks) {
            [files addObject:@(track.file)];
            [album nameTrackAtIndex:track.file title:track.title performer:track.performer ?: topic.artist];
            [album setArtwork:[[self cover:topic track:track side:OGMusicCatalogArtworkSide] catch:^SSignal *(__unused id error) {
                return releaseCover;
            }] ofTrackAtIndex:track.file];
        }
        if (topic.catalog || topic.edition.count) [album keepTracksInOrder:files];
        if (!album.tracks.count) return OGMusicFailure(@"OnegramMusic.NoAudio");
        if (topic.tracks.count) [OGMusicCollection noteRelease:topic];
        return album;
    }];
}

@end
