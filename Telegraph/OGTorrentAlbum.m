#import "OGTorrentAlbum.h"
#import "TGMusicPlayerItem.h"
#import <QuartzCore/QuartzCore.h>
#import <AudioToolbox/AudioToolbox.h>
#import "../OnegramCore/OGCoreHTTPSFetch.h"
#import "../OnegramCore/OGMusicTorrent.h"
#import "../OnegramCore/AWGTunnel.h"
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@interface OGMusicRequest ()
@property (nonatomic) NSInteger status;
@property (nonatomic, strong) NSMutableData *body;
@end

NSString *const OGTorrentAlbumSavesChanged = @"OGTorrentAlbumSavesChanged";

@implementation OGMusicRequest

@end

static int OGMusicCancelled(void *context)
{
    return [(__bridge OGMusicRequest *)context cancelled];
}

static int OGMusicReceive(void *context, const uint8_t *bytes, size_t length, int64_t __unused expected)
{
    OGMusicRequest *request = (__bridge OGMusicRequest *)context;
    [request.body appendBytes:bytes length:length];
    return request.cancelled;
}

@implementation OGMusicConnection
{
    AWGTunnel *_tunnel;
    NSTimeInterval _retryAfter;
}

- (void)dealloc
{
    AWGTunnel *tunnel = _tunnel;
    if (tunnel) dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{ [tunnel stop]; });
}

- (int)port
{
    OGOnegramCore *core = [OGOnegramCore sharedCore];
    if (OGCoreUsesSOCKS(core.mode)) {
        uint16_t port = core.streamProxyPort;
        return port ? (int)port : -1;
    }
    @synchronized(self) {
        return _tunnel.state == AWGTunnelStateConnected ? _tunnel.socksPort : 0;
    }
}

- (bool)recover:(OGMusicRequest *)request
{
    @synchronized(self) {
        if (request.cancelled) return false;
        if (_tunnel.state == AWGTunnelStateConnected) return true;
        if (_retryAfter > [NSDate timeIntervalSinceReferenceDate]) return false;
        [_tunnel stop];
        NSError *error = nil;
        _tunnel = [[OGOnegramCore sharedCore] mediaTunnelWithCancellation:^BOOL{ return request.cancelled; } error:&error];
        if (!_tunnel && !request.cancelled) _retryAfter = [NSDate timeIntervalSinceReferenceDate] + 60;
        return _tunnel != nil;
    }
}

- (NSData *)fetch:(NSURL *)url limit:(NSUInteger)limit request:(OGMusicRequest *)request
{
    request.status = 0;
    NSString *scheme = url.scheme.lowercaseString;
    NSString *host = url.host.lowercaseString;
    bool cleartext = [scheme isEqualToString:@"http"];
    if (!host.length || url.user || url.password || url.port || url.fragment || (!cleartext && ![scheme isEqualToString:@"https"])) return nil;
    NSString *prefix = [NSString stringWithFormat:@"%@://%@", scheme, host];
    if (![url.absoluteString hasPrefix:[prefix stringByAppendingString:@"/"]]) return nil;
    NSString *path = [url.absoluteString substringFromIndex:prefix.length];
    const char *headers[] = {"User-Agent: Onegram/1.0", NULL};
    OGCoreFetchRequest fetch = {0};
    fetch.host = host.UTF8String;
    fetch.path = path.UTF8String;
    fetch.headers = headers;
    fetch.cleartext = cleartext;
    fetch.maximumBodyLength = limit;
    fetch.idleTimeoutSeconds = 12;
    fetch.isCancelled = OGMusicCancelled;
    fetch.receiveBody = OGMusicReceive;
    fetch.context = (__bridge void *)request;
    for (unsigned attempt = 0; attempt < 2 && !request.cancelled; attempt++) {
        int port = self.port;
        if (port < 0) return nil;
        fetch.socksPort = port;
        request.body = [NSMutableData data];
        OGCoreFetchHead head = {0};
        OGCoreFetchStatus result = OGCoreHTTPSFetch(&fetch, &head);
        request.status = head.statusCode;
        if (result == OGCoreFetchStatusOK && !request.cancelled)
            return head.statusCode == 200 ? request.body : nil;
        if (head.statusCode || port || attempt || (result != OGCoreFetchStatusConnect && result != OGCoreFetchStatusResolve &&
            result != OGCoreFetchStatusTimeout && result != OGCoreFetchStatusIO) || ![self recover:request]) break;
    }
    return nil;
}

@end

static NSString *OGHex(const uint8_t *bytes, bool escape)
{
    NSMutableString *s = [NSMutableString string];
    for (unsigned i = 0; i < 20; i++) [s appendFormat:escape ? @"%%%02X" : @"%02x", bytes[i]];
    return s;
}

static NSString *OGMusicDirectory(void)
{
    return [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"OnegramMusic"];
}

static NSString *OGMusicCache(void)
{
    return [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"OnegramMusic"];
}

static NSArray *OGMusicTrackers(void)
{
    return @[@"http://bt.t-ru.org/ann?magnet", @"http://bt2.t-ru.org/ann?magnet", @"http://bt3.t-ru.org/ann?magnet", @"http://bt4.t-ru.org/ann?magnet"];
}

static NSDictionary *OGMusicTypes(void)
{
    static NSDictionary *types;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        types = @{@"mp3":@"audio/mpeg", @"m4a":@"audio/mp4", @"flac":@"audio/flac", @"aac":@"audio/aac",
                  @"wav":@"audio/wav", @"aif":@"audio/aiff", @"aiff":@"audio/aiff", @"caf":@"audio/x-caf", @"opus":@"audio/ogg"};
    });
    return types;
}

static NSUInteger const OGTorrentWorkerLimit = 8;
static NSUInteger const OGTorrentPieceAttempts = 4;
static NSUInteger const OGTorrentDirectFailures = 12;
static NSTimeInterval const OGTorrentStallLimit = 45;
static NSTimeInterval const OGTorrentDirectPatience = 15;
static int64_t const OGTorrentCacheBudget = 12 * 1024 * 1024;
static NSTimeInterval const OGTorrentRaceDelay = 3;
static NSTimeInterval const OGTorrentWorkerIdle = 15;
static NSTimeInterval const OGTorrentPeerPenalty = 60;
static NSTimeInterval const OGTorrentAnnounceInterval = 900;
static NSTimeInterval const OGTorrentReannounceInterval = 30;
static NSTimeInterval const OGTorrentReaderPoll = 0.25;
static NSTimeInterval const OGTorrentWorkerPoll = 0.5;

static bool OGTorrentSameAddress(const OGTorrentAddress *left, const OGTorrentAddress *right)
{
    return left->port == right->port && !strcmp(left->host, right->host);
}

@interface OGTorrentWorker : NSObject
{
@public
    OGTorrentPeer _peer;
    OGTorrentAddress _address;
    bool _claimed;
    bool _connected;
    int _port;
    NSInteger _piece;
    bool _speculative;
    NSTimeInterval _idleSince;
}
@property (nonatomic, strong, readonly) OGMusicRequest *request;
@end

@implementation OGTorrentWorker

- (instancetype)init
{
    self = [super init];
    if (self) {
        _peer.fd = -1;
        _piece = -1;
        _idleSince = [NSDate timeIntervalSinceReferenceDate];
        _request = [[OGMusicRequest alloc] init];
    }
    return self;
}

- (void)dealloc
{
    OGTorrentDisconnect(&_peer);
}

@end

