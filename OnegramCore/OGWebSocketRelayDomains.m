#import "OGWebSocketRelayDomains.h"
#import "OGCoreHTTPSFetch.h"

NSString * const OGWebSocketRelayDomainsDidChangeNotification = @"OGWebSocketRelayDomainsDidChangeNotification";

static NSString * const OGRelayDomainsKey = @"OGWebSocketRelayDomains";
static NSString * const OGRelayDomainsFetchedKey = @"OGWebSocketRelayDomainsFetchedAt";
static const char * const OGRelayDomainsHost = "raw.githubusercontent.com";
static NSString * const OGRelayDomainsPath = @"/Flowseal/tg-ws-proxy/main/.github/cfproxy-domains.txt";
static const NSTimeInterval OGRelayDomainsRefreshEvery = 3600;
static const NSTimeInterval OGRelayDomainsRetryAfterFailure = 300;
static const NSUInteger OGRelayDomainsMinimumCount = 3;
static const uint64_t OGRelayDomainsBodyLimit = 64 * 1024;

static int OGRelayDomainsReceiveBody(void *context, const uint8_t *bytes, size_t length, int64_t expectedLength) {
    [(NSMutableData *)context appendBytes:bytes length:length];
    return 0;
}

static BOOL OGRelayDomainIsLetter(unichar c) {
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z');
}

static NSString *OGRelayDomainDecode(NSString *entry) {
    if (![entry hasSuffix:@".com"]) return entry;
    NSUInteger length = entry.length - 4;
    unichar *characters = malloc(MAX(length, 1) * sizeof(unichar));
    if (!characters) return nil;
    [entry getCharacters:characters range:NSMakeRange(0, length)];
    NSInteger letters = 0;
    for (NSUInteger i = 0; i < length; i++)
        if (OGRelayDomainIsLetter(characters[i])) letters++;
    for (NSUInteger i = 0; i < length; i++) {
        unichar c = characters[i];
        if (!OGRelayDomainIsLetter(c)) continue;
        unichar base = c >= 'a' ? 'a' : 'A';
        NSInteger shifted = ((NSInteger)(c - base) - letters) % 26;
        characters[i] = (unichar)(base + (shifted + 26) % 26);
    }
    NSString *decoded = [[[NSString alloc] initWithCharactersNoCopy:characters length:length freeWhenDone:YES] autorelease];
    return [decoded stringByAppendingString:@".co.uk"];
}

static BOOL OGRelayDomainIsValid(NSString *domain) {
    if (domain.length == 0 || domain.length > 253) return NO;
    NSArray *labels = [domain componentsSeparatedByString:@"."];
    if (labels.count < 2) return NO;
    for (NSString *label in labels) {
        NSUInteger length = label.length;
        if (length == 0 || length > 63) return NO;
        if ([label characterAtIndex:0] == '-' || [label characterAtIndex:length - 1] == '-') return NO;
        for (NSUInteger i = 0; i < length; i++) {
            unichar c = [label characterAtIndex:i];
            if (!OGRelayDomainIsLetter(c) && !(c >= '0' && c <= '9') && c != '-') return NO;
        }
    }
    NSString *topLevel = [labels lastObject];
    if (topLevel.length < 2) return NO;
    for (NSUInteger i = 0; i < topLevel.length; i++)
        if (OGRelayDomainIsLetter([topLevel characterAtIndex:i])) return YES;
    return NO;
}

