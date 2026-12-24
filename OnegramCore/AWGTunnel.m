#import "AWGTunnel.h"
#include <pthread.h>
#import "AWGConfig.h"
#import "AWGHandshake.h"
#import "AWGReplayWindow.h"
#import "AWGCrypto.h"
#import "AWGIPStack.h"
#import "monocypher.h"
#import "OGCoreSupport.h"
#import "OGCoreSOCKS.h"
#import "OGCoreSocket.h"
#import "OGCoreTLSIdentity.h"
#import "OGMASQUEIdentity.h"

#include <sys/socket.h>
#include <sys/select.h>
#include <sys/time.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <arpa/inet.h>
#include <netdb.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <string.h>
#include <poll.h>
#include <sys/uio.h>

static BOOL awgReadFull(int fd, uint8_t *buf, size_t len);
static BOOL awgWriteFull(int fd, const uint8_t *buf, size_t len);

static const size_t kWGTagLen = 16;

static const NSTimeInterval kAWGClientDrainTimeout = 180.0;
static const time_t kAWGClientRequestTimeout = 30;
static const useconds_t kAWGSocketFailurePause = 20000;

enum { kAWGIPv4BoundInterface = 25, kAWGIPv6BoundInterface = 125 };

volatile uint32_t gAWGTxSent = 0, gAWGTxRetried = 0, gAWGTxDropped = 0;

static const NSUInteger kAWGSendBacklogCap = 262144;

int awg_grow_sockbuf(int fd, int opt, int want)
{
    for (int size = want; size >= 65536; size /= 2) {
        if (setsockopt(fd, SOL_SOCKET, opt, &size, sizeof(size)) == 0) {
            int got = 0; socklen_t len = sizeof(got);
            if (getsockopt(fd, SOL_SOCKET, opt, &got, &len) == 0) return got;
            return size;
        }
    }
    return 0;
}

static NSError *AWGTunnelMakeError(NSInteger code, NSString *description) {
    NSDictionary *info = [NSDictionary dictionaryWithObject:(description ? description : @"")
                                                     forKey:NSLocalizedDescriptionKey];
    return [NSError errorWithDomain:@"AWGTunnel" code:code userInfo:info];
}

static void AWGSetReceiveTimeout(int fd, time_t seconds) {
    struct timeval timeout = {seconds, 0};
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
}

static NSString *AWGHTTPRequestPath(NSString *target) {
    NSRange scheme = [target rangeOfString:@"://"];
    if (scheme.location == NSNotFound) return @"/";
    NSString *address = [target substringFromIndex:NSMaxRange(scheme)];
    NSRange fragment = [address rangeOfString:@"#"];
    if (fragment.location != NSNotFound) address = [address substringToIndex:fragment.location];
    NSRange start = [address rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"/?"]];
    if (start.location == NSNotFound) return @"/";
    NSString *path = [address substringFromIndex:start.location];
    return [path hasPrefix:@"/"] ? path : [@"/" stringByAppendingString:path];
}

static BOOL AWGPacketAwaitsAnswer(const uint8_t *packet, size_t length) {
    if (length < 20 || (packet[0] >> 4) != 4) return YES;
    size_t headerLength = (size_t)(packet[0] & 0x0f) * 4;
    if (packet[9] == IPPROTO_UDP)
        return length >= headerLength + 8 && packet[headerLength + 2] == 0 && packet[headerLength + 3] == 53;
    if (packet[9] != IPPROTO_TCP) return NO;
    if (headerLength < 20 || length < headerLength + 20) return YES;
    size_t totalLength = ((size_t)packet[2] << 8) | packet[3];
    size_t segmentHeaderLength = (size_t)(packet[headerLength + 12] >> 4) * 4;
    uint8_t flags = packet[headerLength + 13];
    return (flags & 0x03) != 0 || totalLength > headerLength + segmentHeaderLength;
}

static NSError *AWGTunnelStoppedError(void) {
    return AWGTunnelMakeError(12, @"The tunnel was stopped");
}

static const uint16_t kAWGMASQUEPort = 443;
static const char * const kAWGMASQUEServerName = "consumer-masque.cloudflareclient.com";
static const char * const kAWGMASQUEAuthority = "cloudflareaccess.com";
static const long kAWGMASQUECertificateLifetime = 86400;

@interface AWGUDPAssociation : NSObject <AWGUDPPortReceiver> {
    pthread_mutex_t _mutex;
    int _fd;
    struct sockaddr_in _client;
    BOOL _hasClient;
}
- (instancetype)initWithDescriptor:(int)fd;
- (BOOL)acceptsSender:(const struct sockaddr_in *)sender;
- (void)invalidate;
@end

@implementation AWGUDPAssociation

- (instancetype)initWithDescriptor:(int)fd {
    self = [super init];
    if (self) {
        pthread_mutex_init(&_mutex, NULL);
        _fd = fd;
    }
    return self;
}

- (void)dealloc {
    pthread_mutex_destroy(&_mutex);
    [super dealloc];
}

- (BOOL)acceptsSender:(const struct sockaddr_in *)sender {
    if (sender->sin_family != AF_INET || sender->sin_addr.s_addr != htonl(INADDR_LOOPBACK) || !sender->sin_port) return NO;
    pthread_mutex_lock(&_mutex);
    if (!_hasClient) {
        _client = *sender;
        _hasClient = YES;
    }
    BOOL accepted = _client.sin_port == sender->sin_port;
    pthread_mutex_unlock(&_mutex);
    return accepted;
}

- (void)invalidate {
    pthread_mutex_lock(&_mutex);
    _fd = -1;
    pthread_mutex_unlock(&_mutex);
}

- (void)ipStackDidReceiveUDPFromAddress:(uint32_t)address port:(uint16_t)port bytes:(const uint8_t *)bytes length:(size_t)length {
    uint8_t header[10] = {0, 0, 0, 1, 0, 0, 0, 0, (uint8_t)(port >> 8), (uint8_t)port};
    memcpy(header + 4, &address, 4);
    struct iovec parts[2];
    parts[0].iov_base = header;
    parts[0].iov_len = sizeof(header);
    parts[1].iov_base = (void *)bytes;
    parts[1].iov_len = length;
    struct msghdr message;
    memset(&message, 0, sizeof(message));
    message.msg_iov = parts;
    message.msg_iovlen = 2;
    pthread_mutex_lock(&_mutex);
    if (_fd >= 0 && _hasClient) {
        message.msg_name = &_client;
        message.msg_namelen = sizeof(_client);
        sendmsg(_fd, &message, 0);
    }
    pthread_mutex_unlock(&_mutex);
}

@end

@interface AWGHandshakeProbe : NSObject {
@public
    AWGConfig *config;
    AWGHandshake *handshake;
    NSMutableArray *earlier;
    int fd;
    BOOL owned;
    BOOL sent;
    BOOL resent;
    NSTimeInterval launchAt;
    NSTimeInterval sentAt;
    NSTimeInterval resentAt;
}
- (instancetype)initWithConfig:(AWGConfig *)candidate launchAt:(NSTimeInterval)time;
@end

@implementation AWGHandshakeProbe

- (instancetype)initWithConfig:(AWGConfig *)candidate launchAt:(NSTimeInterval)time {
    self = [super init];
    if (self) {
        config = [candidate retain];
        handshake = [[AWGHandshake alloc] initWithConfig:candidate];
        fd = -1;
        launchAt = time;
    }
    return self;
}

- (void)dealloc {
    if (owned && fd >= 0) close(fd);
    [config release];
    [handshake release];
    [earlier release];
    [super dealloc];
}

@end

typedef NS_ENUM(NSInteger, AWGProbePurpose) {
    AWGProbePurposeNone = 0,
    AWGProbePurposeRekey,
    AWGProbePurposeRoam
};

@interface AWGTunnel () {
    volatile AWGTunnelState _state;
    NSArray *_candidates;
    NSArray *_raceOutcomes;
    NSMutableArray *_probes;
    AWGProbePurpose _probePurpose;
    NSTimeInterval _probeDeadline;
    NSUInteger _roamRounds;
    NSUInteger _rekeyFailures;
    NSTimeInterval _nextRekeyAt;
    volatile BOOL _roamRequested;
    volatile BOOL _rekeyRequested;
    volatile BOOL _pathCut;
    volatile BOOL _mobileNetwork;
    unsigned _boundInterface;
    NSString *_masqueServerName;
    NSArray *(^_roamingCandidates)(AWGConfig *current);
    AWGConfig *_config;
    AWGHandshake *_handshake;
    AWGHandshake *_previousHandshake;
    NSTimeInterval _previousHandshakeRetiredAt;
    AWGIPStack *_ipStack;
    int _udpFd;
    uint16_t _socksPort;
    int _socksListenFd;
    NSThread *_readThread;
    volatile int _utunFd;
    NSThread *_socksThread;
    volatile BOOL _running;
    volatile BOOL _stopping;
    NSDate *_handshakeDate;
    uint64_t _bytesSent;
    uint64_t _bytesReceived;
    uint64_t _sendCounter;
    uint64_t _recvCounter;
    AWGReplayWindow _receiveWindow;
    AWGReplayWindow _previousReceiveWindow;
    NSRecursiveLock *_writeLock;
    NSMutableDictionary *_socksClients;
    volatile BOOL _awakeTimerActive;
    volatile BOOL _readLoopExited;
    volatile BOOL _socksLoopExited;
    volatile NSTimeInterval _lastRxAt;
    volatile NSTimeInterval _lastTxAt;
    NSTimeInterval _unansweredSince;
    pthread_mutex_t _trafficLock;
    uint64_t _transportBytesReceived;
    NSTimeInterval _lastLargeRxAt;
    NSTimeInterval _lastPayloadAt;
    uint64_t _transportBytesSent;
    volatile NSTimeInterval _connectedAt;
    OGMASQUEIdentity *_masqueIdentity;
    NSString *_masqueHost;
    BOOL (^_startCancelled)(void);
    uint16_t _masquePort;
    OGMASQUETransport _masqueTransport;
    OGMASQUEClient *_masque;
    volatile BOOL _masqueIdentityRejected;
    NSCondition *_masqueIdleCondition;
    BOOL _masqueLoopIdle;
}
- (BOOL)startCancelled;
- (void)wakeIdleMASQUELoop;
- (void)deliverTunnelPacket:(const uint8_t *)packet length:(size_t)length;
@end

static int AWGTunnelStartCancelled(void *context) {
    return [(AWGTunnel *)context startCancelled];
}

static void AWGTunnelMASQUEPacket(void *context, const uint8_t *packet, size_t length) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    [(AWGTunnel *)context deliverTunnelPacket:packet length:length];
    [(AWGTunnel *)context wakeIdleMASQUELoop];
    [pool drain];
}

@implementation AWGTunnel