@interface OGTorrentTransfer : NSObject
{
    NSData *_data;
    OGMusicTorrent _torrent;
    OGMusicConnection *_connection;
    OGTorrentPeerLookup _lookup;
    OGTorrentAddress _addresses[64];
    NSTimeInterval _penalties[64];
    bool _plain[64];
    uint8_t _identifier[20];
    size_t _count;
    size_t _next;
    NSTimeInterval _announced;
    NSTimeInterval _announceAttempted;
    bool _announcing;
    bool _unreachable;
    NSTimeInterval _activity;
    NSUInteger _directFailures;
    bool _directConnected;
    int _pathPort;
    NSTimeInterval _lastPiece;
    bool _tunnelWanted;
    bool _tunnelTried;
    int64_t _downloaded;
    int64_t _left;
    NSUInteger _capacity;
    NSCondition *_condition;
    NSMutableIndexSet *_verified;
    NSMutableDictionary *_pieces;
    NSMutableArray *_recent;
    NSCountedSet *_waiting;
    NSMutableIndexSet *_ahead;
    NSCountedSet *_fetchers;
    NSMutableDictionary *_fetchStarted;
    NSCountedSet *_failures;
    NSMutableSet *_workers;
}
@property (nonatomic, readonly) const OGMusicTorrent *torrent;
- (int64_t)receivedBytes;
- (instancetype)initWithInfo:(NSData *)data hash:(NSData *)hash connection:(OGMusicConnection *)connection peers:(OGTorrentPeerLookup)lookup;
- (NSData *)read:(int64_t)offset length:(NSUInteger)length end:(int64_t)end request:(OGMusicRequest *)request;
@end

@implementation OGTorrentTransfer

- (instancetype)initWithInfo:(NSData *)data hash:(NSData *)hash connection:(OGMusicConnection *)connection peers:(OGTorrentPeerLookup)lookup
{
    self = [super init];
    if (self) {
        _data = data;
        _connection = connection;
        _lookup = [lookup copy];
        if (!OGTorrentParseInfo(data.bytes, data.length, &_torrent)) return nil;
        if (hash.length != sizeof(_torrent.hash) || memcmp(hash.bytes, _torrent.hash, sizeof(_torrent.hash))) return nil;
        _left = _torrent.size;
        _capacity = (NSUInteger)MAX((int64_t)2, OGTorrentCacheBudget / MAX((int64_t)1, (int64_t)_torrent.pieceSize));
        _condition = [[NSCondition alloc] init];
        _verified = [[NSMutableIndexSet alloc] init];
        _pieces = [[NSMutableDictionary alloc] init];
        _recent = [[NSMutableArray alloc] init];
        _waiting = [[NSCountedSet alloc] init];
        _ahead = [[NSMutableIndexSet alloc] init];
        _fetchers = [[NSCountedSet alloc] init];
        _fetchStarted = [[NSMutableDictionary alloc] init];
        _failures = [[NSCountedSet alloc] init];
        _workers = [[NSMutableSet alloc] init];
        memcpy(_identifier, "-OG0100-", 8);
        for (int i = 8; i < 20; i++) _identifier[i] = OGCoreRandomUniform(256);
    }
    return self;
}

- (void)dealloc
{
    free(_torrent.files);
}

- (int64_t)receivedBytes
{
    [_condition lock];
    int64_t bytes = _downloaded;
    [_condition unlock];
    return bytes;
}

- (const OGMusicTorrent *)torrent
{
    return &_torrent;
}

- (NSUInteger)lengthOfPiece:(NSUInteger)index
{
    return (NSUInteger)MIN((int64_t)_torrent.pieceSize, _torrent.size - (int64_t)index * _torrent.pieceSize);
}

- (bool)announce:(OGMusicRequest *)request
{
    [_condition lock];
    while (_announcing && !request.cancelled) [_condition waitUntilDate:[NSDate dateWithTimeIntervalSinceNow:OGTorrentWorkerPoll]];
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    bool exhausted = true;
    for (size_t i = 0; i < _count; i++)
        if (_penalties[i] <= now) exhausted = false;
    bool stale = !_count || now - _announced >= OGTorrentAnnounceInterval || (exhausted && now - _announceAttempted >= OGTorrentReannounceInterval);
    if (request.cancelled || !stale || (exhausted && now - _announceAttempted < OGTorrentReannounceInterval)) {
        bool usable = !exhausted;
        [_condition unlock];
        return usable;
    }
    _announcing = true;
    _announceAttempted = now;
    int64_t downloaded = _downloaded;
    int64_t left = _left;
    bool started = _announced > 0;
    [_condition unlock];

    OGTorrentAddress found[64];
    NSData *listed = _lookup && !request.cancelled ? _lookup(request) : nil;
    size_t count = OGTorrentPeers(listed.bytes, listed.length, found, 64);
    bool ranked = count > 0;
    NSArray *trackers = OGMusicTrackers();
    for (NSUInteger i = 0; i < trackers.count && !request.cancelled && !count; i++) {
        NSString *raw = trackers[(i + _torrent.hash[0]) % trackers.count];
        NSString *target = [NSString stringWithFormat:@"%@&info_hash=%@&peer_id=%@&port=6881&uploaded=0&downloaded=%lld&left=%lld&compact=1&numwant=64%@",
                            raw, OGHex(_torrent.hash, true), OGHex(_identifier, true),
                            (long long)downloaded, (long long)left, started ? @"" : @"&event=started"];
        NSData *data = [_connection fetch:[NSURL URLWithString:target] limit:256 * 1024 request:request];
        count = OGTorrentPeers(data.bytes, data.length, found, 64);
    }

    TGLog(@"MUSIC torrent.announce %@ peers=%zu ranked=%d", OGHex(_torrent.hash, false), count, (int)ranked);
    [_condition lock];
    _announcing = false;
    if (count) {
        memcpy(_addresses, found, sizeof(found[0]) * count);
        memset(_penalties, 0, sizeof(_penalties));
        memset(_plain, 0, sizeof(_plain));
        _count = count;
        _next = ranked ? 0 : OGCoreRandomUniform((uint32_t)count);
        _announced = [NSDate timeIntervalSinceReferenceDate];
    } else if (!request.cancelled) {
        memset(_penalties, 0, sizeof(_penalties));
    }
    _unreachable = !_count && !request.cancelled;
    bool usable = _count > 0;
    [_condition broadcast];
    [_condition unlock];
    return usable;
}

- (bool)choosePeer:(OGTorrentAddress *)address for:(OGTorrentWorker *)worker
{
    if (![self announce:worker.request]) return false;
    [_condition lock];
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    bool chosen = false;
    for (size_t step = 0; step < _count && !chosen; step++) {
        size_t slot = _next++ % _count;
        if (_penalties[slot] > now) continue;
        bool busy = false;
        for (OGTorrentWorker *other in _workers)
            if (other != worker && other->_claimed && OGTorrentSameAddress(&other->_address, &_addresses[slot])) busy = true;
        if (busy) continue;
        *address = _addresses[slot];
        worker->_address = *address;
        worker->_claimed = true;
        chosen = true;
    }
    [_condition unlock];
    return chosen;
}

- (bool)prefersPlain:(const OGTorrentAddress *)address
{
    [_condition lock];
    bool plain = false;
    for (size_t i = 0; i < _count; i++)
        if (OGTorrentSameAddress(&_addresses[i], address)) plain = _plain[i];
    [_condition unlock];
    return plain;
}

- (void)preferPlain:(const OGTorrentAddress *)address
{
    [_condition lock];
    for (size_t i = 0; i < _count; i++)
        if (OGTorrentSameAddress(&_addresses[i], address)) _plain[i] = true;
    [_condition unlock];
}

- (void)penalize:(const OGTorrentAddress *)address
{
    [_condition lock];
    for (size_t i = 0; i < _count; i++)
        if (OGTorrentSameAddress(&_addresses[i], address)) _penalties[i] = [NSDate timeIntervalSinceReferenceDate] + OGTorrentPeerPenalty;
    [_condition unlock];
}

- (void)drop:(OGTorrentWorker *)worker
{
    OGTorrentDisconnect(&worker->_peer);
    [_condition lock];
    worker->_claimed = false;
    worker->_connected = false;
    [_condition unlock];
}