static NSArray *OGRelayDomainsParse(NSData *body) {
    NSString *text = [[[NSString alloc] initWithData:body encoding:NSUTF8StringEncoding] autorelease];
    if (!text) return nil;
    NSMutableArray *domains = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    NSCharacterSet *whitespace = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    for (NSString *line in [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
        NSString *entry = [line stringByTrimmingCharactersInSet:whitespace];
        if (entry.length == 0 || [entry hasPrefix:@"#"]) continue;
        NSString *domain = [OGRelayDomainDecode(entry) lowercaseString];
        if (!OGRelayDomainIsValid(domain) || [seen containsObject:domain]) continue;
        [seen addObject:domain];
        [domains addObject:domain];
    }
    return domains.count >= OGRelayDomainsMinimumCount ? domains : nil;
}

static NSString *OGRelayDomainsCacheBuster(void) {
    static const char alphabet[] = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";
    char value[8];
    for (int i = 0; i < 7; i++) value[i] = alphabet[OGCoreRandomUniform(sizeof(alphabet) - 1)];
    value[7] = 0;
    return [NSString stringWithUTF8String:value];
}

@implementation OGWebSocketRelayDomains {
    dispatch_queue_t _queue;
    BOOL _refreshing;
    NSTimeInterval _lastAttempt;
    NSArray *_domains;
}

+ (OGWebSocketRelayDomains *)shared {
    static OGWebSocketRelayDomains *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [[OGWebSocketRelayDomains alloc] init]; });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _queue = dispatch_queue_create("org.onegram.websocket.relays", NULL);
        id stored = [[NSUserDefaults standardUserDefaults] objectForKey:OGRelayDomainsKey];
        if ([stored isKindOfClass:[NSArray class]]) {
            NSMutableArray *domains = [NSMutableArray array];
            for (id domain in (NSArray *)stored)
                if ([domain isKindOfClass:[NSString class]] && OGRelayDomainIsValid(domain)) [domains addObject:domain];
            if (domains.count >= OGRelayDomainsMinimumCount) _domains = [domains copy];
        }
    }
    return self;
}

- (void)dealloc {
    dispatch_release(_queue);
    [_domains release];
    [super dealloc];
}

- (NSArray *)domains {
    @synchronized (self) { return [[_domains retain] autorelease]; }
}

- (void)refreshIfStale {
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    @synchronized (self) {
        if (_refreshing) return;
        NSTimeInterval fetched = [[NSUserDefaults standardUserDefaults] doubleForKey:OGRelayDomainsFetchedKey];
        if (now - fetched < OGRelayDomainsRefreshEvery && fetched <= now) return;
        if (now - _lastAttempt < OGRelayDomainsRetryAfterFailure) return;
        _refreshing = YES;
        _lastAttempt = now;
    }
    dispatch_async(_queue, ^{
        @autoreleasepool {
            [self refreshOnQueue];
            @synchronized (self) { self->_refreshing = NO; }
        }
    });
}

- (void)refreshOnQueue {
    NSString *resource = [NSString stringWithFormat:@"%@?%@", OGRelayDomainsPath, OGRelayDomainsCacheBuster()];
    const char *headers[] = {"User-Agent: Onegram", "Accept: text/plain", NULL};
    NSMutableData *body = [NSMutableData data];
    OGCoreFetchRequest request;
    memset(&request, 0, sizeof(request));
    request.host = OGRelayDomainsHost;
    request.port = 443;
    request.path = [resource UTF8String];
    request.headers = headers;
    request.idleTimeoutSeconds = 15;
    request.maximumBodyLength = OGRelayDomainsBodyLimit;
    request.receiveBody = OGRelayDomainsReceiveBody;
    request.context = body;
    OGCoreFetchHead head;
    OGCoreFetchStatus status = OGCoreHTTPSFetch(&request, &head);
    if (status != OGCoreFetchStatusOK || head.statusCode != 200) {
        DLog(@"[websocket] relay list refresh failed: status %d, HTTP %d", (int)status, status == OGCoreFetchStatusOK ? head.statusCode : 0);
        return;
    }
    NSArray *domains = OGRelayDomainsParse(body);
    if (!domains) {
        DLog(@"[websocket] relay list refresh returned too few valid domains, keeping the current list");
        return;
    }
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setDouble:[NSDate timeIntervalSinceReferenceDate] forKey:OGRelayDomainsFetchedKey];
    BOOL changed;
    @synchronized (self) {
        changed = ![_domains isEqualToArray:domains];
        if (changed) {
            [_domains release];
            _domains = [domains copy];
        }
    }
    if (changed) [defaults setObject:domains forKey:OGRelayDomainsKey];
    [defaults synchronize];
    DLog(@"[websocket] relay list refreshed: %lu domains%@", (unsigned long)domains.count, changed ? @", changed" : @"");
    if (changed)
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:OGWebSocketRelayDomainsDidChangeNotification object:self];
        });
}

@end