- (void)resetCounters {
    _sendCounter = 0;
    _recvCounter = 0;
    pthread_mutex_lock(&_trafficLock);
    _unansweredSince = 0;
    pthread_mutex_unlock(&_trafficLock);
    memset(&_receiveWindow, 0, sizeof(_receiveWindow));
}

- (instancetype)initWithTunnelConfig:(AWGConfig *)config {
    self = [super init];
    if (self) {
        pthread_mutex_init(&_trafficLock, NULL);
        _config = [config retain];
        _startsSOCKSListener = YES;
        _utunFd = -1;
        _udpFd = -1;
        _socksListenFd = -1;
        _state = AWGTunnelStateIdle;
        _writeLock = [[NSRecursiveLock alloc] init];
        _masqueIdleCondition = [[NSCondition alloc] init];
        _socksClients = [[NSMutableDictionary alloc] init];
        [self resetCounters];
    }
    return self;
}

- (instancetype)initWithConfig:(AWGConfig *)config {
    return [self initWithConfigs:config ? [NSArray arrayWithObject:config] : [NSArray array]];
}

- (instancetype)initWithConfigs:(NSArray *)candidates {
    AWGConfig *first = candidates.count ? [candidates objectAtIndex:0] : nil;
    self = [self initWithTunnelConfig:first];
    if (self) {
        _candidates = [candidates copy];
        _handshake = [[AWGHandshake alloc] initWithConfig:first];
        _probes = [[NSMutableArray alloc] init];
    }
    return self;
}

- (instancetype)initWithMASQUEIdentity:(OGMASQUEIdentity *)identity transport:(OGMASQUETransport)transport {
    NSString *host = transport == OGMASQUETransportHTTP3 ? identity.endpointV4 : identity.endpointHTTP2V4;
    return [self initWithMASQUEIdentity:identity transport:transport host:host];
}

- (instancetype)initWithMASQUEIdentity:(OGMASQUEIdentity *)identity transport:(OGMASQUETransport)transport host:(NSString *)host {
    return [self initWithMASQUEIdentity:identity transport:transport host:host port:kAWGMASQUEPort];
}

- (instancetype)initWithMASQUEIdentity:(OGMASQUEIdentity *)identity transport:(OGMASQUETransport)transport host:(NSString *)host port:(uint16_t)port {
    return [self initWithMASQUEIdentity:identity transport:transport host:host port:port
                             serverName:[NSString stringWithUTF8String:kAWGMASQUEServerName]];
}

- (instancetype)initWithMASQUEIdentity:(OGMASQUEIdentity *)identity transport:(OGMASQUETransport)transport host:(NSString *)host port:(uint16_t)port serverName:(NSString *)serverName {
    AWGConfig *config = [[[AWGConfig alloc] init] autorelease];
    config.label = transport == OGMASQUETransportHTTP3 ? @"Cloudflare WARP MASQUE HTTP/3" : @"Cloudflare WARP MASQUE HTTP/2";
    NSString *displayHost = [host rangeOfString:@":"].location == NSNotFound ? host : [NSString stringWithFormat:@"[%@]", host];
    config.peerEndpoint = [NSString stringWithFormat:@"%@:%u", displayHost, (unsigned)port];
    config.ipv4Address = [identity.ipv4Address stringByAppendingString:@"/32"];
    if ([identity.ipv6Address length] > 0) config.ipv6Address = [identity.ipv6Address stringByAppendingString:@"/128"];
    config.dnsServers = @"1.1.1.1, 1.0.0.1";
    config.mtu = 1280;
    self = [self initWithTunnelConfig:config];
    if (self) {
        _masqueIdentity = [identity retain];
        _masqueHost = [host copy];
        _masquePort = port;
        _masqueTransport = transport;
        _masqueServerName = [serverName length] ? [serverName copy] : [[NSString alloc] initWithUTF8String:kAWGMASQUEServerName];
    }
    return self;
}

- (void)dealloc {
    [self stop];
    [_config release];
    [_handshake release];
    [_previousHandshake release];
    [_ipStack release];
    [_readThread release];
    [_socksThread release];
    [_handshakeDate release];
    [_writeLock release];
    [_masqueIdleCondition release];
    [_socksClients release];
    [_masqueIdentity release];
    pthread_mutex_destroy(&_trafficLock);
    [_masqueHost release];
    [_masqueServerName release];
    [_candidates release];
    [_raceOutcomes release];
    [_probes release];
    [_roamingCandidates release];
    [super dealloc];
}


- (BOOL)startCancelled {
    return _startCancelled && _startCancelled();
}

- (BOOL)startWithError:(NSError **)error cancelled:(BOOL (^)(void))cancelled {
    _startCancelled = cancelled;
    BOOL result = [self startWithError:error];
    _startCancelled = nil;
    return result;
}

- (BOOL)startWithError:(NSError **)error {
    if (_state == AWGTunnelStateConnecting || _state == AWGTunnelStateConnected) {
        return YES;
    }
    _stopping = NO;
    [_handshake reset];
    _state = AWGTunnelStateConnecting;
    [self notifyState];

    NSError *localError = nil;
    BOOL ok;
    if (_masqueIdentity) {
        DLog(@"[MASQUE] connecting to %@", [self pathName]);
        ok = [self connectMASQUEWithError:&localError];
        if (!ok && ![self startCancelled]) DLog(@"[MASQUE] %@ failed: %@", [self pathName], [localError localizedDescription]);
    } else {
        DLog(@"[AWG] racing %lu endpoint(s) (%@)", (unsigned long)_candidates.count, _config.label);
        ok = [self raceCandidatesWithError:&localError];
        if (!ok) DLog(@"[AWG] no endpoint answered: %@", [localError localizedDescription]);
    }
    if (ok) {
        [_ipStack release];
        _ipStack = [[AWGIPStack alloc] initWithTunnel:self
                                            localIPv4:_config.ipv4Address
                                            localIPv6:_config.ipv6Address];
        for (NSString *raw in [_config.dnsServers componentsSeparatedByString:@","]) {
            NSString *candidate = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            struct in_addr probe;
            if ([candidate length] && inet_pton(AF_INET, [candidate UTF8String], &probe) == 1) {
                _ipStack.dnsServerIPv4 = candidate;
                break;
            }
        }
        _ipStack.tunnelMTU = _config.mtu >= 576 && _config.mtu <= 1500 ? _config.mtu : 1280;
        DLog(@"[AWG] tunnel DNS server: %@, MTU %lu", _ipStack.dnsServerIPv4, (unsigned long)_ipStack.tunnelMTU);
        if (_startsSOCKSListener) ok = [self startSOCKS5ProxyWithError:&localError];
    }
    [_writeLock lock];
    if (ok && _stopping) {
        ok = NO;
        localError = AWGTunnelStoppedError();
    }
    if (ok) {
        _state = AWGTunnelStateConnected;
        [_handshakeDate release];
        _handshakeDate = [[NSDate date] retain];
        _connectedAt = [NSDate timeIntervalSinceReferenceDate];
    }
    [_writeLock unlock];
    if (ok) {
        [self notifyState];
    } else {
        _state = AWGTunnelStateFailed;
        [self notifyState];
        if (error) *error = localError;
    }
    return ok;
}

- (BOOL)connectMASQUEWithError:(NSError **)error {
    NSData *privateKey = _masqueIdentity.privateKey;
    NSData *peerPublicKey = _masqueIdentity.peerPublicKey;
    struct evp_pkey_st *key = OGCoreTLSIdentityLoadKey([privateKey bytes], [privateKey length]);
    size_t certificateLength = 0;
    uint8_t *certificate = key ? OGCoreTLSIdentityCreateCertificate(key, kAWGMASQUECertificateLifetime, &certificateLength) : NULL;
    if (!certificate) {
        OGCoreTLSIdentityReleaseKey(key);
        _masqueIdentityRejected = YES;
        if (error) *error = AWGTunnelMakeError(8, @"The saved MASQUE key is unusable");
        return NO;
    }
    OGMASQUEOptions options;
    memset(&options, 0, sizeof(options));
    options.connectSeconds = self.connectSeconds;
    options.transport = _masqueTransport;
    options.host = [_masqueHost UTF8String];
    options.port = _masquePort;
    options.serverName = [_masqueServerName UTF8String];
    options.authority = kAWGMASQUEAuthority;
    options.clientKey = key;
    options.clientCertificate = certificate;
    options.clientCertificateLength = certificateLength;
    options.peerPublicKey = [peerPublicKey bytes];
    options.peerPublicKeyLength = [peerPublicKey length];
    options.cancelled = AWGTunnelStartCancelled;
    options.handler = AWGTunnelMASQUEPacket;
    options.context = self;
    OGMASQUEFailure failure = OGMASQUEFailureNone;
    char reason[256];
    OGMASQUEClient *client = OGMASQUEClientCreate(&options, &failure, reason, sizeof(reason));
    free(certificate);
    OGCoreTLSIdentityReleaseKey(key);
    if (!client) {
        if (failure == OGMASQUEFailureRejected) _masqueIdentityRejected = YES;
        if (error) *error = AWGTunnelMakeError(9, [NSString stringWithUTF8String:reason]);
        return NO;
    }
    size_t packetLimit = OGMASQUEClientPacketLimit(client);
    [_writeLock lock];
    BOOL stopped = _stopping;
    if (!stopped) _masque = client;
    [_writeLock unlock];
    if (stopped) {
        OGMASQUEClientClose(client);
        if (error) *error = AWGTunnelStoppedError();
        return NO;
    }
    _config.mtu = MIN((size_t)1280, packetLimit);
    DLog(@"[MASQUE] %@ is up, packets up to %lu bytes", [self pathName], (unsigned long)packetLimit);
    [self startReadThread];
    return YES;
}

- (NSString *)pathName {
    if (!_masqueIdentity) return _config.peerEndpoint;
    return [NSString stringWithFormat:@"MASQUE %@ %@ (%@)", _masqueTransport == OGMASQUETransportHTTP3 ? @"HTTP/3" : @"HTTP/2",
            _config.peerEndpoint, _masqueServerName];
}

- (BOOL)masqueIdentityRejected {
    return _masqueIdentityRejected;
}

- (void)startAwakeTimer {
    _awakeTimerActive = _keepRadioAwake ? YES : NO;
}

- (void)stopAwakeTimer {
    _awakeTimerActive = NO;
}