- (bool)connect:(OGTorrentWorker *)worker port:(int)port
{
    OGTorrentAddress address;
    if (![self choosePeer:&address for:worker]) return false;
    OGCoreFetchRequest endpoint = {0};
    endpoint.host = address.host;
    endpoint.port = address.port;
    endpoint.socksPort = port;
    endpoint.idleTimeoutSeconds = 4;
    endpoint.isCancelled = OGMusicCancelled;
    endpoint.context = (__bridge void *)worker.request;
    worker->_port = port;
    worker->_peer.cancelled = OGMusicCancelled;
    worker->_peer.context = (__bridge void *)worker.request;
    bool plain = [self prefersPlain:&address];
    worker->_peer.fd = OGCoreOpenStream(&endpoint);
    bool connected = worker->_peer.fd >= 0 && OGTorrentHandshake(&worker->_peer, &_torrent, _identifier, !plain);
    if (!connected && !plain && worker->_peer.fd >= 0 && !worker.request.cancelled) {
        OGTorrentDisconnect(&worker->_peer);
        worker->_peer.fd = OGCoreOpenStream(&endpoint);
        connected = worker->_peer.fd >= 0 && OGTorrentHandshake(&worker->_peer, &_torrent, _identifier, false);
        if (connected) [self preferPlain:&address];
    }
    if (!connected) {
        [self drop:worker];
        [self penalize:&address];
    }
    [_condition lock];
    if (connected) {
        worker->_connected = true;
        _activity = [NSDate timeIntervalSinceReferenceDate];
        worker->_idleSince = _activity;
        if (!port) _directConnected = true;
    } else if (!port) _directFailures++;
    bool recover = !port && !_directConnected && _directFailures >= OGTorrentDirectFailures;
    if (recover) _directFailures = 0;
    [_condition unlock];
    if (recover) [_connection recover:worker.request];
    return connected;
}

- (bool)ensureConnection:(OGTorrentWorker *)worker
{
    int port = _connection.port;
    [_condition lock];
    bool tunnel = !port && _tunnelWanted && !_tunnelTried;
    if (tunnel) _tunnelTried = true;
    [_condition unlock];
    if (tunnel && [_connection recover:worker.request]) port = _connection.port;
    [_condition lock];
    if (port != _pathPort && port >= 0) {
        _pathPort = port;
        memset(_penalties, 0, sizeof(_penalties));
        _unreachable = false;
        _activity = [NSDate timeIntervalSinceReferenceDate];
        TGLog(@"MUSIC torrent.path %@ port=%d", OGHex(_torrent.hash, false), port);
    }
    [_condition unlock];
    if (port != worker->_port || port < 0) [self drop:worker];
    if (port < 0) return false;
    return worker->_peer.fd >= 0 || [self connect:worker port:port];
}

- (bool)wanted:(NSUInteger)index
{
    NSNumber *key = @(index);
    return !_pieces[key] && ![_fetchers countForObject:key] && [_failures countForObject:key] < OGTorrentPieceAttempts;
}

- (NSInteger)lowest:(NSIndexSet *)candidates for:(OGTorrentWorker *)worker
{
    __block NSInteger found = -1;
    [candidates enumerateIndexesUsingBlock:^(NSUInteger index, BOOL *stop) {
        if ([self wanted:index] && OGTorrentPeerHasPiece(&worker->_peer, (uint32_t)index)) {
            found = (NSInteger)index;
            *stop = YES;
        }
    }];
    return found;
}

- (NSIndexSet *)waitingIndexes
{
    NSMutableIndexSet *indexes = [NSMutableIndexSet indexSet];
    for (NSNumber *key in _waiting) [indexes addIndex:key.unsignedIntegerValue];
    return indexes;
}

- (NSInteger)assignmentFor:(OGTorrentWorker *)worker now:(NSTimeInterval)now speculative:(bool *)speculative
{
    NSIndexSet *waiting = [self waitingIndexes];
    NSInteger index = [self lowest:waiting for:worker];
    if (index >= 0) {
        *speculative = false;
        return index;
    }
    NSUInteger ahead = 0;
    for (OGTorrentWorker *other in _workers)
        if (other->_piece >= 0 && other->_speculative) ahead++;
    if (ahead + 1 < OGTorrentWorkerLimit) {
        index = [self lowest:_ahead for:worker];
        if (index >= 0) {
            *speculative = true;
            return index;
        }
    }
    __block NSInteger race = -1;
    [waiting enumerateIndexesUsingBlock:^(NSUInteger candidate, BOOL *stop) {
        NSNumber *key = @(candidate);
        if (_pieces[key] || [_fetchers countForObject:key] != 1 || now - [_fetchStarted[key] doubleValue] < OGTorrentRaceDelay ||
            !OGTorrentPeerHasPiece(&worker->_peer, (uint32_t)candidate)) return;
        race = (NSInteger)candidate;
        *stop = YES;
    }];
    *speculative = false;
    return race;
}

- (bool)hasUnassignedWork
{
    __block bool found = false;
    NSIndexSet *waiting = [self waitingIndexes];
    [waiting enumerateIndexesUsingBlock:^(NSUInteger index, BOOL *stop) { if ([self wanted:index]) *stop = found = true; }];
    if (!found) [_ahead enumerateIndexesUsingBlock:^(NSUInteger index, BOOL *stop) { if ([self wanted:index]) *stop = found = true; }];
    return found;
}

- (void)spawnWorkers
{
    NSUInteger limit = MIN(OGTorrentWorkerLimit, (NSUInteger)MAX((size_t)1, _count));
    while (_workers.count < limit && [self hasUnassignedWork]) {
        OGTorrentWorker *worker = [[OGTorrentWorker alloc] init];
        [_workers addObject:worker];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{ [self work:worker]; });
    }
}

- (void)store:(NSData *)data at:(NSNumber *)key
{
    NSUInteger index = key.unsignedIntegerValue;
    [_recent removeObject:key];
    [_recent addObject:key];
    _pieces[key] = data;
    [_ahead removeIndex:index];
    while ([_failures countForObject:key]) [_failures removeObject:key];
    _downloaded += (int64_t)data.length;
    if (![_verified containsIndex:index]) {
        [_verified addIndex:index];
        _left -= (int64_t)data.length;
    }
    while (_pieces.count > _capacity) {
        NSNumber *victim = nil;
        for (NSNumber *candidate in _recent)
            if (![_waiting containsObject:candidate]) {
                victim = candidate;
                break;
            }
        if (!victim) break;
        [_recent removeObject:victim];
        [_pieces removeObjectForKey:victim];
    }
}

- (bool)retire:(OGTorrentWorker *)worker now:(NSTimeInterval)now
{
    if (now - worker->_idleSince < OGTorrentWorkerIdle || [self hasUnassignedWork]) return false;
    [_workers removeObject:worker];
    return true;
}

- (bool)hasConnectedWorker
{
    for (OGTorrentWorker *worker in _workers)
        if (worker->_connected) return true;
    return false;
}

- (void)work:(OGTorrentWorker *)worker
{
    while (true) {
        @autoreleasepool {
            if (worker->_peer.fd < 0 || worker->_port != _connection.port) {
                [_condition lock];
                bool retired = [self retire:worker now:[NSDate timeIntervalSinceReferenceDate]];
                [_condition unlock];
                if (retired) {
                    [self drop:worker];
                    return;
                }
                if (![self ensureConnection:worker]) {
                    [_condition lock];
                    [_condition waitUntilDate:[NSDate dateWithTimeIntervalSinceNow:OGTorrentWorkerPoll]];
                    [_condition unlock];
                    continue;
                }
            }
            [_condition lock];
            NSInteger index = -1;
            bool speculative = false;
            while (true) {
                NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
                index = [self assignmentFor:worker now:now speculative:&speculative];
                if (index >= 0 || [self retire:worker now:now]) break;
                [_condition waitUntilDate:[NSDate dateWithTimeIntervalSinceNow:OGTorrentWorkerPoll]];
            }
            if (index < 0) {
                [_condition unlock];
                [self drop:worker];
                return;
            }
            NSNumber *key = @(index);
            worker->_piece = index;
            worker->_speculative = speculative;
            if (![_fetchers countForObject:key]) _fetchStarted[key] = @([NSDate timeIntervalSinceReferenceDate]);
            [_fetchers addObject:key];
            [_condition unlock];

            NSUInteger length = [self lengthOfPiece:(NSUInteger)index];
            NSMutableData *data = [NSMutableData dataWithLength:length];
            OGTorrentPieceResult result = OGTorrentReadPiece(&worker->_peer, &_torrent, (uint32_t)index, data.mutableBytes, length);
            if (result == OGTorrentPieceCorrupt || result == OGTorrentPieceBroken) {
                [self drop:worker];
                [self penalize:&worker->_address];
            }

            [_condition lock];
            [_fetchers removeObject:key];
            if (![_fetchers countForObject:key]) [_fetchStarted removeObjectForKey:key];
            worker->_piece = -1;
            worker->_idleSince = [NSDate timeIntervalSinceReferenceDate];
            if (result == OGTorrentPieceComplete) {
                _activity = worker->_idleSince;
                _lastPiece = worker->_idleSince;
                [self store:data at:key];
            } else if (result == OGTorrentPieceCorrupt && !_pieces[key]) [_failures addObject:key];
            [_condition broadcast];
            [_condition unlock];
        }
    }
}

