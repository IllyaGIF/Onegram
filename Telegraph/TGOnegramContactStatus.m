#import "TGOnegramContactStatus.h"

#import "TGAppDelegate.h"
#import "TGTelegraph.h"

static NSMutableDictionary *TGOnegramContactStatuses = nil;
static int64_t TGOnegramContactStatusesUserId = 0;
static bool TGOnegramContactStatusesPersistScheduled = false;

@implementation TGOnegramContactStatusStore

+ (id)lock
{
    static NSObject *lock = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        lock = [[NSObject alloc] init];
    });
    return lock;
}

+ (NSString *)storagePathForUserId:(int64_t)userId
{
    return [[TGAppDelegate documentsPath] stringByAppendingPathComponent:[[NSString alloc] initWithFormat:@"onegram-contact-status-%lld.plist", (long long)userId]];
}

+ (bool)loadIfNeeded
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    if (userId == 0)
        return false;
    if (TGOnegramContactStatuses != nil && TGOnegramContactStatusesUserId == userId)
        return true;
    TGOnegramContactStatusesUserId = userId;
    TGOnegramContactStatuses = [[NSMutableDictionary alloc] init];
    NSDictionary *stored = [[NSDictionary alloc] initWithContentsOfFile:[self storagePathForUserId:userId]];
    for (NSString *key in stored)
    {
        id value = stored[key];
        if ([key isKindOfClass:[NSString class]] && [value isKindOfClass:[NSNumber class]])
            TGOnegramContactStatuses[key] = value;
    }
    return true;
}

+ (void)schedulePersist
{
    if (TGOnegramContactStatusesPersistScheduled)
        return;
    TGOnegramContactStatusesPersistScheduled = true;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^
    {
        NSDictionary *snapshot = nil;
        NSString *path = nil;
        @synchronized ([self lock])
        {
            TGOnegramContactStatusesPersistScheduled = false;
            snapshot = [[NSDictionary alloc] initWithDictionary:TGOnegramContactStatuses];
            path = [self storagePathForUserId:TGOnegramContactStatusesUserId];
        }
        [snapshot writeToFile:path atomically:true];
    });
}

+ (void)setContact:(bool)contact mutual:(bool)mutual forUserId:(int64_t)userId
{
    if (userId <= 0)
        return;
    TGOnegramContactStatus status = mutual ? TGOnegramContactStatusMutual : (contact ? TGOnegramContactStatusContact : TGOnegramContactStatusNone);
    NSString *key = [[NSString alloc] initWithFormat:@"%lld", (long long)userId];
    @synchronized ([self lock])
    {
        if (![self loadIfNeeded] || userId == TGOnegramContactStatusesUserId)
            return;
        NSNumber *current = TGOnegramContactStatuses[key];
        if (status == TGOnegramContactStatusNone)
        {
            if (current == nil)
                return;
            [TGOnegramContactStatuses removeObjectForKey:key];
        }
        else
        {
            if ([current intValue] == (int)status)
                return;
            TGOnegramContactStatuses[key] = @(status);
        }
        [self schedulePersist];
    }
}

+ (TGOnegramContactStatus)statusForUserId:(int64_t)userId
{
    if (userId <= 0)
        return TGOnegramContactStatusUnknown;
    @synchronized ([self lock])
    {
        if (![self loadIfNeeded])
            return TGOnegramContactStatusUnknown;
        NSNumber *value = TGOnegramContactStatuses[[[NSString alloc] initWithFormat:@"%lld", (long long)userId]];
        return value == nil ? TGOnegramContactStatusNone : (TGOnegramContactStatus)[value intValue];
    }
}

@end