- (void)stop {
    [self stopAwakeTimer];
    [_writeLock lock];
    _stopping = YES;
    _running = NO;
    if (_udpFd >= 0) shutdown(_udpFd, SHUT_RDWR);
    if (_socksListenFd >= 0) shutdown(_socksListenFd, SHUT_RDWR);
    NSThread *readThread = [[_readThread retain] autorelease];
    NSThread *socksThread = [[_socksThread retain] autorelease];
    [_writeLock unlock];
    @synchronized(_socksClients) {
        for (NSNumber *fd in [_socksClients allValues]) shutdown([fd intValue], SHUT_RDWR);
    }

    NSThread *current = [NSThread currentThread];
    for (int i = 0; i < 250; i++) {
        BOOL readDone = !readThread || readThread == current || _readLoopExited;
        BOOL socksDone = !socksThread || socksThread == current || _socksLoopExited;
        if (readDone && socksDone) break;
        usleep(10000);
    }

    [_writeLock lock];
    if (_udpFd >= 0) close(_udpFd);
    if (_socksListenFd >= 0) close(_socksListenFd);
    _udpFd = -1;
    _socksListenFd = -1;
    OGMASQUEClient *masque = _masque;
    _masque = NULL;
    [_readThread release];
    _readThread = nil;
    [_socksThread release];
    _socksThread = nil;
    [_writeLock unlock];
    OGMASQUEClientClose(masque);

    _state = AWGTunnelStateIdle;
    [self notifyState];
}

- (void)rotateKeys {
    if (_masqueIdentity) return;
    _rekeyRequested = YES;
}

- (BOOL)roam {
    if (_masqueIdentity || !_running || _stopping) return NO;
    _roamRequested = YES;
    return YES;
}

- (AWGConfig *)config {
    [_writeLock lock];
    AWGConfig *config = [[_config retain] autorelease];
    [_writeLock unlock];
    return config;
}

- (NSArray *)raceOutcomes {
    [_writeLock lock];
    NSArray *outcomes = [[_raceOutcomes retain] autorelease];
    [_writeLock unlock];
    return outcomes;
}

- (BOOL)pathCut {
    return _pathCut;
}

- (BOOL)canRoam {
    return !_masqueIdentity;
}

- (NSArray *(^)(AWGConfig *))roamingCandidates {
    @synchronized(self) {
        return [[_roamingCandidates retain] autorelease];
    }
}

- (void)setRoamingCandidates:(NSArray *(^)(AWGConfig *))roamingCandidates {
    NSArray *(^copied)(AWGConfig *) = [roamingCandidates copy];
    @synchronized(self) {
        [_roamingCandidates release];
        _roamingCandidates = copied;
    }
}

- (NSTimeInterval)lastPayloadAt {
    pthread_mutex_lock(&_trafficLock);
    NSTimeInterval value = _lastPayloadAt;
    pthread_mutex_unlock(&_trafficLock);
    return value;
}

- (NSTimeInterval)lastDataAt {
    return _lastRxAt;
}

static const uint64_t kAWGConfirmedTrafficBytes = 64 * 1024;
static const size_t kAWGLargePacketBytes = 1000;

- (void)getReceivedBytes:(uint64_t *)received sentBytes:(uint64_t *)sent {
    pthread_mutex_lock(&_trafficLock);
    if (received) *received = _transportBytesReceived;
    if (sent) *sent = _transportBytesSent;
    pthread_mutex_unlock(&_trafficLock);
}

- (BOOL)trafficConfirmed {
    uint64_t received = 0;
    [self getReceivedBytes:&received sentBytes:NULL];
    return received >= kAWGConfirmedTrafficBytes;
}

- (NSUInteger)recentRttMilliseconds {
    return _ipStack.recentRttMilliseconds;
}

- (NSTimeInterval)unansweredSince {
    pthread_mutex_lock(&_trafficLock);
    NSTimeInterval since = _unansweredSince;
    pthread_mutex_unlock(&_trafficLock);
    return since;
}

- (BOOL)waitingForReply {
    NSTimeInterval since = [self unansweredSince];
    return since > 0 && [NSDate timeIntervalSinceReferenceDate] - since >= 5.0;
}

- (NSTimeInterval)handshakeAge {
    if (_masqueIdentity) {
        NSTimeInterval last = MAX(_lastRxAt, _connectedAt);
        return last > 0 ? [NSDate timeIntervalSinceReferenceDate] - last : 0;
    }
    [_writeLock lock];
    NSTimeInterval age = _handshakeDate ? -[_handshakeDate timeIntervalSinceNow] : 0;
    [_writeLock unlock];
    return age;
}


- (int)openSocketForEndpoint:(NSString *)endpoint error:(NSError **)error {
    if (!endpoint) {
        if (error) *error = AWGTunnelMakeError(1, @"No endpoint configured");
        return -1;
    }

    NSString *host = nil;
    NSString *portStr = nil;
    if ([endpoint hasPrefix:@"["]) {
        NSRange closeBracket = [endpoint rangeOfString:@"]:"];
        if (closeBracket.location != NSNotFound) {
            host = [endpoint substringWithRange:NSMakeRange(1, closeBracket.location - 1)];
            portStr = [endpoint substringFromIndex:closeBracket.location + 2];
        }
    } else {
        NSRange colon = [endpoint rangeOfString:@":" options:NSBackwardsSearch];
        if (colon.location != NSNotFound) {
            host = [endpoint substringToIndex:colon.location];
            portStr = [endpoint substringFromIndex:colon.location + 1];
        }
    }
    if (!host.length || !portStr.length ||
        [portStr rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet]].location != NSNotFound ||
        [portStr integerValue] < 1 || [portStr integerValue] > 65535) {
        if (error) *error = AWGTunnelMakeError(2, @"Bad endpoint format");
        return -1;
    }

    OGCoreSocketAddress addresses[OGCoreSocketAddressLimit];
    OGCoreConnectFailure resolveFailure = OGCoreConnectOK;
    const char *endpointHost = [host UTF8String];
    int addressCount = OGCoreSocketResolve(endpointHost, (unsigned short)[portStr integerValue], 5.0, addresses, OGCoreSocketAddressLimit, &resolveFailure);
    if (!addressCount) {
        if (error) *error = AWGTunnelMakeError(3, resolveFailure == OGCoreConnectResolveTimedOut ? @"DNS timed out" : @"DNS failed");
        return -1;
    }
    OGCoreSocketOrderAddresses(addresses, addressCount, OGCoreSocketPreferredFamily(endpointHost) ?: AF_INET);
    OGCoreSocketAddress *res = &addresses[0];

    int fd = socket(res->storage.ss_family, SOCK_DGRAM, IPPROTO_UDP);
    if (fd < 0 || fd >= FD_SETSIZE) {
        if (fd >= 0) close(fd);
        if (error) *error = AWGTunnelMakeError(4, @"socket() failed");
        return -1;
    }

    int flags = fcntl(fd, F_GETFL, 0);
    if (flags < 0 || fcntl(fd, F_SETFL, flags | O_NONBLOCK) < 0 || OGCoreSocketPrepare(fd) < 0) {
        close(fd);
        if (error) *error = AWGTunnelMakeError(4, @"Unable to prepare UDP socket");
        return -1;
    }

    int rcvbuf = awg_grow_sockbuf(fd, SO_RCVBUF, 2097152);
    int sndbuf = awg_grow_sockbuf(fd, SO_SNDBUF, 2097152);
    DLog(@"[AWG] буфер сокета %@: приём %d, отправка %d", endpoint, rcvbuf, sndbuf);
    [self bindDescriptor:fd];

    if (connect(fd, (struct sockaddr *)&res->storage, res->length) != 0) {
        if (error) *error = AWGTunnelMakeError(4, [NSString stringWithFormat:@"UDP connect failed: %s", strerror(errno)]);
        close(fd);
        return -1;
    }
    return fd;
}

typedef struct {
    NSTimeInterval handshake;
    NSTimeInterval resend;
    NSTimeInterval silent;
    NSTimeInterval unconfirmedUnanswered;
    NSTimeInterval unconfirmedUndelivered;
    NSTimeInterval roam;
    NSTimeInterval dead;
} AWGTunnelTiming;

static const AWGTunnelTiming kAWGWiFiTiming = {5.0, 2.5, 2.0, 8.0, 12.0, 8.0, 20.0};
static const AWGTunnelTiming kAWGMobileTiming = {8.0, 3.5, 3.5, 15.0, 20.0, 15.0, 30.0};
static const NSTimeInterval kAWGProbeStagger = 0.5;
static const NSTimeInterval kAWGRaceFirstResend = 1.5;
static const NSTimeInterval kAWGRaceResend = 4.0;
static const NSUInteger kAWGRoamRounds = 3;

- (BOOL)sendInitiation:(AWGHandshake *)handshake fd:(int)fd error:(NSError **)error {
    NSArray *datagrams = [handshake buildInitiationDatagrams];
    if (datagrams.count == 0) {
        if (error) *error = AWGTunnelMakeError(5, @"Failed to build initiation");
        return NO;
    }

    NSUInteger idx = 0;
    for (NSData *packet in datagrams) {
        if (OGCoreSocketSend(fd, packet.bytes, packet.length) < 0) {
            if (error) *error = AWGTunnelMakeError(6, [NSString stringWithFormat:@"send() failed: %s", strerror(errno)]);
            return NO;
        }
        _bytesSent += packet.length;
        idx++;

        if (idx < datagrams.count) usleep(2000);
    }
    return YES;
}

- (BOOL)launchProbe:(AWGHandshakeProbe *)probe at:(NSTimeInterval)now error:(NSError **)error {
    probe->sent = YES;
    probe->sentAt = now;
    probe->resentAt = now;
    [probe->earlier removeAllObjects];
    if (probe->owned) {
        probe->fd = [self openSocketForEndpoint:probe->config.peerEndpoint error:error];
        if (probe->fd < 0) return NO;
    }
    [probe->handshake reset];
    if (![self sendInitiation:probe->handshake fd:probe->fd error:error]) return NO;
    DLog(@"[AWG] handshake sent to %@", probe->config.peerEndpoint);
    return YES;
}

- (void)resendProbe:(AWGHandshakeProbe *)probe {
    probe->resent = YES;
    probe->resentAt = [NSDate timeIntervalSinceReferenceDate];
    if (probe->handshake.state == AWGHandshakeStateInitSent) {
        if (!probe->earlier) probe->earlier = [[NSMutableArray alloc] init];
        [probe->earlier addObject:probe->handshake];
        [probe->handshake release];
        probe->handshake = [[AWGHandshake alloc] initWithConfig:probe->config];
    }
    [probe->handshake reset];
    if ([self sendInitiation:probe->handshake fd:probe->fd error:NULL])
        DLog(@"[AWG] no handshake response from %@ yet, sending a fresh initiation", probe->config.peerEndpoint);
}

- (BOOL)probe:(AWGHandshakeProbe *)probe acceptsBytes:(const uint8_t *)bytes length:(size_t)length {
    if (!probe->sent || length != probe->config.s2 + kAWGResponseLength) return NO;
    NSData *packet = [[NSData alloc] initWithBytes:bytes length:length];
    BOOL accepted = [probe->handshake processResponse:packet error:NULL];
    for (NSUInteger i = 0; !accepted && i < probe->earlier.count; ++i) {
        AWGHandshake *previous = [probe->earlier objectAtIndex:i];
        if (![previous processResponse:packet error:NULL]) continue;
        [previous retain];
        [probe->handshake release];
        probe->handshake = previous;
        accepted = YES;
    }
    if (accepted) [probe->earlier removeAllObjects];
    [packet release];
    return accepted;
}

