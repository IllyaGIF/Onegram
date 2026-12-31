#import "OGNetworkAccess.h"
#import "OGCoreHTTPSFetch.h"
#import "OGCoreSocket.h"
#include <string.h>

typedef struct {
    const char *host;
    BOOL permitted;
} OGAccessSite;

static const OGAccessSite OGAccessSites[] = {
    {"www.google.com", NO},
    {"www.wikipedia.org", NO},
    {"www.mozilla.org", NO},
    {"www.cloudflare.com", NO},
    {"ya.ru", YES},
    {"dzen.ru", YES},
    {"max.ru", YES},
    {"vk.com", YES},
    {"www.gosuslugi.ru", YES}
};

static const NSUInteger OGAccessSiteCount = sizeof(OGAccessSites) / sizeof(OGAccessSites[0]);
static const NSTimeInterval OGAccessCheckLimit = 7.0;
static const NSTimeInterval OGAccessOpenLifetime = 300.0;
static const NSTimeInterval OGAccessRestrictedLifetime = 90.0;

@interface OGNetworkAccessCheck () {
@public
    NSCondition *_condition;
    NSTimeInterval _deadline;
    NSUInteger _pendingForeign;
    NSUInteger _pendingPermitted;
    BOOL _foreignAnswered;
    BOOL _permittedAnswered;
    BOOL _finished;
}
@end

static int OGAccessExpired(void *context)
{
    OGNetworkAccessCheck *check = context;
    [check->_condition lock];
    BOOL expired = check->_finished || [NSDate timeIntervalSinceReferenceDate] >= check->_deadline;
    [check->_condition unlock];
    return expired;
}

static int OGAccessStopReading(void *context, const uint8_t *bytes, size_t length, int64_t expected)
{
    (void)context;
    (void)bytes;
    (void)length;
    (void)expected;
    return 1;
}

@implementation OGNetworkAccessCheck

- (id)init
{
    self = [super init];
    if (self) {
        _condition = [[NSCondition alloc] init];
        _deadline = [NSDate timeIntervalSinceReferenceDate] + OGAccessCheckLimit;
        for (NSUInteger index = 0; index < OGAccessSiteCount; index++) {
            if (OGAccessSites[index].permitted) _pendingPermitted++;
            else _pendingForeign++;
        }
    }
    return self;
}

- (void)dealloc
{
    [_condition release];
    [super dealloc];
}

- (void)visitSite:(NSNumber *)number
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    OGAccessSite site = OGAccessSites[[number unsignedIntegerValue]];
    OGCoreFetchRequest request;
    OGCoreFetchHead head;
    memset(&request, 0, sizeof(request));
    memset(&head, 0, sizeof(head));
    request.host = site.host;
    request.port = 443;
    request.path = "/";
    request.idleTimeoutSeconds = (int)OGAccessCheckLimit;
    request.maximumBodyLength = 65536;
    request.isCancelled = OGAccessExpired;
    request.receiveBody = OGAccessStopReading;
    request.context = self;
    OGCoreFetchStatus status = OGCoreHTTPSFetch(&request, &head);
    BOOL answered = head.statusCode > 0 || (site.permitted && status == OGCoreFetchStatusCertificate);
    [_condition lock];
    if (site.permitted) {
        _pendingPermitted--;
        _permittedAnswered |= answered;
    } else {
        _pendingForeign--;
        _foreignAnswered |= answered;
    }
    [_condition broadcast];
    [_condition unlock];
    [pool drain];
}

- (OGNetworkAccess)run
{
    for (NSUInteger index = 0; index < OGAccessSiteCount; index++)
        [NSThread detachNewThreadSelector:@selector(visitSite:) toTarget:self withObject:[NSNumber numberWithUnsignedInteger:index]];
    NSDate *limit = [NSDate dateWithTimeIntervalSinceReferenceDate:_deadline];
    [_condition lock];
    while (!_foreignAnswered && (_pendingForeign || (_pendingPermitted && !_permittedAnswered)) && [_condition waitUntilDate:limit]) continue;
    _finished = YES;
    OGNetworkAccess access = _foreignAnswered ? OGNetworkAccessOpen : _permittedAnswered ? OGNetworkAccessRestricted : OGNetworkAccessUnknown;
    [_condition unlock];
    return access;
}

+ (OGNetworkAccess)currentAccess
{
    static OGNetworkAccess known = OGNetworkAccessUnknown;
    static NSTimeInterval knownAt = 0;
    static unsigned long knownGeneration = 0;
    @synchronized (self) {
        unsigned long generation = OGCoreSocketNetworkGeneration();
        NSTimeInterval age = [NSDate timeIntervalSinceReferenceDate] - knownAt;
        NSTimeInterval lifetime = known == OGNetworkAccessOpen ? OGAccessOpenLifetime : OGAccessRestrictedLifetime;
        if (known != OGNetworkAccessUnknown && generation == knownGeneration && age >= 0 && age < lifetime) return known;
        OGNetworkAccessCheck *check = [[OGNetworkAccessCheck alloc] init];
        known = [check run];
        [check release];
        knownAt = [NSDate timeIntervalSinceReferenceDate];
        knownGeneration = generation;
        OGCoreLog(@"[network] access: %@", known == OGNetworkAccessOpen ? @"open" : known == OGNetworkAccessRestricted ? @"only permitted sites" : @"no answer");
        return known;
    }
}

@end
