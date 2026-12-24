#import "TGOnegramPeerRules.h"

#import "TGOnegramSettings.h"

static NSString *const TGOnegramPeerRulePeerKey = @"peer";
static NSString *const TGOnegramPeerRuleValueKey = @"value";

@implementation TGOnegramPeerRules

+ (NSMutableDictionary *)indexes
{
    static NSMutableDictionary *indexes = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        indexes = [[NSMutableDictionary alloc] init];
    });
    return indexes;
}

+ (NSDictionary *)indexForKey:(NSString *)key
{
    return [self indexForKey:key entries:[TGOnegramSettings arrayForKey:key] cacheKey:key];
}

+ (NSDictionary *)indexForKey:(NSString *)__unused key entries:(NSArray *)entries cacheKey:(NSString *)cacheKey
{
    @synchronized ([self indexes])
    {
        NSArray *cached = [self indexes][cacheKey];
        if (cached != nil && cached[0] == entries)
            return cached[1];

        NSMutableDictionary *index = [[NSMutableDictionary alloc] init];
        for (id entry in entries)
        {
            if (![entry isKindOfClass:[NSDictionary class]])
                continue;
            NSNumber *peerId = entry[TGOnegramPeerRulePeerKey];
            NSNumber *value = entry[TGOnegramPeerRuleValueKey];
            if ([peerId isKindOfClass:[NSNumber class]] && [value isKindOfClass:[NSNumber class]] && [value integerValue] != 0)
                index[@([peerId longLongValue])] = value;
        }
        [self indexes][cacheKey] = @[entries ?: @[], index];
        return index;
    }
}

+ (NSInteger)valueForPeerId:(int64_t)peerId key:(NSString *)key
{
    if (peerId == 0)
        return 0;
    return [[self indexForKey:key][@(peerId)] integerValue];
}

+ (NSInteger)valueForPeerId:(int64_t)peerId key:(NSString *)key userId:(int64_t)userId
{
    if (peerId == 0)
        return 0;
    NSString *cacheKey = [[NSString alloc] initWithFormat:@"%@#%lld", key, (long long)userId];
    return [[self indexForKey:key entries:[TGOnegramSettings arrayForKey:key userId:userId] cacheKey:cacheKey][@(peerId)] integerValue];
}

+ (void)setValue:(NSInteger)value forPeerId:(int64_t)peerId key:(NSString *)key
{
    if (peerId == 0)
        return;
    NSMutableArray *entries = [[NSMutableArray alloc] init];
    for (id entry in [TGOnegramSettings arrayForKey:key])
    {
        if ([entry isKindOfClass:[NSDictionary class]] && [entry[TGOnegramPeerRulePeerKey] isKindOfClass:[NSNumber class]] && [entry[TGOnegramPeerRulePeerKey] longLongValue] != peerId)
            [entries addObject:entry];
    }
    if (value != 0)
        [entries addObject:@{TGOnegramPeerRulePeerKey: @(peerId), TGOnegramPeerRuleValueKey: @(value)}];
    [TGOnegramSettings setArray:entries forKey:key];
}

+ (NSArray *)peerIdsForKey:(NSString *)key
{
    NSMutableArray *peerIds = [[NSMutableArray alloc] init];
    for (id entry in [TGOnegramSettings arrayForKey:key])
    {
        if ([entry isKindOfClass:[NSDictionary class]] && [entry[TGOnegramPeerRulePeerKey] isKindOfClass:[NSNumber class]] && [entry[TGOnegramPeerRuleValueKey] integerValue] != 0)
            [peerIds addObject:@([entry[TGOnegramPeerRulePeerKey] longLongValue])];
    }
    return peerIds;
}

+ (void)removeAllForKey:(NSString *)key
{
    [TGOnegramSettings setArray:@[] forKey:key];
}

@end