- (BOOL)raceCandidatesWithError:(NSError **)error {
    NSUInteger count = _candidates.count;
    if (!count) {
        if (error) *error = AWGTunnelMakeError(1, @"No endpoint configured");
        return NO;
    }
    NSTimeInterval start = [NSDate timeIntervalSinceReferenceDate];
    const AWGTunnelTiming *timing = [self timing];
    NSTimeInterval budget = self.connectSeconds >= 3 ? self.connectSeconds : timing->handshake;
    NSMutableArray *probes = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger i = 0; i < count; ++i) {
        AWGHandshakeProbe *probe = [[AWGHandshakeProbe alloc] initWithConfig:[_candidates objectAtIndex:i] launchAt:start + i * kAWGProbeStagger];
        probe->owned = YES;
        [probes addObject:probe];
        [probe release];
    }
    NSTimeInterval deadline = start + budget + (count - 1) * kAWGProbeStagger;
    NSTimeInterval resendDelay = MIN(MAX(timing->resend, kAWGRaceResend), budget * 0.5);
    AWGHandshakeProbe *winner = nil;
    NSError *lastError = nil;
    uint8_t buf[4096];
    while (!_stopping && !winner) {
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (now >= deadline || [self startCancelled]) break;
        struct pollfd items[64];
        AWGHandshakeProbe *owners[64];
        nfds_t ready = 0;
        NSUInteger pending = 0;
        for (AWGHandshakeProbe *probe in probes) {
            if (!probe->sent && now >= probe->launchAt) {
                NSError *launchError = nil;
                if (![self launchProbe:probe at:now error:&launchError]) {
                    DLog(@"[AWG] %@ unusable: %@", probe->config.peerEndpoint, [launchError localizedDescription]);
                    if (launchError) lastError = launchError;
                    if (probe->fd >= 0) close(probe->fd);
                    probe->fd = -1;
                }
            } else if (probe->sent && probe->fd >= 0 && now - probe->resentAt >= (probe->resent ? resendDelay : MIN(kAWGRaceFirstResend, resendDelay))) {
                [self resendProbe:probe];
            }
            if (!probe->sent) ++pending;
            if (probe->sent && probe->fd >= 0 && ready < 64) {
                items[ready].fd = probe->fd;
                items[ready].events = POLLIN;
                items[ready].revents = 0;
                owners[ready++] = probe;
            }
        }
        if (!ready && !pending) break;
        int rc = poll(items, ready, 50);
        if (rc <= 0) continue;
        for (nfds_t i = 0; i < ready && !winner; ++i) {
            if (!(items[i].revents & (POLLIN | POLLERR))) continue;
            for (;;) {
                ssize_t n = recv(items[i].fd, buf, sizeof(buf), 0);
                if (n <= 0) break;
                _bytesReceived += n;
                if ([self probe:owners[i] acceptsBytes:buf length:(size_t)n]) {
                    winner = owners[i];
                    break;
                }
            }
        }
    }
    NSTimeInterval decided = [NSDate timeIntervalSinceReferenceDate];
    BOOL cancelled = !winner && (_stopping || [self startCancelled]);
    NSMutableArray *outcomes = [NSMutableArray arrayWithCapacity:count];
    for (AWGHandshakeProbe *probe in probes) {
        NSInteger outcome = 0;
        if (probe == winner) outcome = 1;
        else if (probe->sent && (probe->fd < 0 || (!winner && (!cancelled || probe->resent)) || decided - probe->sentAt >= timing->silent)) outcome = -1;
        else if (probe->sent && cancelled) outcome = -2;
        [outcomes addObject:[NSNumber numberWithInteger:outcome]];
    }
    [_writeLock lock];
    [_raceOutcomes release];
    _raceOutcomes = [outcomes copy];
    [_writeLock unlock];
    if (!winner) {
        BOOL usable = NO;
        for (AWGHandshakeProbe *probe in probes) usable = usable || probe->fd >= 0;
        if (error) *error = lastError && !usable ? lastError : AWGTunnelMakeError(7, @"Handshake timeout");
        return NO;
    }
    [_writeLock lock];
    if (_stopping) {
        [_writeLock unlock];
        if (error) *error = AWGTunnelStoppedError();
        return NO;
    }
    _udpFd = winner->fd;
    winner->fd = -1;
    [_handshake release];
    _handshake = [winner->handshake retain];
    if (winner->config != _config) {
        [_config release];
        _config = [winner->config retain];
    }
    [_handshakeDate release];
    _handshakeDate = [[NSDate date] retain];
    [self resetCounters];
    [_writeLock unlock];
    DLog(@"[AWG] %@ answered first in %.2fs", _config.peerEndpoint, decided - start);
    if (!_readThread) [self startReadThread];
    return YES;
}

- (void)cancelProbes {
    [_probes removeAllObjects];
    _probePurpose = AWGProbePurposeNone;
}

- (void)beginRekeyAt:(NSTimeInterval)now {
    [self cancelProbes];
    AWGHandshakeProbe *probe = [[AWGHandshakeProbe alloc] initWithConfig:_config launchAt:now];
    probe->fd = _udpFd;
    [_probes addObject:probe];
    [probe release];
    _probePurpose = AWGProbePurposeRekey;
    _probeDeadline = now + [self timing]->handshake;
    DLog(@"[AWG] session is %.0fs old — rekeying", self.handshakeAge);
}

- (void)beginRoamAt:(NSTimeInterval)now {
    [self cancelProbes];
    NSMutableArray *configs = [NSMutableArray arrayWithObject:_config];
    NSArray *(^provider)(AWGConfig *) = [[self.roamingCandidates retain] autorelease];
    NSArray *extra = provider ? provider(_config) : nil;
    for (AWGConfig *candidate in extra) {
        BOOL known = NO;
        for (AWGConfig *existing in configs) known = known || [existing.peerEndpoint isEqualToString:candidate.peerEndpoint];
        if (!known && candidate.peerEndpoint.length) [configs addObject:candidate];
    }
    NSUInteger index = 0;
    for (AWGConfig *candidate in configs) {
        AWGHandshakeProbe *probe = [[AWGHandshakeProbe alloc] initWithConfig:candidate launchAt:now + index++ * kAWGProbeStagger];
        probe->owned = YES;
        [_probes addObject:probe];
        [probe release];
    }
    _probePurpose = AWGProbePurposeRoam;
    _probeDeadline = now + [self timing]->handshake + (configs.count - 1) * kAWGProbeStagger;
    DLog(@"[AWG] roaming from %@, trying %lu path(s) while the current session stays up",
         _config.peerEndpoint, (unsigned long)configs.count);
}

- (void)completeProbe:(AWGHandshakeProbe *)winner {
    AWGProbePurpose purpose = _probePurpose;
    int oldFd = -1;
    [_writeLock lock];
    if (_stopping || !_running) {
        [_writeLock unlock];
        [self cancelProbes];
        return;
    }
    BOOL recovered = _state != AWGTunnelStateConnected;
    if (winner->owned) {
        oldFd = _udpFd;
        _udpFd = winner->fd;
        winner->fd = -1;
    }
    [_previousHandshake release];
    _previousHandshake = winner->owned ? nil : _handshake;
    if (winner->owned) [_handshake release];
    _previousHandshakeRetiredAt = [NSDate timeIntervalSinceReferenceDate];
    _handshake = [winner->handshake retain];
    BOOL moved = winner->config != _config;
    if (moved) {
        [_config release];
        _config = [winner->config retain];
    }
    _previousReceiveWindow = _receiveWindow;
    _state = AWGTunnelStateConnected;
    [_handshakeDate release];
    _handshakeDate = [[NSDate date] retain];
    [self resetCounters];
    [self encryptAndSendLocked:[NSData data]];
    AWGConfig *config = [[_config retain] autorelease];
    [_writeLock unlock];
    if (oldFd >= 0) close(oldFd);
    [self cancelProbes];
    _rekeyFailures = 0;
    _nextRekeyAt = 0;
    _roamRounds = 0;
    if (recovered) [self notifyState];
    if (purpose == AWGProbePurposeRoam) {
        DLog(@"[AWG] moved to %@ without dropping connections", config.peerEndpoint);
        id<AWGTunnelDelegate> delegate = self.delegate;
        if ([delegate respondsToSelector:@selector(tunnel:didRoamToConfig:)]) [delegate tunnel:self didRoamToConfig:config];
    } else {
        DLog(@"[AWG] rekeyed (confirmed with keepalive, retaining previous session for 30s grace period)");
    }
}

- (void)failProbesAt:(NSTimeInterval)now {
    AWGProbePurpose purpose = _probePurpose;
    [self cancelProbes];
    if (purpose == AWGProbePurposeRekey) {
        ++_rekeyFailures;
        _nextRekeyAt = now + MIN(60.0, 2.0 * (1 << MIN(_rekeyFailures, 5)));
        DLog(@"[AWG] rekey failed %lu time(s), keeping the current session", (unsigned long)_rekeyFailures);
        if (_rekeyFailures >= 3) [self beginRoamAt:now];
        return;
    }
    if (purpose != AWGProbePurposeRoam) return;
    if (++_roamRounds < kAWGRoamRounds) {
        [self beginRoamAt:now];
        return;
    }
    DLog(@"[AWG] no path answered after %lu roaming rounds", (unsigned long)_roamRounds);
    _roamRounds = 0;
    _state = AWGTunnelStateReconnecting;
    [self notifyState];
}

- (void)serviceProbesAt:(NSTimeInterval)now {
    if (_probePurpose == AWGProbePurposeNone) return;
    BOOL alive = NO;
    for (AWGHandshakeProbe *probe in _probes) {
        if (!probe->sent && now >= probe->launchAt) {
            NSError *launchError = nil;
            if (![self launchProbe:probe at:now error:&launchError]) {
                DLog(@"[AWG] %@ unusable: %@", probe->config.peerEndpoint, [launchError localizedDescription]);
                if (probe->owned && probe->fd >= 0) close(probe->fd);
                probe->fd = -1;
            }
        } else if (probe->sent && probe->fd >= 0 && !probe->resent && now - probe->sentAt >= [self timing]->resend) {
            [self resendProbe:probe];
        }
        alive = alive || !probe->sent || probe->fd >= 0;
    }
    if (!alive || now >= _probeDeadline) [self failProbesAt:now];
}

- (BOOL)probesClaimBytes:(const uint8_t *)bytes length:(size_t)length fd:(int)fd {
    for (AWGHandshakeProbe *probe in _probes) {
        if (probe->fd != fd || ![self probe:probe acceptsBytes:bytes length:length]) continue;
        [[probe retain] autorelease];
        [self completeProbe:probe];
        return YES;
    }
    return NO;
}

