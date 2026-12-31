#import "TGIconBadge.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGDatabase.h"

static NSString *const TGIconBadgeIncludesMutedKey = @"iconBadgeIncludesMuted";
static NSString *const TGIconBadgeExcludesChannelsKey = @"iconBadgeExcludesChannels";
static NSString *const TGIconBadgeCountsMessagesKey = @"iconBadgeCountsMessages";

static bool TGIconBadgeUpdateScheduled = false;

@implementation TGIconBadge

+ (bool)includesMutedChats
{
    return [[NSUserDefaults standardUserDefaults] boolForKey:TGIconBadgeIncludesMutedKey];
}

+ (void)setIncludesMutedChats:(bool)includesMutedChats
{
    [self setValue:includesMutedChats forSetting:TGIconBadgeIncludesMutedKey];
}

+ (bool)includesChannels
{
    return ![[NSUserDefaults standardUserDefaults] boolForKey:TGIconBadgeExcludesChannelsKey];
}

+ (void)setIncludesChannels:(bool)includesChannels
{
    [self setValue:!includesChannels forSetting:TGIconBadgeExcludesChannelsKey];
}

+ (bool)countsMessages
{
    return [[NSUserDefaults standardUserDefaults] boolForKey:TGIconBadgeCountsMessagesKey];
}

+ (void)setCountsMessages:(bool)countsMessages
{
    [self setValue:countsMessages forSetting:TGIconBadgeCountsMessagesKey];
}

+ (void)setValue:(bool)value forSetting:(NSString *)key
{
    [[NSUserDefaults standardUserDefaults] setBool:value forKey:key];
    [self scheduleUpdate];
}

+ (void)reset
{
    for (NSString *key in @[TGIconBadgeIncludesMutedKey, TGIconBadgeExcludesChannelsKey, TGIconBadgeCountsMessagesKey])
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:key];
    [self scheduleUpdate];
}

+ (bool)matchesUnreadChatsCount
{
    return ![self includesMutedChats] && [self includesChannels] && ![self countsMessages];
}

+ (void)setNumber:(NSInteger)number
{
    [[UIApplication sharedApplication] setApplicationIconBadgeNumber:MAX(0, number)];
}

+ (void)updateWithUnreadChatsCount:(int)unreadChatsCount
{
    if ([self matchesUnreadChatsCount])
        [self setNumber:unreadChatsCount];
    else
        [self scheduleUpdate];
}

+ (void)updateWithServerCount:(NSInteger)serverCount
{
    if ([self matchesUnreadChatsCount])
        [self setNumber:serverCount];
    else
        [self scheduleUpdate];
}

+ (void)conversationsChanged
{
    if ([self matchesUnreadChatsCount])
        return;
    TGDispatchOnMainThread(^
    {
        if ([UIApplication sharedApplication].applicationState != UIApplicationStateActive)
            [self scheduleUpdate];
    });
}

+ (void)scheduleUpdate
{
    TGDispatchOnMainThread(^
    {
        if (TGIconBadgeUpdateScheduled)
            return;
        TGIconBadgeUpdateScheduled = true;
        bool includesMutedChats = [self includesMutedChats];
        bool includesChannels = [self includesChannels];
        bool countsMessages = [self countsMessages];
        [TGDatabaseInstance() dispatchOnDatabaseThread:^
        {
            int count = [TGDatabaseInstance() unreadCountIncludingMutedChats:includesMutedChats includingChannels:includesChannels countingMessages:countsMessages];
            TGDispatchOnMainThread(^
            {
                TGIconBadgeUpdateScheduled = false;
                [self setNumber:count];
            });
        } synchronous:false];
    });
}

@end
