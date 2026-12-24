#import "TGOnegramQuickReplies.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTLDynamic.h"
#import "TGStoriesSignals.h"
#import "TGTelegramNetworking.h"
#import "TLUpdates+TG.h"

@implementation TGOnegramQuickReply

- (instancetype)initWithShortcutId:(int32_t)shortcutId shortcut:(NSString *)shortcut count:(int32_t)count
{
    self = [super init];
    if (self != nil)
    {
        _shortcutId = shortcutId;
        _shortcut = shortcut;
        _count = count;
    }
    return self;
}

@end

static NSArray *TGOnegramCachedQuickReplies = nil;

@implementation TGOnegramQuickReplies

+ (NSArray *)cachedQuickReplies
{
    @synchronized (self)
    {
        return TGOnegramCachedQuickReplies;
    }
}

+ (TGOnegramQuickReply *)cachedQuickReplyForShortcut:(NSString *)shortcut
{
    NSString *normalized = [[shortcut stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    if ([normalized hasPrefix:@"/"])
        normalized = [normalized substringFromIndex:1];
    if (normalized.length == 0)
        return nil;
    for (TGOnegramQuickReply *quickReply in [self cachedQuickReplies])
    {
        if ([[quickReply.shortcut lowercaseString] isEqualToString:normalized])
            return quickReply;
    }
    return nil;
}

+ (SSignal *)quickReplies
{
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.getQuickReplies" parameters:@{@"hash": @0LL}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"messages.quickReplies"])
            return [SSignal fail:nil];
        NSMutableArray *quickReplies = [[NSMutableArray alloc] init];
        for (TGTLDynamicObject *item in [result arrayField:@"quick_replies"])
        {
            if (![item isKindOfClass:[TGTLDynamicObject class]])
                continue;
            NSString *shortcut = [item stringField:@"shortcut"];
            if (shortcut.length == 0)
                continue;
            [quickReplies addObject:[[TGOnegramQuickReply alloc] initWithShortcutId:[item int32Field:@"shortcut_id"] shortcut:shortcut count:[item int32Field:@"count"]]];
        }
        @synchronized (self)
        {
            TGOnegramCachedQuickReplies = quickReplies;
        }
        return [SSignal single:quickReplies];
    }];
}

+ (SSignal *)sendQuickReply:(TGOnegramQuickReply *)quickReply toPeerId:(int64_t)peerId
{
    id inputPeer = [TGStoriesSignals inputPeerForPeerId:peerId];
    if (inputPeer == nil || quickReply == nil)
        return [SSignal fail:nil];
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.getQuickReplyMessages" parameters:@{@"shortcut_id": @(quickReply.shortcutId), @"hash": @0LL}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        NSMutableArray *messageIds = [[NSMutableArray alloc] init];
        if ([result isKindOfClass:[TGTLDynamicObject class]])
        {
            for (TGTLDynamicObject *message in [result arrayField:@"messages"])
            {
                if ([message isKindOfClass:[TGTLDynamicObject class]] && [message int32Field:@"id"] > 0)
                    [messageIds addObject:@([message int32Field:@"id"])];
            }
        }
        if (messageIds.count == 0)
            return [SSignal fail:nil];
        [messageIds sortUsingSelector:@selector(compare:)];
        NSMutableArray *randomIds = [[NSMutableArray alloc] init];
        for (NSUInteger i = 0; i < messageIds.count; i++)
        {
            int64_t randomId = (int64_t)(((uint64_t)arc4random() << 32) | arc4random());
            [randomIds addObject:@(randomId)];
        }
        NSDictionary *parameters = @{@"peer": inputPeer, @"shortcut_id": @(quickReply.shortcutId), @"id": messageIds, @"random_id": randomIds};
        return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.sendQuickReplyMessages" parameters:parameters dynamicTypes:[NSSet set]] mapToSignal:^SSignal *(id updates)
        {
            if (![updates isKindOfClass:[TLUpdates class]])
                return [SSignal fail:nil];
            [[TGTelegramNetworking instance] addUpdates:updates];
            return [SSignal single:@true];
        }];
    }];
}

@end