- (void)drainProbe:(AWGHandshakeProbe *)probe {
    uint8_t buf[4096];
    int fd = probe->fd;
    for (int p = 0; p < 16 && fd >= 0; p++) {
        ssize_t n = recv(fd, buf, sizeof(buf), 0);
        if (n <= 0) break;
        _bytesReceived += n;
        if ([self probesClaimBytes:buf length:(size_t)n fd:fd]) break;
    }
}

- (void)startReadThread {
    [_writeLock lock];
    if (_stopping) {
        [_writeLock unlock];
        return;
    }
    _running = YES;
    _readLoopExited = NO;
    if (_readThread) {
        [_readThread release];
        _readThread = nil;
    }
    _readThread = [[NSThread alloc] initWithTarget:self selector:(_masqueIdentity ? @selector(masqueLoop) : @selector(readLoop)) object:nil];
    [_readThread setStackSize:256 * 1024];
    [_readThread start];
    [_writeLock unlock];
    [self startAwakeTimer];
}

static const NSTimeInterval kAWGRekeyAfterSeconds = 110.0;

@synthesize utunFd = _utunFd;

- (BOOL)mobileNetwork {
    return _mobileNetwork;
}

- (void)setMobileNetwork:(BOOL)mobileNetwork {
    _mobileNetwork = mobileNetwork;
}

- (const AWGTunnelTiming *)timing {
    return _mobileNetwork ? &kAWGMobileTiming : &kAWGWiFiTiming;
}

- (void)setUtunFd:(int)fd { _utunFd = fd >= 0 && fd < FD_SETSIZE ? fd : -1; }
- (int)utunFd { return _utunFd; }

- (void)drainUtunLocked:(int)fd {
    uint8_t pkt[4096];
    for (int p = 0; p < 32; p++) {
        ssize_t n = read(fd, pkt, sizeof(pkt));
        if (n <= 0) break;
        if (n <= 4 || (pkt[4] >> 4) != 4) continue;
        [self transmitPacketLocked:pkt + 4 length:(size_t)n - 4];
    }
}

- (void)abandonPath {
    _state = AWGTunnelStateReconnecting;
    [self notifyState];
}

- (BOOL)abandonsUnconfirmedPathAt:(NSTimeInterval)now {
    if (_state != AWGTunnelStateConnected || self.trafficConfirmed) return NO;
    NSTimeInterval unansweredSince = [self unansweredSince];
    NSTimeInterval lastDeliveryAt = MAX(_ipStack.lastDeliveryAt, _connectedAt);
    pthread_mutex_lock(&_trafficLock);
    NSTimeInterval lastLargeRxAt = MAX(_lastLargeRxAt, _connectedAt);
    pthread_mutex_unlock(&_trafficLock);
    const AWGTunnelTiming *timing = [self timing];
    if (unansweredSince > 0 && now - unansweredSince >= timing->unconfirmedUnanswered) {
        DLog(@"[AWG] %@ went silent after %llu bytes of tunnel traffic, the network is cutting this path",
             [self pathName], (unsigned long long)_transportBytesReceived);
    } else if (_connectedAt > 0 && _ipStack.lastStallAt > lastDeliveryAt && now - lastDeliveryAt >= timing->unconfirmedUndelivered &&
               now - lastLargeRxAt >= timing->unconfirmedUndelivered) {
        DLog(@"[AWG] %@ answers but delivers no data for %.0fs after %llu bytes of tunnel traffic, the network is cutting this path",
             [self pathName], now - lastDeliveryAt, (unsigned long long)_transportBytesReceived);
    } else {
        return NO;
    }
    _pathCut = YES;
    [self abandonPath];
    return YES;
}

- (void)checkMASQUEPathAt:(NSTimeInterval)now {
    if (_state != AWGTunnelStateConnected) return;
    char reason[192];
    OGMASQUEFailure failure = OGMASQUEFailureNone;
    [_writeLock lock];
    BOOL closed = !_masque;
    BOOL alive = !closed && OGMASQUEClientAlive(_masque);
    if (!closed && !alive) failure = OGMASQUEClientFailure(_masque, reason, sizeof(reason));
    [_writeLock unlock];
    if (closed) return;
    if (!alive) {
        if (failure == OGMASQUEFailureRejected) _masqueIdentityRejected = YES;
        DLog(@"[MASQUE] lost %@: %s", [self pathName], reason);
        [self abandonPath];
        return;
    }
    if ([self abandonsUnconfirmedPathAt:now]) return;
    NSTimeInterval unansweredSince = [self unansweredSince];
    if (unansweredSince > 0 && now - unansweredSince >= [self timing]->dead) {
        DLog(@"[MASQUE] %@ has not answered for %.0fs, the path is dead", [self pathName], now - unansweredSince);
        [self abandonPath];
    }
}

- (void)wakeIdleMASQUELoop {
    [_masqueIdleCondition lock];
    if (_masqueLoopIdle) [_masqueIdleCondition signal];
    [_masqueIdleCondition unlock];
}

