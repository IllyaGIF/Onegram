#import "TGOnegramActivityLog.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAppDelegate.h"
#import "TGTelegraph.h"

static const NSUInteger TGOnegramActivityLogCheckpointLimit = 500;

static NSMutableDictionary *TGOnegramActivityLastOnline = nil;
static NSMutableDictionary *TGOnegramActivityReadCheckpoints = nil;
static int64_t TGOnegramActivityUserId = 0;
static bool TGOnegramActivityPersistScheduled = false;

@implementation TGOnegramActivityLog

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

+ (NSString *)pathForUserId:(int64_t)userId
{
    return [[TGAppDelegate documentsPath] stringByAppendingPathComponent:[[NSString alloc] initWithFormat:@"onegram-activity-%lld.plist", (long long)userId]];
}

+ (void)loadIfNeededLocked
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    if (TGOnegramActivityLastOnline != nil && TGOnegramActivityUserId == userId)
        return;
    TGOnegramActivityUserId = userId;
    TGOnegramActivityLastOnline = [[NSMutableDictionary alloc] init];
    TGOnegramActivityReadCheckpoints = [[NSMutableDictionary alloc] init];
    if (userId == 0)
        return;
    NSDictionary *stored = [[NSDictionary alloc] initWithContentsOfFile:[self pathForUserId:userId]];
    NSDictionary *online = stored[@"online"];
    if ([online isKindOfClass:[NSDictionary class]])
    {
        [online enumerateKeysAndObjectsUsingBlock:^(id key, id value, __unused BOOL *stop)
        {
            if ([key isKindOfClass:[NSString class]] && [value isKindOfClass:[NSNumber class]])
                TGOnegramActivityLastOnline[key] = value;
        }];
    }
    NSDictionary *reads = stored[@"read"];
    if ([reads isKindOfClass:[NSDictionary class]])
    {
        [reads enumerateKeysAndObjectsUsingBlock:^(id key, id value, __unused BOOL *stop)
        {
            if ([key isKindOfClass:[NSString class]] && [value isKindOfClass:[NSArray class]])
                TGOnegramActivityReadCheckpoints[key] = [[NSMutableArray alloc] initWithArray:value];
        }];
    }
}

+ (void)schedulePersistLocked
{
    if (TGOnegramActivityPersistScheduled || TGOnegramActivityUserId == 0)
        return;
    TGOnegramActivityPersistScheduled = true;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.0 * NSEC_PER_SEC)), dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^
    {
        NSDictionary *state = nil;
        NSString *path = nil;
        @synchronized ([self lock])
        {
            TGOnegramActivityPersistScheduled = false;
            NSMutableDictionary *reads = [[NSMutableDictionary alloc] init];
            [TGOnegramActivityReadCheckpoints enumerateKeysAndObjectsUsingBlock:^(id key, NSArray *value, __unused BOOL *stop)
            {
                reads[key] = [[NSArray alloc] initWithArray:value];
            }];
            state = @{@"online": [[NSDictionary alloc] initWithDictionary:TGOnegramActivityLastOnline], @"read": reads};
            path = [self pathForUserId:TGOnegramActivityUserId];
        }
        NSString *errorString = nil;
        NSData *data = [NSPropertyListSerialization dataFromPropertyList:state format:NSPropertyListBinaryFormat_v1_0 errorDescription:&errorString];
        if (data == nil || ![data writeToFile:path atomically:true])
            TGLog(@"[Onegram] activity log write failed: %@", errorString);
    });
}

+ (void)recordOnline:(bool)online lastSeen:(int32_t)lastSeen userId:(int64_t)userId
{
    if (userId == 0)
        return;
    int32_t date = 0;
    if (online)
        date = (int32_t)[[NSDate date] timeIntervalSince1970];
    else if (lastSeen > 0)
        date = lastSeen;
    if (date == 0)
        return;
    @synchronized ([self lock])
    {
        [self loadIfNeededLocked];
        if (TGOnegramActivityUserId == 0 || userId == TGOnegramActivityUserId)
            return;
        NSString *key = [[NSString alloc] initWithFormat:@"%lld", (long long)userId];
        int32_t previous = [TGOnegramActivityLastOnline[key] intValue];
        if (date <= previous || (online && date - previous < 60))
            return;
        TGOnegramActivityLastOnline[key] = @(date);
        [self schedulePersistLocked];
    }
}

+ (void)recordOutgoingReadInPeerId:(int64_t)peerId maxMessageId:(int32_t)maxMessageId
{
    if (peerId == 0 || maxMessageId <= 0)
        return;
    int32_t now = (int32_t)[[NSDate date] timeIntervalSince1970];
    @synchronized ([self lock])
    {
        [self loadIfNeededLocked];
        if (TGOnegramActivityUserId == 0)
            return;
        NSString *key = [[NSString alloc] initWithFormat:@"%lld", (long long)peerId];
        NSMutableArray *checkpoints = TGOnegramActivityReadCheckpoints[key];
        if (checkpoints == nil)
        {
            checkpoints = [[NSMutableArray alloc] init];
            TGOnegramActivityReadCheckpoints[key] = checkpoints;
        }
        NSArray *last = checkpoints.lastObject;
        if (last != nil && [last[0] intValue] >= maxMessageId)
            return;
        [checkpoints addObject:@[@(maxMessageId), @(now)]];
        while (checkpoints.count > TGOnegramActivityLogCheckpointLimit)
            [checkpoints removeObjectAtIndex:0];
        [self schedulePersistLocked];
    }
}

+ (int32_t)lastOnlineDateForUserId:(int64_t)userId
{
    @synchronized ([self lock])
    {
        [self loadIfNeededLocked];
        return [TGOnegramActivityLastOnline[[[NSString alloc] initWithFormat:@"%lld", (long long)userId]] intValue];
    }
}

+ (int32_t)readDateForMessageId:(int32_t)messageId peerId:(int64_t)peerId
{
    @synchronized ([self lock])
    {
        [self loadIfNeededLocked];
        NSArray *checkpoints = TGOnegramActivityReadCheckpoints[[[NSString alloc] initWithFormat:@"%lld", (long long)peerId]];
        NSArray *first = checkpoints.count == 0 ? nil : checkpoints[0];
        if (first == nil || messageId <= 0)
            return 0;
        NSInteger previousMax = 0;
        for (NSArray *checkpoint in checkpoints)
        {
            NSInteger maxId = [checkpoint[0] intValue];
            if (messageId <= maxId && messageId > previousMax && previousMax != 0)
                return [checkpoint[1] intValue];
            previousMax = maxId;
        }
        return 0;
    }
}

+ (void)clear
{
    @synchronized ([self lock])
    {
        [self loadIfNeededLocked];
        [TGOnegramActivityLastOnline removeAllObjects];
        [TGOnegramActivityReadCheckpoints removeAllObjects];
        [self schedulePersistLocked];
    }
}

@end