- (void)planAheadOf:(NSUInteger)index last:(NSUInteger)last
{
    [_ahead removeAllIndexes];
    for (NSUInteger next = index + 1; next <= last && next < index + _capacity; next++)
        if (!_pieces[@(next)]) [_ahead addIndex:next];
}

- (NSData *)piece:(NSUInteger)index last:(NSUInteger)last request:(OGMusicRequest *)request
{
    NSNumber *key = @(index);
    [_condition lock];
    [_waiting addObject:key];
    [self planAheadOf:index last:last];
    if (![_fetchers countForObject:key])
        while ([_failures countForObject:key]) [_failures removeObject:key];
    NSData *data = nil;
    NSTimeInterval started = [NSDate timeIntervalSinceReferenceDate];
    while (!request.cancelled) {
        data = _pieces[key];
        if (data) {
            [_recent removeObject:key];
            [_recent addObject:key];
            break;
        }
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        bool unreachable = _unreachable && !_announcing && now - _announceAttempted < OGTorrentReannounceInterval;
        bool stalled = now - MAX(started, _activity) >= OGTorrentStallLimit && ![self hasConnectedWorker];
        if (!_pathPort && now - MAX(started, _lastPiece) >= OGTorrentDirectPatience) _tunnelWanted = true;
        if (unreachable || stalled || [_failures countForObject:key] >= OGTorrentPieceAttempts) {
            TGLog(@"MUSIC torrent.gave_up %@ piece=%lu unreachable=%d stalled=%d corrupt=%lu peers=%zu", OGHex(_torrent.hash, false), (unsigned long)index,
                  (int)unreachable, (int)stalled, (unsigned long)[_failures countForObject:key], _count);
            while ([_failures countForObject:key]) [_failures removeObject:key];
            break;
        }
        [self spawnWorkers];
        [_condition waitUntilDate:[NSDate dateWithTimeIntervalSinceNow:OGTorrentReaderPoll]];
    }
    [_waiting removeObject:key];
    [_condition unlock];
    return data;
}

- (NSData *)read:(int64_t)offset length:(NSUInteger)length end:(int64_t)end request:(OGMusicRequest *)request
{
    if (offset < 0 || end > _torrent.size || offset + (int64_t)length > end) return nil;
    NSUInteger last = (NSUInteger)((end - 1) / _torrent.pieceSize);
    NSMutableData *part = [NSMutableData dataWithCapacity:length];
    while (length && !request.cancelled) {
        @autoreleasepool {
            NSData *data = [self piece:(NSUInteger)(offset / _torrent.pieceSize) last:last request:request];
            NSUInteger from = (NSUInteger)(offset % _torrent.pieceSize);
            if (from >= data.length) return nil;
            NSUInteger take = MIN(length, data.length - from);
            [part appendBytes:(const uint8_t *)data.bytes + from length:take];
            offset += take;
            length -= take;
        }
    }
    return length ? nil : part;
}

@end

@interface OGTorrentTrack ()
@property (nonatomic) NSUInteger index;
@property (nonatomic, strong) OGTorrentTransfer *transfer;
@property (nonatomic) int64_t offset;
@property (nonatomic) int64_t length;
@property (nonatomic, strong) NSString *path;
@property (nonatomic, strong) NSString *title;
@property (nonatomic, strong) NSString *performer;
@property (nonatomic, strong) UIImage *albumCover;
@property (atomic, strong) UIImage *ownCover;
@property (nonatomic, strong) SSignal *remoteArtwork;
@property (nonatomic, strong) SMulticastSignalManager *artworkRequests;
@property (nonatomic, strong) NSString *directory;
@property (nonatomic, strong) NSString *albumTitle;
- (double)readStreamInfo:(const uint8_t *)header length:(NSUInteger)length;
- (void)readLocalQuality;
@end

@interface OGTorrentSource : NSObject <OGMediaPartSource>
@property (nonatomic, strong) OGTorrentTrack *track;
@property (nonatomic, strong) NSMutableSet *requests;
@end

@implementation OGTorrentSource
@synthesize availabilityChanged = _availabilityChanged;

- (bool)available
{
    return _requests != nil;
}

- (bool)usesCdn
{
    return false;
}

- (id)requestPartAtOffset:(int64_t)offset limit:(int32_t)limit progress:(void (^)(int32_t, int32_t))progress completion:(void (^)(OGMediaPartResult, NSData *))completion
{
    OGMusicRequest *request = [[OGMusicRequest alloc] init];
    [_requests addObject:request];
    OGTorrentTrack *track = _track;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        @autoreleasepool {
            if (request.cancelled) return;
            int64_t count = MIN((int64_t)limit, track.length - offset);
            NSData *part = count > 0 ? [track.transfer read:track.offset + offset length:(NSUInteger)count end:track.offset + track.length request:request] : nil;
            if (!offset && part.length) [track readStreamInfo:part.bytes length:part.length];
            dispatch_async(OGMediaFetchQueue(), ^{
                if (request.cancelled) return;
                [_requests removeObject:request];
                if (part && progress) progress((int32_t)count, (int32_t)count);
                completion(part ? OGMediaPartResultData : OGMediaPartResultFailure, part);
            });
        }
    });
    return request;
}

- (void)cancelPart:(id)token
{
    [token setCancelled:true];
    [_requests removeObject:token];
}

- (void)invalidate
{
    for (OGMusicRequest *request in _requests) request.cancelled = true;
    _requests = nil;
}

@end

static NSString *const OGTorrentSavesPlayedKey = @"OnegramMusicSavesPlayedTracks";

static dispatch_queue_t OGTorrentManifestQueue(void)
{
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("onegram.music.manifest", DISPATCH_QUEUE_SERIAL); });
    return queue;
}

static NSMutableDictionary *OGTorrentTrackSaves(void)
{
    static NSMutableDictionary *saves;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ saves = [NSMutableDictionary dictionary]; });
    return saves;
}

static NSMutableDictionary *activeSaves;

static void OGTorrentSavesChanged(void)
{
    [[NSNotificationCenter defaultCenter] postNotificationName:OGTorrentAlbumSavesChanged object:nil];
}

static void OGTorrentShowSaveError(NSString *reason)
{
    [[[UIAlertView alloc] initWithTitle:TGLocalized(@"OnegramMusic.Title") message:reason delegate:nil cancelButtonTitle:TGLocalized(@"Common.OK") otherButtonTitles:nil] show];
}

static NSInteger OGTorrentManifestIndex(NSDictionary *item)
{
    return [[item[@"file"] stringByDeletingPathExtension] integerValue];
}

static NSString *OGTorrentTrackCoverPath(OGTorrentTrack *track)
{
    return [track.directory stringByAppendingPathComponent:[track.path.lastPathComponent.stringByDeletingPathExtension stringByAppendingPathExtension:@"jpg"]];
}

static bool OGTorrentStoreTrackCover(OGTorrentTrack *track)
{
    UIImage *cover = track.ownCover;
    NSString *path = OGTorrentTrackCoverPath(track);
    if (!cover || [[NSFileManager defaultManager] fileExistsAtPath:path]) return true;
    return [UIImageJPEGRepresentation(cover, 0.85) writeToFile:path atomically:YES];
}