- (void)waitForMASQUEWork {
    [_masqueIdleCondition lock];
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    BOOL idle = !_ipStack.hasPendingWork && ![self unansweredSince] && now - _lastTxAt > 2 && now - _lastRxAt > 2;
    if (idle) {
        _masqueLoopIdle = YES;
        [_masqueIdleCondition waitUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
        _masqueLoopIdle = NO;
    }
    [_masqueIdleCondition unlock];
    if (!idle) usleep(20000);
}

- (void)masqueLoop {
    while (_running) {
        NSAutoreleasePool *iterationPool = [[NSAutoreleasePool alloc] init];
        [self checkMASQUEPathAt:[NSDate timeIntervalSinceReferenceDate]];
        int utun = _utunFd;
        if (utun >= 0) {
            fd_set fds;
            FD_ZERO(&fds);
            FD_SET(utun, &fds);
            struct timeval tv = {0, 20000};
            if (select(utun + 1, &fds, NULL, NULL, &tv) > 0 && _running) {
                [_writeLock lock];
                [self drainUtunLocked:utun];
                [_writeLock unlock];
            }
        } else {
            [self waitForMASQUEWork];
        }
        [_ipStack flushPendingWork];
        [iterationPool drain];
    }
    _readLoopExited = YES;
}

- (void)readLoop {
    uint8_t buf[4096];
    NSTimeInterval nextAwakeAt = 0;
    while (_running) {
        NSAutoreleasePool *iterationPool = [[NSAutoreleasePool alloc] init];
        int udpFd = _udpFd;
        if (!_running || udpFd < 0) {
            [iterationPool drain];
            break;
        }

        NSTimeInterval nowTI = [NSDate timeIntervalSinceReferenceDate];
        const NSTimeInterval kAwakeInterval = 0.05;
        if (_awakeTimerActive && nowTI >= nextAwakeAt) {
            nextAwakeAt = nowTI + kAwakeInterval;
            if (nowTI - _lastTxAt >= kAwakeInterval) {
                [_writeLock lock];
                [self encryptAndSendLocked:[NSData data]];
                [_writeLock unlock];
            }
        }
        if (_state == AWGTunnelStateConnected && nowTI - _lastTxAt >= 25.0) {
            [_writeLock lock];
            [self encryptAndSendLocked:[NSData data]];
            [_writeLock unlock];
        }
        NSTimeInterval unansweredSince = [self unansweredSince];
        BOOL abandoned = [self abandonsUnconfirmedPathAt:nowTI];
        if (abandoned) {
            [self cancelProbes];
        } else if (_roamRequested) {
            _roamRequested = NO;
            _roamRounds = 0;
            [self beginRoamAt:nowTI];
        } else if (_probePurpose != AWGProbePurposeRoam && _state == AWGTunnelStateConnected && self.trafficConfirmed &&
                   unansweredSince > 0 && nowTI - unansweredSince >= [self timing]->roam) {
            DLog(@"[AWG] %@ has not answered for %.0fs, looking for another path", _config.peerEndpoint, nowTI - unansweredSince);
            _roamRounds = 0;
            [self beginRoamAt:nowTI];
        } else if (_probePurpose == AWGProbePurposeNone && _handshakeDate &&
                   (_rekeyRequested || (self.handshakeAge >= kAWGRekeyAfterSeconds && nowTI >= _nextRekeyAt))) {
            _rekeyRequested = NO;
            [self beginRekeyAt:nowTI];
        }
        [self serviceProbesAt:nowTI];
        udpFd = _udpFd;
        if (!_running || udpFd < 0) {
            [iterationPool drain];
            break;
        }

        fd_set fds;
        FD_ZERO(&fds);
        FD_SET(udpFd, &fds);
        int utun = _utunFd;
        int maxFd = udpFd;
        if (utun >= 0) {
            FD_SET(utun, &fds);
            if (utun > maxFd) maxFd = utun;
        }
        for (AWGHandshakeProbe *probe in _probes) {
            if (!probe->owned || probe->fd < 0) continue;
            FD_SET(probe->fd, &fds);
            if (probe->fd > maxFd) maxFd = probe->fd;
        }
        BOOL idle = !_awakeTimerActive && !_ipStack.hasPendingWork && !unansweredSince && !_probes.count &&
                    nowTI - _lastTxAt > 2 && nowTI - _lastRxAt > 2;
        struct timeval tv = {0, idle ? 100000 : 20000};
        int rc = select(maxFd + 1, &fds, NULL, NULL, &tv);
        [_ipStack flushPendingWork];
        if (!_running) {
            [iterationPool drain];
            break;
        }
        if (rc <= 0) {
            [iterationPool drain];
            continue;
        }
        if (utun >= 0 && FD_ISSET(utun, &fds)) {
            [_writeLock lock];
            [self drainUtunLocked:utun];
            [_writeLock unlock];
        }
        NSArray *probes = [[_probes copy] autorelease];
        for (AWGHandshakeProbe *probe in probes) {
            if (_probePurpose == AWGProbePurposeNone) break;
            if (probe->owned && probe->fd >= 0 && FD_ISSET(probe->fd, &fds)) [self drainProbe:probe];
        }
        if (!FD_ISSET(udpFd, &fds) || udpFd != _udpFd) {
            [iterationPool drain];
            continue;
        }

        for (;;) {
            int count = 0;
            for (int p = 0; p < 128 && _running; p++) {
                ssize_t n = recv(udpFd, buf, sizeof(buf), 0);
                if (n < 0 && errno == EINTR) continue;
                if (n <= 0) {
                    if (n < 0 && errno != EAGAIN && errno != EWOULDBLOCK) usleep(kAWGSocketFailurePause);
                    count = -1;
                    break;
                }
                count++;
                _bytesReceived += n;
                if (_probePurpose == AWGProbePurposeRekey && [self probesClaimBytes:buf length:(size_t)n fd:udpFd]) continue;
                [self handleIncomingBytes:buf length:(size_t)n];
            }
            if (count < 128) break;
        }
        [iterationPool drain];
    }
    [self cancelProbes];
    _readLoopExited = YES;
}

static void awgRxStat(int reason, size_t length) {
    static uint32_t stats[6];
    static size_t largest;
    static NSTimeInterval last;
    @synchronized ([AWGTunnel class]) {
        stats[reason]++;
        if (length > largest) largest = length;
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (now - last >= 5.0) {
            last = now;
            DLog(@"[AWG rx] ok %u, до ключей %u, не транспорт %u, старый счётчик %u, не расшифр. %u, keepalive %u, крупнейший %lu байт",
                 stats[0], stats[1], stats[2], stats[3], stats[4], stats[5], (unsigned long)largest);
            memset(stats, 0, sizeof(stats));
            largest = 0;
        }
    }
}

- (void)handleIncomingBytes:(const uint8_t *)bytes length:(size_t)length {
    if (!_handshake.isEstablished) { awgRxStat(1, length); return; }

    uint64_t counter = 0;
    AWGHandshake *sessionHs = _handshake;
    BOOL isPreviousSession = NO;
    NSUInteger offset = [sessionHs transportPayloadOffsetForBytes:bytes length:length counter:&counter];
    if (offset == NSNotFound && _previousHandshake) {
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (now - _previousHandshakeRetiredAt < 30.0) {
            offset = [_previousHandshake transportPayloadOffsetForBytes:bytes length:length counter:&counter];
            if (offset != NSNotFound) {
                sessionHs = _previousHandshake;
                isPreviousSession = YES;
            }
        } else {
            [_previousHandshake release];
            _previousHandshake = nil;
        }
    }

    if (offset == NSNotFound) {
        awgRxStat(2, length);
        static NSTimeInterval lastDump;
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (length >= 8 && now - lastDump > 5) {
            lastDump = now;
            DLog(@"[AWG rx] не транспорт: %lu байт, тип %u, получатель %u, наш индекс %u",
                 (unsigned long)length, (unsigned)bytes[0],
                 (unsigned)(bytes[4] | (bytes[5] << 8) | (bytes[6] << 16) | ((uint32_t)bytes[7] << 24)),
                 (unsigned)_handshake.localIndex);
        }
        return;
    }

    AWGReplayWindow *receiveWindow = isPreviousSession ? &_previousReceiveWindow : &_receiveWindow;
    if (!AWGReplayAccepts(receiveWindow, counter)) { awgRxStat(3, length); return; }

    size_t cipherLen = length - offset;
    if (cipherLen < kWGTagLen) return;
    size_t plainLen = cipherLen - kWGTagLen;

    const uint8_t *cipher = bytes + offset;
    uint8_t plainBuf[2048];
    uint8_t *plainOut = (plainLen <= sizeof(plainBuf)) ? plainBuf : (uint8_t *)malloc(plainLen);

    if (!plainOut) return;
    uint8_t nonce[12];
    [AWGHandshake transportNonce:nonce forCounter:counter];

    crypto_aead_ctx ctx;
    crypto_aead_init_ietf(&ctx, [sessionHs.receivingKey bytes], nonce);
    int rc = crypto_aead_read(&ctx, plainOut, cipher + plainLen,
                              NULL, 0, cipher, plainLen);
    crypto_wipe(&ctx, sizeof(ctx));
    if (rc != 0) {
        if (plainOut != plainBuf) free(plainOut);
        awgRxStat(4, length);
        return;
    }

    AWGReplayMark(receiveWindow, counter);
    _lastRxAt = [NSDate timeIntervalSinceReferenceDate];

    if (plainLen == 0) {
        if (plainOut != plainBuf) free(plainOut);
        awgRxStat(5, length);
        return;
    }
    awgRxStat(0, length);
    [self deliverTunnelPacket:plainOut length:plainLen];
    if (plainOut != plainBuf) free(plainOut);
}

- (void)deliverTunnelPacket:(const uint8_t *)packet length:(size_t)length {
    _lastRxAt = [NSDate timeIntervalSinceReferenceDate];
    if (_masqueIdentity) {
        _bytesReceived += length;
        awgRxStat(0, length);
    }
    pthread_mutex_lock(&_trafficLock);
    _unansweredSince = 0;
    _lastPayloadAt = [NSDate timeIntervalSinceReferenceDate];
    if (length >= kAWGLargePacketBytes) _lastLargeRxAt = _lastPayloadAt;
    _transportBytesReceived += length;
    pthread_mutex_unlock(&_trafficLock);

    id<AWGRawPacketDelegate> rawDelegate = self.rawPacketDelegate;
    if (rawDelegate && ![_ipStack claimsIncomingPacket:packet length:length]) {
        [rawDelegate awgDidReceiveRawPacket:packet length:length];
        return;
    }

    [_ipStack handleIPPacketBytes:packet length:length];
}

- (void)handleIncomingPacket:(NSData *)packet {
    [self handleIncomingBytes:packet.bytes length:packet.length];
}

- (void)sendTunnelPacketBytes:(const uint8_t *)bytes length:(size_t)length {
    [_writeLock lock];
    [self transmitPacketLocked:bytes length:length];
    [_writeLock unlock];
}

- (void)sendTunnelPacket:(NSData *)packet {
    [self sendTunnelPacketBytes:packet.bytes length:packet.length];
}

- (void)sendRawIPPacket:(const uint8_t *)bytes length:(size_t)length {
    [_writeLock lock];
    [self transmitPacketLocked:bytes length:length];
    [_writeLock unlock];
}

- (void)sendRawIPPackets:(const AWGRawPacket *)packets count:(size_t)count {
    if (count == 0) return;
    [_writeLock lock];
    for (size_t i = 0; i < count; i++) {
        [self transmitPacketLocked:packets[i].bytes length:packets[i].length];
    }
    [_writeLock unlock];
}

- (void)bindDescriptor:(int)fd {
    unsigned index = _boundInterface;
    if (fd < 0 || index == 0) return;
    int idx = (int)index;
    struct sockaddr_storage address;
    socklen_t addressLength = sizeof(address);
    BOOL ipv6 = getsockname(fd, (struct sockaddr *)&address, &addressLength) == 0 && address.ss_family == AF_INET6;
    int result = ipv6 ? setsockopt(fd, IPPROTO_IPV6, kAWGIPv6BoundInterface, &idx, sizeof(idx))
                      : setsockopt(fd, IPPROTO_IP, kAWGIPv4BoundInterface, &idx, sizeof(idx));
    if (result != 0) {
        DLog(@"[AWG] IP_BOUND_IF %u: %s", index, strerror(errno));
    }
}

- (void)bindToInterfaceIndex:(unsigned)index {
    [_writeLock lock];
    _boundInterface = index;
    [self bindDescriptor:_udpFd];
    [_writeLock unlock];
}

- (void)transmitPacketLocked:(const uint8_t *)bytes length:(size_t)length {
    if (_masqueIdentity) [self sendMASQUEPacketLocked:bytes length:length];
    else [self encryptAndSendLocked:bytes length:length];
}

- (void)sendMASQUEPacketLocked:(const uint8_t *)bytes length:(size_t)length {
    if (_state != AWGTunnelStateConnected || !_masque || !length || !bytes) return;
    if (!OGMASQUEClientSend(_masque, bytes, length)) {
        gAWGTxDropped++;
        return;
    }
    gAWGTxSent++;
    _bytesSent += length;
    _lastTxAt = [NSDate timeIntervalSinceReferenceDate];
    pthread_mutex_lock(&_trafficLock);
    _transportBytesSent += length;
    if (!_unansweredSince && AWGPacketAwaitsAnswer(bytes, length)) _unansweredSince = _lastTxAt;
    pthread_mutex_unlock(&_trafficLock);
}

- (void)encryptAndSendLocked:(NSData *)packet {
    [self encryptAndSendLocked:packet.bytes length:packet.length];
}

- (void)encryptAndSendLocked:(const void *)packetBytes length:(size_t)packetLen {
    if (_state != AWGTunnelStateConnected || !_handshake.isEstablished || _udpFd < 0) return;
    uint64_t c = _sendCounter;
    uint8_t outBuf[2048];
    if (packetLen > sizeof(outBuf) - 16 - kWGTagLen || (packetLen && !packetBytes) || c >= AWG_REJECT_AFTER_MESSAGES || self.handshakeAge >= 180.0) return;

    size_t hdrLen = [_handshake writeTransportHeader:outBuf counter:c];

    uint8_t nonce[12];
    [AWGHandshake transportNonce:nonce forCounter:c];

    crypto_aead_ctx ctx;
    crypto_aead_init_ietf(&ctx, [_handshake.sendingKey bytes], nonce);
    crypto_aead_write(&ctx, outBuf + hdrLen, outBuf + hdrLen + packetLen,
                      NULL, 0, packetBytes, packetLen);
    crypto_wipe(&ctx, sizeof(ctx));

    size_t totalLen = hdrLen + packetLen + kWGTagLen;
    ssize_t sent = OGCoreSocketSend(_udpFd, outBuf, totalLen);
    if (sent < 0 && (errno == EAGAIN || errno == EWOULDBLOCK || errno == ENOBUFS)) {
        gAWGTxRetried++;
        fd_set wfds;
        FD_ZERO(&wfds);
        FD_SET(_udpFd, &wfds);
        struct timeval tv = {0, 15000};
        if (select(_udpFd + 1, NULL, &wfds, NULL, &tv) > 0) {
            sent = OGCoreSocketSend(_udpFd, outBuf, totalLen);
        }
    }
    if (sent > 0) gAWGTxSent++; else gAWGTxDropped++;
    _sendCounter++;
    if (sent > 0) {
        _bytesSent += (NSUInteger)sent;
        _lastTxAt = [NSDate timeIntervalSinceReferenceDate];
        pthread_mutex_lock(&_trafficLock);
        _transportBytesSent += packetLen;
        if (packetLen && !_unansweredSince && AWGPacketAwaitsAnswer(packetBytes, packetLen)) _unansweredSince = _lastTxAt;
        pthread_mutex_unlock(&_trafficLock);
    }
}


- (BOOL)startSOCKS5ProxyWithError:(NSError **)error {
    _socksListenFd = socket(AF_INET, SOCK_STREAM, 0);
    if (_socksListenFd < 0 || _socksListenFd >= FD_SETSIZE) {
        if (_socksListenFd >= 0) close(_socksListenFd);
        _socksListenFd = -1;
        if (error) *error = AWGTunnelMakeError(9, @"SOCKS socket() failed");
        return NO;
    }

    int reuse = 1;
    setsockopt(_socksListenFd, SOL_SOCKET, SO_REUSEADDR, &reuse, sizeof(reuse));

    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    addr.sin_port = htons(_preferredSOCKSPort);
    if (_preferredSOCKSPort && bind(_socksListenFd, (struct sockaddr *)&addr, sizeof(addr)) != 0) {
        DLog(@"[AWG] SOCKS-порт %u занят (%s), беру любой свободный",
             _preferredSOCKSPort, strerror(errno));
        addr.sin_port = 0;
    } else if (_preferredSOCKSPort) {
        goto bound;
    }
    if (bind(_socksListenFd, (struct sockaddr *)&addr, sizeof(addr)) != 0) {
        close(_socksListenFd);
        _socksListenFd = -1;
        if (error) *error = AWGTunnelMakeError(10, @"SOCKS bind() failed");
        return NO;
    }
bound:;
    socklen_t alen = sizeof(addr);
    if (getsockname(_socksListenFd, (struct sockaddr *)&addr, &alen) == 0) {
        _socksPort = ntohs(addr.sin_port);
    }
    if (listen(_socksListenFd, 128) != 0) {
        close(_socksListenFd);
        _socksListenFd = -1;
        if (error) *error = AWGTunnelMakeError(11, @"SOCKS listen() failed");
        return NO;
    }

    DLog(@"[AWG] SOCKS5 proxy listening on 127.0.0.1:%u", _socksPort);
    _socksLoopExited = NO;
    if (_socksThread) {
        [_socksThread release];
        _socksThread = nil;
    }
    _socksThread = [[NSThread alloc] initWithTarget:self selector:@selector(socksAcceptLoop) object:nil];
    [_socksThread setStackSize:128 * 1024];
    [_socksThread start];
    return YES;
}

- (void)socksAcceptLoop {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    {
        while (_running && _socksListenFd >= 0) {
            NSAutoreleasePool *iteration = [[NSAutoreleasePool alloc] init];
            struct sockaddr_in clientAddr;
            socklen_t clen = sizeof(clientAddr);
            int client = accept(_socksListenFd, (struct sockaddr *)&clientAddr, &clen);
            if (client < 0) {
                if (_running && errno != EINTR) usleep(kAWGSocketFailurePause);
                [iteration drain];
                continue;
            }
            if (OGCoreSocketPrepare(client) < 0) {
                close(client);
                [iteration drain];
                continue;
            }
            int one = 1;
            setsockopt(client, IPPROTO_TCP, TCP_NODELAY, &one, sizeof(one));
            int bufSize = 256 * 1024;
            setsockopt(client, SOL_SOCKET, SO_RCVBUF, &bufSize, sizeof(bufSize));
            setsockopt(client, SOL_SOCKET, SO_SNDBUF, &bufSize, sizeof(bufSize));

            NSThread *t = [[NSThread alloc] initWithTarget:self
                                                  selector:@selector(socksClientThread:)
                                                    object:[NSNumber numberWithInt:client]];
            t.stackSize = 256 * 1024;
            [t start];
            [t release];
            [iteration drain];
        }
    }
    [pool drain];
    _socksLoopExited = YES;
}

- (void)socksClientThread:(NSNumber *)fd {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    [self handleSOCKSClient:[fd intValue]];
    [pool drain];
}

- (void)handleSOCKSClient:(int)clientFd {
    AWGSetReceiveTimeout(clientFd, kAWGClientRequestTimeout);
    uint8_t version = 0;
    if (!awgReadFull(clientFd, &version, 1)) { close(clientFd); return; }
    if (version != 5) {
        [self handleHTTPClient:clientFd firstByte:version];
        return;
    }
    OGCoreSOCKSRequest request;
    if (!OGCoreReadSOCKSRequestAfterVersion(clientFd, version, &request)) { close(clientFd); return; }
    if (request.command == OGCoreSOCKSCommandUDPAssociate) {
        [self serveUDPAssociation:clientFd];
        return;
    }
    NSString *host = [NSString stringWithUTF8String:request.host];
    uint16_t port = request.port;
    uint8_t fail[10] = {5, 1, 0, 1, 0, 0, 0, 0, 0, 0};
    if (!host.length || !_running) {
        awgWriteFull(clientFd, fail, sizeof(fail));
        close(clientFd);
        return;
    }
    uint8_t ok[10] = {5, 0, 0, 1, 0, 0, 0, 0, 0, 0};
    [self relayClient:clientFd host:host port:port
              okReply:[NSData dataWithBytes:ok length:sizeof(ok)]
            failReply:[NSData dataWithBytes:fail length:sizeof(fail)] initialData:nil];
}

- (void)serveUDPAssociation:(int)clientFd {
    AWGIPStack *stack = [_ipStack retain];
    uint16_t localPort = 0;
    int fd = stack && _running ? OGCoreOpenSOCKSDatagramSocket(&localPort) : -1;
    AWGUDPAssociation *association = fd >= 0 ? [[AWGUDPAssociation alloc] initWithDescriptor:fd] : nil;
    uint16_t tunnelPort = association ? [stack openUDPPortWithReceiver:association] : 0;
    if (OGCoreSendSOCKSReply(clientFd, tunnelPort ? 0 : OGCoreSOCKSReplyGeneralFailure, localPort) && tunnelPort) {
        DLog(@"[AWG] SOCKS5 UDP association on 127.0.0.1:%u, tunnel port %u", localPort, tunnelPort);
        [self relayUDPAssociation:association descriptor:fd control:clientFd stack:stack port:tunnelPort];
    }
    if (tunnelPort) [stack closeUDPPort:tunnelPort];
    [association invalidate];
    [association release];
    if (fd >= 0) close(fd);
    close(clientFd);
    [stack release];
}

- (void)relayUDPAssociation:(AWGUDPAssociation *)association descriptor:(int)fd control:(int)controlFd
                      stack:(AWGIPStack *)stack port:(uint16_t)tunnelPort {
    uint8_t datagram[65536];
    while (_running) {
        struct pollfd items[2];
        items[0].fd = controlFd;
        items[0].events = POLLIN;
        items[0].revents = 0;
        items[1].fd = fd;
        items[1].events = POLLIN;
        items[1].revents = 0;
        int ready = poll(items, 2, 1000);
        if (ready < 0 && errno != EINTR) return;
        if (ready <= 0) continue;
        if (items[0].revents) {
            ssize_t n = read(controlFd, datagram, sizeof(datagram));
            if (n == 0 || (n < 0 && errno != EINTR && errno != EAGAIN && errno != EWOULDBLOCK)) return;
        }
        if (!(items[1].revents & POLLIN)) continue;
        for (int burst = 0; burst < 64; burst++) {
            struct sockaddr_in sender;
            socklen_t senderLength = sizeof(sender);
            ssize_t n = recvfrom(fd, datagram, sizeof(datagram), 0, (struct sockaddr *)&sender, &senderLength);
            if (n < 0) break;
            if (senderLength < sizeof(sender) || ![association acceptsSender:&sender]) continue;
            [self forwardSOCKSDatagram:datagram length:(size_t)n stack:stack port:tunnelPort];
        }
    }
}

- (void)forwardSOCKSDatagram:(const uint8_t *)datagram length:(size_t)length stack:(AWGIPStack *)stack port:(uint16_t)tunnelPort {
    OGCoreSOCKSRequest destination;
    size_t offset = OGCoreParseSOCKSDatagram(datagram, length, &destination);
    if (!offset || strchr(destination.host, ':')) return;
    uint32_t address = 0;
    if (inet_pton(AF_INET, destination.host, &address) != 1) {
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        NSString *host = [[NSString alloc] initWithUTF8String:destination.host];
        address = host ? [stack resolveIPv4:host] : 0;
        [host release];
        [pool drain];
    }
    if (!address) return;
    [stack sendUDPFromPort:tunnelPort toAddress:address port:destination.port bytes:datagram + offset length:length - offset];
}

- (void)handleHTTPClient:(int)clientFd firstByte:(uint8_t)firstByte {
    NSMutableData *header = [NSMutableData dataWithBytes:&firstByte length:1];
    BOOL complete = NO;
    while (header.length < 16384) {
        uint8_t byte;
        if (!awgReadFull(clientFd, &byte, 1)) break;
        [header appendBytes:&byte length:1];
        if (header.length >= 4 && !memcmp((const uint8_t *)header.bytes + header.length - 4, "\r\n\r\n", 4)) { complete = YES; break; }
    }
    NSString *text = complete ? [[[NSString alloc] initWithData:header encoding:NSISOLatin1StringEncoding] autorelease] : nil;
    NSArray *lines = [text componentsSeparatedByString:@"\r\n"];
    NSArray *request = lines.count ? [[lines objectAtIndex:0] componentsSeparatedByString:@" "] : nil;
    NSString *host = nil;
    uint16_t port = 0;
    NSData *initial = nil;
    NSData *ok = nil;
    NSData *failure = [@"HTTP/1.1 502 Bad Gateway\r\nConnection: close\r\nContent-Length: 0\r\n\r\n" dataUsingEncoding:NSASCIIStringEncoding];
    if (request.count == 3 && [[request objectAtIndex:0] isEqualToString:@"CONNECT"]) {
        NSString *authority = [request objectAtIndex:1];
        NSRange colon = [authority rangeOfString:@":" options:NSBackwardsSearch];
        if (colon.location != NSNotFound) {
            host = [authority substringToIndex:colon.location];
            NSInteger number = [[authority substringFromIndex:colon.location + 1] integerValue];
            if (number > 0 && number <= 65535) port = (uint16_t)number;
        }
        ok = [@"HTTP/1.1 200 Connection Established\r\n\r\n" dataUsingEncoding:NSASCIIStringEncoding];
    } else if (request.count == 3) {
        NSURL *url = [NSURL URLWithString:[request objectAtIndex:1]];
        if ([[[url scheme] lowercaseString] isEqualToString:@"http"]) {
            host = url.host;
            NSInteger number = url.port ? [url.port integerValue] : 80;
            if (number > 0 && number <= 65535) port = (uint16_t)number;
            NSString *path = AWGHTTPRequestPath([request objectAtIndex:1]);
            NSMutableString *forwarded = [NSMutableString stringWithFormat:@"%@ %@ %@\r\n", [request objectAtIndex:0], path, [request objectAtIndex:2]];
            for (NSUInteger i = 1; i < lines.count; i++) {
                NSString *line = [lines objectAtIndex:i];
                if (!line.length) break;
                NSString *lower = [line lowercaseString];
                if ([lower hasPrefix:@"proxy-"] || [lower hasPrefix:@"connection:"]) continue;
                [forwarded appendFormat:@"%@\r\n", line];
            }
            [forwarded appendString:@"Connection: close\r\n\r\n"];
            initial = [forwarded dataUsingEncoding:NSISOLatin1StringEncoding];
        }
    }
    if (!host.length || !port || !_running) {
        awgWriteFull(clientFd, failure.bytes, failure.length);
        close(clientFd);
        return;
    }
    [self relayClient:clientFd host:host port:port okReply:ok failReply:failure initialData:initial];
}


- (void)adoptTransparentClient:(int)fd host:(NSString *)host port:(uint16_t)port {
    int one = 1;
    setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, sizeof(one));
    int bufSize = 1048576;
    setsockopt(fd, SOL_SOCKET, SO_RCVBUF, &bufSize, sizeof(bufSize));
    setsockopt(fd, SOL_SOCKET, SO_SNDBUF, &bufSize, sizeof(bufSize));

    NSThread *t = [[NSThread alloc] initWithTarget:self
                                          selector:@selector(transparentClientThread:)
                                            object:[NSArray arrayWithObjects:[NSNumber numberWithInt:fd], host, [NSNumber numberWithUnsignedShort:port], nil]];
    t.stackSize = 256 * 1024;
    [t start];
    [t release];
}

- (void)transparentClientThread:(NSArray *)args {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    [self relayClient:[[args objectAtIndex:0] intValue]
                 host:[args objectAtIndex:1]
                 port:(uint16_t)[[args objectAtIndex:2] unsignedShortValue]
              okReply:nil failReply:nil initialData:nil];
    [pool drain];
}

- (void)adoptProxiedClient:(int)fd host:(NSString *)host port:(uint16_t)port
                   okReply:(NSData *)okReply failReply:(NSData *)failReply
               initialData:(NSData *)initialData {
    NSMutableArray *args = [NSMutableArray arrayWithObjects:[NSNumber numberWithInt:fd], host, [NSNumber numberWithUnsignedShort:port],
                            okReply ?: [NSNull null], failReply ?: [NSNull null],
                            initialData ?: [NSNull null], nil];
    NSThread *t = [[NSThread alloc] initWithTarget:self
                                          selector:@selector(proxiedClientThread:)
                                            object:args];
    t.stackSize = 256 * 1024;
    [t start];
    [t release];
}

- (void)proxiedClientThread:(NSArray *)args {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    id ok = [args objectAtIndex:3], fail = [args objectAtIndex:4], initial = [args objectAtIndex:5];
    [self relayClient:[[args objectAtIndex:0] intValue]
                 host:[args objectAtIndex:1]
                 port:(uint16_t)[[args objectAtIndex:2] unsignedShortValue]
              okReply:(ok == [NSNull null] ? nil : ok)
            failReply:(fail == [NSNull null] ? nil : fail)
          initialData:(initial == [NSNull null] ? nil : initial)];
    [pool drain];
}