static bool OGTorrentRecordSaved(OGTorrentTrack *track)
{
    NSString *manifestPath = [track.directory stringByAppendingPathComponent:@"album.plist"];
    NSDictionary *existing = [NSDictionary dictionaryWithContentsOfFile:manifestPath];
    NSString *file = track.path.lastPathComponent;
    NSMutableArray *items = [NSMutableArray array];
    NSArray *stored = [existing[@"tracks"] isKindOfClass:[NSArray class]] ? existing[@"tracks"] : nil;
    for (NSDictionary *item in stored)
        if ([item isKindOfClass:[NSDictionary class]] && [item[@"file"] isKindOfClass:[NSString class]] && ![item[@"file"] isEqualToString:file])
            [items addObject:item];
    NSMutableDictionary *entry = [@{@"name":track.title, @"file":file, @"size":@(track.length)} mutableCopy];
    if (track.releaseIdentifier > 0) entry[@"release"] = @(track.releaseIdentifier);
    if (track.albumTitle.length) entry[@"album"] = track.albumTitle;
    if (track.editionKey.length) entry[@"edition"] = track.editionKey;
    NSString *quality = track.quality;
    if (quality.length) entry[@"quality"] = quality;
    if (track.performer) entry[@"performer"] = track.performer;
    [items addObject:entry];
    [items sortUsingComparator:^NSComparisonResult(NSDictionary *left, NSDictionary *right) {
        NSInteger a = OGTorrentManifestIndex(left), b = OGTorrentManifestIndex(right);
        return a < b ? NSOrderedAscending : a > b ? NSOrderedDescending : NSOrderedSame;
    }];
    NSString *title = [existing[@"title"] isKindOfClass:[NSString class]] ? existing[@"title"] : track.albumTitle;
    NSString *coverPath = [track.directory stringByAppendingPathComponent:@"cover.jpg"];
    if (track.albumCover && ![[NSFileManager defaultManager] fileExistsAtPath:coverPath] && ![UIImageJPEGRepresentation(track.albumCover, 0.85) writeToFile:coverPath atomically:YES])
        return false;
    if (!OGTorrentStoreTrackCover(track))
        return false;
    return [@{@"title":title, @"tracks":items} writeToFile:manifestPath atomically:YES];
}

@implementation OGTorrentTrack

- (NSString *)formatLabel
{
    NSString *format = _path.pathExtension.uppercaseString;
    NSString *quality = self.quality;
    return quality.length ? [NSString stringWithFormat:@"%@ · %@", format, quality] : format;
}

- (double)readStreamInfo:(const uint8_t *)header length:(NSUInteger)length
{
    if (length < 42 || memcmp(header, "fLaC", 4) || (header[4] & 127) || header[5] || header[6] || header[7] != 34)
        return 0;
    unsigned hz = (header[18] << 12) | (header[19] << 4) | (header[20] >> 4);
    unsigned bits = (((header[20] & 1) << 4) | (header[21] >> 4)) + 1;
    if (!hz || bits < 4) return 0;
    uint64_t frames = header[21] & 15;
    for (int i = 22; i < 26; i++) frames = (frames << 8) | header[i];
    self.quality = [NSString stringWithFormat:@"%u/%g", bits, hz / 1000.0];
    return (double)frames / hz;
}

- (void)readLocalQuality
{
    if ([_path.pathExtension.lowercaseString isEqualToString:@"flac"]) {
        FILE *file = fopen(_path.fileSystemRepresentation, "rb");
        if (!file) return;
        uint8_t header[42];
        size_t length = fread(header, 1, sizeof(header), file);
        fclose(file);
        [self readStreamInfo:header length:length];
        return;
    }
    AudioFileID audio = NULL;
    if (AudioFileOpenURL((__bridge CFURLRef)[NSURL fileURLWithPath:_path], kAudioFileReadPermission, 0, &audio) != noErr) return;
    UInt32 bitrate = 0;
    UInt32 size = sizeof(bitrate);
    if (AudioFileGetProperty(audio, kAudioFilePropertyBitRate, &size, &bitrate) == noErr && bitrate)
        self.quality = [NSString stringWithFormat:@"%.0f kbps", bitrate / 1000.0];
    AudioFileClose(audio);
}

- (SSignal *)probeForDuration:(NSTimeInterval)duration
{
    if (!_transfer || _length <= 0) return [SSignal fail:TGLocalized(@"OnegramMusic.TransferError")];
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber) {
        OGMusicRequest *request = [[OGMusicRequest alloc] init];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            @autoreleasepool {
                NSUInteger bytes = (NSUInteger)MIN(_length, 192 * 1024);
                int64_t before = [_transfer receivedBytes];
                CFTimeInterval start = CACurrentMediaTime();
                NSData *data = [_transfer read:_offset length:bytes end:_offset + bytes request:request];
                double elapsed = MAX(0.05, CACurrentMediaTime() - start);
                if (request.cancelled) return;
                if (!data.length) {
                    [subscriber putError:TGLocalized(@"OnegramMusic.TransferError")];
                    return;
                }
                double seconds = [self readStreamInfo:data.bytes length:data.length];
                if (seconds <= 0) seconds = duration;
                double needed = seconds > 0 ? _length / seconds : 0;
                if (needed <= 0 && [_path.pathExtension.lowercaseString isEqualToString:@"mp3"])
                    needed = 40000;
                int64_t received = [_transfer receivedBytes] - before;
                double margin = needed > 0 ? MAX((int64_t)data.length, received) / elapsed / needed : 0;
                if (duration > 0 && fabs(seconds - duration) > MAX(3.0, duration * 0.025)) margin = 0;
                [subscriber putNext:@(margin)];
                [subscriber putCompletion];
            }
        });
        return [[SBlockDisposable alloc] initWithBlock:^{ request.cancelled = true; }];
    }];
}

- (NSString *)mime
{
    return OGMusicTypes()[_path.pathExtension.lowercaseString];
}

- (UIImage *)storedCover
{
    return _directory ? [UIImage imageWithContentsOfFile:OGTorrentTrackCoverPath(self)] : nil;
}

- (UIImage *)cover
{
    return self.ownCover ?: [self storedCover] ?: _albumCover;
}

- (NSString *)key
{
    return [NSString stringWithFormat:@"album:%@:%@", _path.stringByDeletingLastPathComponent.lastPathComponent, _path.lastPathComponent];
}

- (NSString *)releaseHash
{
    return _directory.lastPathComponent;
}

- (void)adoptCover:(UIImage *)cover
{
    if (!cover || self.ownCover == cover) return;
    self.ownCover = cover;
    dispatch_async(OGTorrentManifestQueue(), ^{
        NSFileManager *manager = [NSFileManager defaultManager];
        if (![manager fileExistsAtPath:self.savedPath] || [manager fileExistsAtPath:OGTorrentTrackCoverPath(self)]) return;
        if (!OGTorrentStoreTrackCover(self))
            TGLog(@"OnegramMusic: cannot store cover of %@", self.savedPath);
        else
            dispatch_async(dispatch_get_main_queue(), ^{ OGTorrentSavesChanged(); });
    });
}

- (SSignal *)artwork
{
    return [SSignal defer:^SSignal *{
        return [self currentArtwork];
    }];
}

- (SSignal *)currentArtwork
{
    UIImage *own = self.ownCover ?: [self storedCover];
    if (own) return [SSignal single:own];
    UIImage *albumCover = _albumCover;
    SSignal *fallback = albumCover ? [SSignal single:albumCover] : [SSignal fail:nil];
    SSignal *remote;
    SMulticastSignalManager *requests;
    @synchronized (self) {
        remote = _remoteArtwork;
        requests = _artworkRequests;
    }
    if (!remote) return fallback;
    __weak OGTorrentTrack *weakSelf = self;
    SSignal *shared = [requests multicastedSignalForKey:@"artwork" producer:^SSignal *{
        return [[remote take:1] onNext:^(UIImage *image) {
            [weakSelf adoptCover:image];
        }];
    }];
    return [shared catch:^SSignal *(__unused id error) {
        return fallback;
    }];
}