- (void)relayProxiedClientInline:(int)fd host:(NSString *)host port:(uint16_t)port
                         okReply:(NSData *)okReply failReply:(NSData *)failReply
                     initialData:(NSData *)initialData {
    [self relayClient:fd host:host port:port okReply:okReply failReply:failReply initialData:initialData];
}

- (NSData *)relayDNSQuery:(NSData *)query {
    if (!_ipStack || !_running) return nil;
    NSData *answer = [_ipStack relayDNSQuery:query timeout:2.5];
    if (!answer) answer = [_ipStack relayDNSQuery:query timeout:2.5];
    return answer;
}

- (void)closeRelayClient:(int)clientFd connectionID:(uint32_t)connectionID {
    @synchronized(_socksClients) {
        [_socksClients removeObjectForKey:[NSNumber numberWithUnsignedInt:connectionID]];
        shutdown(clientFd, SHUT_RDWR);
        close(clientFd);
    }
    [_ipStack closeTCPConnectionAndDrain:connectionID];
}

- (void)relayClient:(int)clientFd host:(NSString *)host port:(uint16_t)port
            okReply:(NSData *)okReply failReply:(NSData *)failReply initialData:(NSData *)initialData {
    if (OGCoreSocketPrepare(clientFd) < 0) {
        close(clientFd);
        return;
    }
    BOOL socks = (okReply.length == 10);

    if (port == 53) {
        AWGSetReceiveTimeout(clientFd, kAWGClientRequestTimeout);
        if (!okReply || awgWriteFull(clientFd, okReply.bytes, okReply.length))
            [self serveDNSOverTCPForClient:clientFd];
        close(clientFd);
        return;
    }

    uint32_t connID = [_ipStack openTCPToHost:host port:port];
    if (connID == 0) {
        if (failReply) awgWriteFull(clientFd, failReply.bytes, failReply.length);
        close(clientFd);
        return;
    }

    @synchronized(_socksClients) {
        [_socksClients setObject:[NSNumber numberWithInt:clientFd] forKey:[NSNumber numberWithUnsignedInt:connID]];
    }
    [_ipStack setClientFd:clientFd forConnectionID:connID];

    if (![_ipStack waitForConnection:connID timeout:32.0]) {
        DLog(@"[AWG] %@: %@:%u did not come up", socks ? @"SOCKS5" : (okReply || failReply ? @"proxy" : @"redirect"), host, port);
        if (failReply) awgWriteFull(clientFd, failReply.bytes, failReply.length);
        [self closeRelayClient:clientFd connectionID:connID];
        return;
    }

    if (okReply) {
        if (!awgWriteFull(clientFd, okReply.bytes, okReply.length)) {
            [self closeRelayClient:clientFd connectionID:connID];
            return;
        }
    }
    if (initialData.length) [_ipStack sendTCPData:initialData connectionID:connID];

    AWGSetReceiveTimeout(clientFd, 0);
    uint8_t buf[16384];
    int sinceCheck = 8;
    while (_running) {

        if (++sinceCheck >= 8) {
            sinceCheck = 0;
            int waited = 0;
            while (_running && [_ipStack sendBacklogForConnection:connID] > kAWGSendBacklogCap
                   && waited < 60000) {
                usleep(2000);
                waited += 2;
            }
        }
        ssize_t n = read(clientFd, buf, sizeof(buf));
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) {
            DLogVerbose(@"[AWG relay] conn %u clientFd %d: client closed / read %ld (errno=%d)",
                 connID, clientFd, (long)n, errno);
            break;
        }
        NSAutoreleasePool *iteration = [[NSAutoreleasePool alloc] init];
        NSData *data = [NSData dataWithBytes:buf length:(NSUInteger)n];
        [_ipStack sendTCPData:data connectionID:connID];
        [iteration drain];
    }
    [self closeRelayClient:clientFd connectionID:connID];
}

static BOOL awgReadFull(int fd, uint8_t *buf, size_t len) {
    size_t got = 0;
    while (got < len) {
        ssize_t n = read(fd, buf + got, len - got);
        if (n > 0) { got += (size_t)n; continue; }
        if (n < 0 && errno == EINTR) continue;
        return NO;
    }
    return YES;
}

static BOOL awgWriteFull(int fd, const uint8_t *buf, size_t len) {
    size_t sent = 0;
    while (sent < len) {
        ssize_t n = OGCoreSocketSend(fd, buf + sent, len - sent);
        if (n > 0) { sent += (size_t)n; continue; }
        if (n < 0 && errno == EINTR) continue;
        return NO;
    }
    return YES;
}

- (void)serveDNSOverTCPForClient:(int)clientFd {
    uint8_t lenBuf[2];
    uint8_t query[65535];
    while (_running && awgReadFull(clientFd, lenBuf, 2)) {
        size_t qlen = ((size_t)lenBuf[0] << 8) | lenBuf[1];
        if (qlen < 12 || !awgReadFull(clientFd, query, qlen)) break;
        NSAutoreleasePool *iteration = [[NSAutoreleasePool alloc] init];
        NSData *q = [NSData dataWithBytes:query length:qlen];
        NSData *answer = [self relayDNSQuery:q];
        if (!answer) {
            DLog(@"[AWG] DNS/TCP: нет ответа от резолвера через туннель");
            [iteration drain];
            break;
        }
        uint8_t alen[2] = { (uint8_t)(answer.length >> 8), (uint8_t)answer.length };
        BOOL written = awgWriteFull(clientFd, alen, 2) &&
            awgWriteFull(clientFd, answer.bytes, answer.length);
        [iteration drain];
        if (!written) break;
    }
}

- (void)deliverData:(NSData *)data toFd:(int)clientFd connectionID:(uint32_t)connectionID {
    int fd = -1;
    @synchronized(_socksClients) {
        NSNumber *fdNum = [_socksClients objectForKey:[NSNumber numberWithUnsignedInt:connectionID]];
        if (!fdNum || (clientFd >= 0 && clientFd != [fdNum intValue])) return;
        fd = OGCoreSocketDuplicate([fdNum intValue]);
        if (fd < 0) shutdown([fdNum intValue], SHUT_RDWR);
    }
    if (fd < 0) return;
    @try {
        if (data.length == 0) {

            shutdown(fd, SHUT_RDWR);
            return;
        }

        const uint8_t *bytes = data.bytes;
        size_t total = data.length;
        size_t sent = 0;
        NSTimeInterval deadline = [NSDate timeIntervalSinceReferenceDate] + kAWGClientDrainTimeout;

        while (sent < total) {
            ssize_t written = OGCoreSocketSend(fd, bytes + sent, total - sent);
            if (written > 0) { sent += (size_t)written; continue; }
            if (written < 0 && (errno == EINTR)) continue;
            if (written < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
                if ([NSDate timeIntervalSinceReferenceDate] >= deadline) {

                    DLog(@"[AWG] клиент %u не читает %.0f с — закрываю соединение",
                         connectionID, kAWGClientDrainTimeout);

                    shutdown(fd, SHUT_RDWR);
                    return;
                }

                fd_set wfds;
                if (fd >= FD_SETSIZE) {
                    shutdown(fd, SHUT_RDWR);
                    return;
                }
                FD_ZERO(&wfds);
                FD_SET(fd, &wfds);
                struct timeval tv = {0, 10000};
                select(fd + 1, NULL, &wfds, NULL, &tv);
                continue;
            }
            DLog(@"[AWG] write to client %u (fd %d) failed: %s", connectionID, fd, strerror(errno));
            shutdown(fd, SHUT_RDWR);
            break;
        }
    } @finally {
        close(fd);
    }
}

- (void)deliverData:(NSData *)data toConnection:(uint32_t)connectionID {
    [self deliverData:data toFd:-1 connectionID:connectionID];
}


- (void)notifyState {
    if ([_delegate respondsToSelector:@selector(tunnelDidChangeState:)]) {
        [_delegate tunnelDidChangeState:_state];
    }
}

- (NSString *)resolveHostThroughTunnel:(NSString *)host {
    if (!_ipStack || host.length == 0) return nil;
    uint32_t ip = [_ipStack resolveIPv4:host];
    if (ip == 0) return nil;
    return [NSString stringWithFormat:@"%u.%u.%u.%u",
            ip & 0xff, (ip >> 8) & 0xff, (ip >> 16) & 0xff, (ip >> 24) & 0xff];
}

@end