- (OGMediaFetchDescriptor *)descriptor
{
    if (!_transfer) return nil;
    OGMediaFetchDescriptor *descriptor = [[OGMediaFetchDescriptor alloc] init];
    descriptor.size = _length;
    descriptor.storePath = [_path stringByAppendingString:@".parts"];
    descriptor.mediaTypeTag = TGNetworkMediaTypeTagAudio;
    descriptor.preferredPartSize = 256 * 1024;
    descriptor.sourceFactory = ^id<OGMediaPartSource>{
        OGTorrentSource *source = [[OGTorrentSource alloc] init];
        source.track = self;
        source.requests = [NSMutableSet set];
        return source;
    };
    return descriptor;
}

- (SSignal *)download
{
    return [self downloadWithPriority:OGMediaFetchPriorityDownload];
}

- (SSignal *)downloadWithPriority:(OGMediaFetchPriority)priority
{
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber) {
        if ([[NSFileManager defaultManager] fileExistsAtPath:_path]) {
            [subscriber putNext:@1];
            [subscriber putCompletion];
            return nil;
        }
        if (!_transfer) {
            [subscriber putError:TGLocalized(@"OnegramMusic.TransferError")];
            return nil;
        }
        OGMediaFetchSession *session = [OGMediaFetchSession acquireSessionForDescriptor:self.descriptor];
        [session addPublishPath:_path];
        OGMediaFetchObserver *observer = [[OGMediaFetchObserver alloc] init];
        observer.progress = ^(float progress) { [subscriber putNext:@(MIN(0.999f, progress))]; };
        observer.completed = ^(NSString *path, __unused NSData *data) {
            if ([[NSFileManager defaultManager] fileExistsAtPath:_path]) {
                [subscriber putNext:@1];
                [subscriber putCompletion];
            } else [subscriber putError:TGLocalized(@"OnegramMusic.TransferError")];
        };
        observer.failed = ^{ [subscriber putError:TGLocalized(@"OnegramMusic.TransferError")]; };
        [session addObserver:observer];
        id demand = [session addDemandFrom:0 to:INT64_MAX priority:priority];
        return [[SBlockDisposable alloc] initWithBlock:^{
            [session removeObserver:observer];
            [session removeDemand:demand];
            [session relinquish];
        }];
    }];
}

- (NSString *)savedPath
{
    return [_directory stringByAppendingPathComponent:_path.lastPathComponent];
}

- (bool)saved
{
    return [[NSFileManager defaultManager] fileExistsAtPath:self.savedPath];
}

- (SSignal *)store
{
    NSString *target = self.savedPath;
    NSString *directory = _directory;
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber) {
        OGMusicRequest *token = [[OGMusicRequest alloc] init];
        SMetaDisposable *current = [[SMetaDisposable alloc] init];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            if (token.cancelled) return;
            NSError *error = nil;
            if (![[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:&error]) {
                [subscriber putError:error.localizedDescription];
                return;
            }
            [current setDisposable:[[self download] startWithNext:^(NSNumber *progress) {
                [subscriber putNext:progress];
            } error:^(NSString *reason) {
                [subscriber putError:reason];
            } completed:^{
                if (token.cancelled) return;
                NSFileManager *manager = [NSFileManager defaultManager];
                NSError *linkError = nil;
                if (![manager fileExistsAtPath:target] && ![manager linkItemAtPath:_path toPath:target error:&linkError]) {
                    [subscriber putError:linkError.localizedDescription];
                    return;
                }
                __block bool written = false;
                dispatch_sync(OGTorrentManifestQueue(), ^{
                    if (!self.quality.length) [self readLocalQuality];
                    written = OGTorrentRecordSaved(self);
                });
                if (written) [subscriber putCompletion];
                else [subscriber putError:TGLocalized(@"OnegramMusic.TransferError")];
            }]];
        });
        return [[SBlockDisposable alloc] initWithBlock:^{
            token.cancelled = true;
            [current dispose];
        }];
    }];
}

- (SSignal *)save
{
    NSString *key = self.savedPath;
    NSDictionary *active = OGTorrentTrackSaves()[key];
    if (active) return active[@"signal"];
    SSignal *progress = [[[self store] deliverOn:[SQueue mainQueue]] multicast];
    NSMutableDictionary *save = [@{@"signal":progress, @"progress":@0} mutableCopy];
    OGTorrentTrackSaves()[key] = save;
    if (!self.ownCover) [[self artwork] startWithNext:^(UIImage *image) {
        [self adoptCover:image];
    }];
    void (^finish)(void) = ^{
        if (OGTorrentTrackSaves()[key] == save) [OGTorrentTrackSaves() removeObjectForKey:key];
        OGTorrentSavesChanged();
    };
    save[@"keepAlive"] = [progress startWithNext:^(NSNumber *value) {
        int shown = (int)(100 * [save[@"progress"] doubleValue]);
        save[@"progress"] = value;
        if ((int)(100 * value.doubleValue) != shown)
            [[NSNotificationCenter defaultCenter] postNotificationName:OGTorrentAlbumSavesChanged object:self userInfo:@{@"progress": value}];
    } error:^(NSString *reason) {
        finish();
        OGTorrentShowSaveError(reason);
    } completed:finish];
    OGTorrentSavesChanged();
    return progress;
}

- (NSNumber *)saveProgress
{
    return OGTorrentTrackSaves()[self.savedPath][@"progress"];
}

- (NSDate *)savedDate
{
    NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:self.savedPath error:NULL];
    return attributes[NSFileCreationDate] ?: attributes[NSFileModificationDate];
}

- (void)removeSaved
{
    [self cancelSave];
    NSString *directory = _directory;
    NSString *file = _path.lastPathComponent;
    NSArray *paths = @[self.savedPath, OGTorrentTrackCoverPath(self)];
    dispatch_async(OGTorrentManifestQueue(), ^{
        NSFileManager *manager = [NSFileManager defaultManager];
        for (NSString *path in paths) {
            NSError *error = nil;
            if ([manager fileExistsAtPath:path] && ![manager removeItemAtPath:path error:&error])
                TGLog(@"OnegramMusic: cannot remove %@: %@", path, error);
        }
        NSString *manifestPath = [directory stringByAppendingPathComponent:@"album.plist"];
        NSDictionary *manifest = [NSDictionary dictionaryWithContentsOfFile:manifestPath];
        NSMutableArray *items = [NSMutableArray array];
        NSArray *stored = [manifest[@"tracks"] isKindOfClass:[NSArray class]] ? manifest[@"tracks"] : nil;
        for (NSDictionary *item in stored)
            if ([item isKindOfClass:[NSDictionary class]] && [item[@"file"] isKindOfClass:[NSString class]] && ![item[@"file"] isEqualToString:file])
                [items addObject:item];
        NSError *error = nil;
        if (manifest && !items.count) {
            if (![manager removeItemAtPath:directory error:&error])
                TGLog(@"OnegramMusic: cannot remove album %@: %@", directory, error);
        } else if (manifest) {
            NSMutableDictionary *updated = [manifest mutableCopy];
            updated[@"tracks"] = items;
            if (![updated writeToFile:manifestPath atomically:YES])
                TGLog(@"OnegramMusic: cannot update %@", manifestPath);
        }
        dispatch_async(dispatch_get_main_queue(), ^{ OGTorrentSavesChanged(); });
    });
}

- (void)cancelSave
{
    NSString *key = self.savedPath;
    NSDictionary *active = OGTorrentTrackSaves()[key];
    if (!active) return;
    [OGTorrentTrackSaves() removeObjectForKey:key];
    [active[@"keepAlive"] dispose];
    OGTorrentSavesChanged();
}

@end

@implementation OGTorrentAlbum
{
    NSArray *_files;
    NSString *_directory;
}

- (instancetype)initWithInfo:(NSData *)info hash:(NSData *)hash title:(NSString *)title cover:(UIImage *)cover connection:(OGMusicConnection *)connection peers:(OGTorrentPeerLookup)peers
{
    self = [super init];
    if (self) {
        OGTorrentTransfer *transfer = [[OGTorrentTransfer alloc] initWithInfo:info hash:hash connection:connection peers:peers];
        if (!transfer) return nil;
        const OGMusicTorrent *torrent = transfer.torrent;
        _directory = [OGMusicDirectory() stringByAppendingPathComponent:OGHex(torrent->hash, false)];
        NSString *cache = [OGTorrentAlbum cacheDirectoryForHash:hash];
        if (![[NSFileManager defaultManager] createDirectoryAtPath:cache withIntermediateDirectories:YES attributes:nil error:NULL]) return nil;
        static dispatch_once_t cleanup;
        dispatch_once(&cleanup, ^{ [OGMediaFetchSession removeStalePartialFilesInDirectories:@[OGMusicCache()]]; });
        _title = title;
        _cover = cover;
        NSMutableArray *tracks = [NSMutableArray array];
        NSMutableArray *files = [NSMutableArray array];
        for (unsigned i = 0; i < torrent->count; i++) {
            OGTorrentFile file = torrent->files[i];
            if (!file.length) continue;
            NSString *name = [[NSString alloc] initWithBytes:file.name.bytes length:file.name.length encoding:NSUTF8StringEncoding];
            if (!name) name = [[NSString alloc] initWithBytes:file.name.bytes length:file.name.length encoding:NSWindowsCP1251StringEncoding];
            NSString *ext = name.pathExtension.lowercaseString;
            bool playable = ext && OGMusicTypes()[ext] != nil;
            OGTorrentTrack *track = [[OGTorrentTrack alloc] init];
            track.index = i;
            track.transfer = transfer;
            track.albumCover = cover;
            track.directory = _directory;
            track.albumTitle = title;
            track.offset = file.offset;
            track.length = file.length;
            track.title = name.lastPathComponent.stringByDeletingPathExtension;
            NSString *filename = [NSString stringWithFormat:@"%u.%@", i, playable ? ext : @"bin"];
            NSString *saved = [_directory stringByAppendingPathComponent:filename];
            track.path = [[NSFileManager defaultManager] fileExistsAtPath:saved] ? saved : [cache stringByAppendingPathComponent:filename];
            [files addObject:track];
            if (playable) [tracks addObject:track];
        }
        _tracks = tracks;
        _files = files;
    }
    return self;
}

+ (NSString *)cacheDirectoryForHash:(NSData *)hash
{
    return [OGMusicCache() stringByAppendingPathComponent:OGHex(hash.bytes, false)];
}

- (OGTorrentTrack *)trackAtIndex:(NSUInteger)index
{
    for (OGTorrentTrack *track in _tracks)
        if (track.index == index) return track;
    return nil;
}

- (void)nameTrackAtIndex:(NSUInteger)index title:(NSString *)title performer:(NSString *)performer
{
    OGTorrentTrack *track = [self trackAtIndex:index];
    if (title.length) track.title = title;
    track.performer = performer;
}

- (void)keepTracksInOrder:(NSArray *)indexes
{
    NSMutableArray *kept = [NSMutableArray array];
    for (NSNumber *index in indexes) {
        OGTorrentTrack *track = [self trackAtIndex:index.unsignedIntegerValue];
        if (track && ![kept containsObject:track]) [kept addObject:track];
    }
    _tracks = kept;
}

- (void)setArtwork:(SSignal *)artwork ofTrackAtIndex:(NSUInteger)index
{
    OGTorrentTrack *track = [self trackAtIndex:index];
    @synchronized (track) {
        track.remoteArtwork = artwork;
        track.artworkRequests = [[SMulticastSignalManager alloc] init];
    }
}

- (void)saveTracksFrom:(NSUInteger)position done:(int64_t)done total:(int64_t)total subscriber:(SSubscriber *)subscriber disposable:(SMetaDisposable *)current
{
    while (position < _tracks.count && [_tracks[position] saved]) {
        done += [_tracks[position] length];
        position++;
    }
    if (position == _tracks.count) {
        [subscriber putNext:@1];
        [subscriber putCompletion];
        return;
    }
    OGTorrentTrack *track = _tracks[position];
    [current setDisposable:[[track save] startWithNext:^(NSNumber *progress) {
        [subscriber putNext:@((done + track.length * progress.doubleValue) / (double)MAX(total, (int64_t)1))];
    } error:^(NSString *reason) {
        [subscriber putError:reason];
    } completed:^{
        [self saveTracksFrom:position + 1 done:done + track.length total:total subscriber:subscriber disposable:current];
    }]];
}

- (void)save
{
    if (!activeSaves) activeSaves = [NSMutableDictionary dictionary];
    if (activeSaves[_directory]) return;
    SSignal *job = [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber) {
        SMetaDisposable *current = [[SMetaDisposable alloc] init];
        int64_t total = 0;
        for (OGTorrentTrack *track in _tracks) total += track.length;
        [self saveTracksFrom:0 done:0 total:total subscriber:subscriber disposable:current];
        return current;
    }];
    NSString *key = _directory;
    NSMutableDictionary *save = [@{@"progress":@0} mutableCopy];
    activeSaves[key] = save;
    void (^finish)(void) = ^{
        if (activeSaves[key] == save) [activeSaves removeObjectForKey:key];
        OGTorrentSavesChanged();
    };
    id<SDisposable> keepAlive = [[job startOn:[SQueue mainQueue]] startWithNext:^(NSNumber *value) {
        int shown = (int)(100 * [save[@"progress"] doubleValue]);
        save[@"progress"] = value;
        if ((int)(100 * value.doubleValue) != shown)
            [[NSNotificationCenter defaultCenter] postNotificationName:OGTorrentAlbumSavesChanged object:self userInfo:@{@"progress": value}];
    } error:^(__unused NSString *reason) {
        finish();
    } completed:finish];
    if (activeSaves[key] == save) save[@"keepAlive"] = keepAlive;
    OGTorrentSavesChanged();
}

- (NSNumber *)saveProgress
{
    return activeSaves[_directory][@"progress"];
}

- (void)cancelSave
{
    NSDictionary *active = activeSaves[_directory];
    [activeSaves removeObjectForKey:_directory];
    [active[@"keepAlive"] dispose];
    for (OGTorrentTrack *track in _tracks) [track cancelSave];
    OGTorrentSavesChanged();
}

+ (bool)savesPlayedTracks
{
    return [[NSUserDefaults standardUserDefaults] boolForKey:OGTorrentSavesPlayedKey];
}

+ (void)setSavesPlayedTracks:(bool)saves
{
    [[NSUserDefaults standardUserDefaults] setBool:saves forKey:OGTorrentSavesPlayedKey];
    OGTorrentSavesChanged();
}

+ (UIImage *)storedCoverForHash:(NSData *)hash file:(NSUInteger)file
{
    if (hash.length != 20) return nil;
    NSString *directory = [OGMusicDirectory() stringByAppendingPathComponent:OGHex(hash.bytes, false)];
    NSString *name = [NSString stringWithFormat:@"%lu.jpg", (unsigned long)file];
    return [UIImage imageWithContentsOfFile:[directory stringByAppendingPathComponent:name]];
}

+ (NSIndexSet *)savedFilesOfHash:(NSData *)hash
{
    NSMutableIndexSet *files = [NSMutableIndexSet indexSet];
    if (hash.length != 20) return files;
    NSString *directory = [OGMusicDirectory() stringByAppendingPathComponent:OGHex(hash.bytes, false)];
    NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
    for (NSString *name in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:directory error:NULL]) {
        NSString *stem = name.stringByDeletingPathExtension;
        if (stem.length && [stem rangeOfCharacterFromSet:digits.invertedSet].location == NSNotFound && OGMusicTypes()[name.pathExtension.lowercaseString])
            [files addIndex:(NSUInteger)stem.integerValue];
    }
    return files;
}

+ (NSArray *)downloads
{
    return [self downloadsMatching:nil];
}

+ (NSArray *)downloadsMatching:(bool (^)(NSString *title, NSString *artist))matches
{
    NSMutableArray *albums = [NSMutableArray array];
    NSFileManager *manager = [NSFileManager defaultManager];
    NSString *root = OGMusicDirectory();
    for (NSString *folder in [manager contentsOfDirectoryAtPath:root error:NULL]) {
        NSString *directory = [root stringByAppendingPathComponent:folder];
        NSDictionary *album = [NSDictionary dictionaryWithContentsOfFile:[directory stringByAppendingPathComponent:@"album.plist"]];
        if (!album) continue;
        NSMutableDictionary *groups = [NSMutableDictionary dictionary];
        for (NSDictionary *item in album[@"tracks"]) {
            if (matches && !matches(item[@"name"], item[@"performer"])) continue;
            NSString *title = [item[@"album"] isKindOfClass:[NSString class]] ? item[@"album"] : album[@"title"];
            NSString *edition = [item[@"edition"] isKindOfClass:[NSString class]] ? item[@"edition"] : nil;
            NSString *key = edition ?: title ?: folder;
            OGTorrentTrack *track = [[OGTorrentTrack alloc] init];
            track.title = item[@"name"];
            track.releaseIdentifier = [item[@"release"] integerValue];
            track.quality = [item[@"quality"] isKindOfClass:[NSString class]] ? item[@"quality"] : nil;
            track.performer = [item[@"performer"] isKindOfClass:[NSString class]] ? item[@"performer"] : nil;
            track.path = [directory stringByAppendingPathComponent:[item[@"file"] lastPathComponent]];
            track.index = (NSUInteger)[track.path.lastPathComponent.stringByDeletingPathExtension integerValue];
            track.directory = directory;
            track.albumTitle = title;
            track.editionKey = edition;
            track.length = [item[@"size"] longLongValue];
            if (track.mime && [manager fileExistsAtPath:track.path]) {
                if (!track.quality.length) [track readLocalQuality];
                NSMutableArray *tracks = groups[key];
                if (!tracks) {
                    tracks = [NSMutableArray array];
                    groups[key] = tracks;
                }
                [tracks addObject:track];
            }
        }
        for (NSArray *tracks in groups.allValues) {
            OGTorrentTrack *first = tracks.firstObject;
            OGTorrentAlbum *result = [[OGTorrentAlbum alloc] init];
            result->_directory = directory;
            result->_title = first.albumTitle;
            result->_tracks = tracks;
            UIImage *sharedCover = [UIImage imageWithContentsOfFile:[directory stringByAppendingPathComponent:@"cover.jpg"]];
            result->_cover = [first storedCover] ?: sharedCover;
            for (OGTorrentTrack *track in tracks) track.albumCover = sharedCover;
            [albums addObject:result];
        }
    }
    return albums;
}

@end

static NSString *OGMusicChatLibraryPath(void)
{
    return [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"OnegramMusicChats.plist"];
}

static NSMutableArray *OGMusicChatEntries(void)
{
    static NSMutableArray *entries;
    if (!entries) {
        entries = [NSMutableArray array];
        for (NSDictionary *entry in [NSArray arrayWithContentsOfFile:OGMusicChatLibraryPath()])
            if ([entry isKindOfClass:[NSDictionary class]] && [entry[@"document"] isKindOfClass:[NSData class]] && [entry[@"id"] isKindOfClass:[NSNumber class]])
                [entries addObject:entry];
    }
    return entries;
}

static void OGMusicChatEntriesChanged(void)
{
    NSString *path = OGMusicChatLibraryPath();
    NSError *error = nil;
    if (![[NSFileManager defaultManager] createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:&error])
        TGLog(@"OnegramMusic: cannot create %@: %@", path.stringByDeletingLastPathComponent, error);
    else if (![OGMusicChatEntries() writeToFile:path atomically:YES])
        TGLog(@"OnegramMusic: cannot write %@", path);
    dispatch_async(dispatch_get_main_queue(), ^{ OGTorrentSavesChanged(); });
}

@interface OGMusicChatTrack ()
@property (nonatomic, strong) TGDocumentMediaAttachment *document;
@property (nonatomic) int64_t peerId;
@property (nonatomic) int32_t messageId;
@property (nonatomic, strong) NSString *title;
@property (nonatomic, strong) NSString *performer;
@property (nonatomic) int32_t duration;
@property (nonatomic, strong) NSDate *added;
@end

@implementation OGMusicChatTrack

+ (NSArray *)stored
{
    __block NSArray *entries;
    dispatch_sync(OGTorrentManifestQueue(), ^{ entries = [OGMusicChatEntries() copy]; });
    NSMutableArray *tracks = [NSMutableArray array];
    for (NSDictionary *entry in entries) {
        OGMusicChatTrack *track = [self trackWithDocument:entry];
        if (track) [tracks addObject:track];
    }
    return tracks;
}

+ (instancetype)trackWithDocument:(NSDictionary *)stored
{
    if (![stored[@"document"] isKindOfClass:[NSData class]]) return nil;
    TGDocumentMediaAttachment *document = [NSKeyedUnarchiver unarchiveObjectWithData:stored[@"document"]];
    if (![document isKindOfClass:[TGDocumentMediaAttachment class]]) return nil;
    OGMusicChatTrack *track = [[OGMusicChatTrack alloc] init];
    track.document = document;
    track.peerId = [stored[@"peer"] longLongValue];
    track.messageId = [stored[@"message"] intValue];
    track.title = [stored[@"title"] isKindOfClass:[NSString class]] ? stored[@"title"] : document.fileName;
    track.performer = [stored[@"performer"] isKindOfClass:[NSString class]] ? stored[@"performer"] : nil;
    track.duration = [stored[@"duration"] intValue];
    track.added = [stored[@"added"] isKindOfClass:[NSDate class]] ? stored[@"added"] : [NSDate distantPast];
    return track;
}

+ (bool)keepsItem:(TGMusicPlayerItem *)item
{
    return [item.media isKindOfClass:[TGDocumentMediaAttachment class]] && ((TGDocumentMediaAttachment *)item.media).documentId != 0
        && [item.key isKindOfClass:[NSNumber class]] && item.conversationId != 0 && !item.isVoice && !item.isVideo;
}

+ (NSDictionary *)documentOfItem:(TGMusicPlayerItem *)item
{
    TGDocumentMediaAttachment *document = item.media;
    NSMutableDictionary *stored = [@{@"id": @(document.documentId), @"document": [NSKeyedArchiver archivedDataWithRootObject:document], @"peer": @(item.conversationId),
        @"message": @([(NSNumber *)item.key intValue]), @"duration": @(item.duration), @"added": [NSDate date]} mutableCopy];
    if (item.title.length) stored[@"title"] = item.title;
    if (item.performer.length) stored[@"performer"] = item.performer;
    return stored;
}

+ (void)recordItem:(TGMusicPlayerItem *)item
{
    if (item) [self recordItems:@[item]];
}

+ (void)recordItems:(NSArray *)items
{
    NSMutableArray *kept = [NSMutableArray array];
    for (TGMusicPlayerItem *item in items)
        if ([self keepsItem:item]) [kept addObject:item];
    if (!kept.count) return;
    dispatch_async(OGTorrentManifestQueue(), ^{
        NSMutableArray *entries = OGMusicChatEntries();
        NSMutableSet *identifiers = [NSMutableSet setWithArray:[entries valueForKey:@"id"]];
        NSUInteger count = entries.count;
        for (TGMusicPlayerItem *item in kept) {
            NSNumber *identifier = @(((TGDocumentMediaAttachment *)item.media).documentId);
            if ([identifiers containsObject:identifier]) continue;
            [identifiers addObject:identifier];
            [entries addObject:[self documentOfItem:item]];
        }
        if (entries.count != count) OGMusicChatEntriesChanged();
    });
}

- (TGMusicPlayerItem *)itemWithKey:(NSNumber *)key
{
    return [[TGMusicPlayerItem alloc] initWithKey:key media:_document peerId:_peerId author:nil date:0 performer:_performer title:_title duration:_duration];
}

+ (void)forget:(OGMusicChatTrack *)track
{
    NSNumber *identifier = @(track.document.documentId);
    dispatch_async(OGTorrentManifestQueue(), ^{
        NSMutableArray *entries = OGMusicChatEntries();
        NSUInteger index = [entries indexOfObjectPassingTest:^BOOL(NSDictionary *entry, __unused NSUInteger position, __unused BOOL *stop) {
            return [entry[@"id"] isEqual:identifier];
        }];
        if (index == NSNotFound) return;
        [entries removeObjectAtIndex:index];
        OGMusicChatEntriesChanged();
    });
}

@end
