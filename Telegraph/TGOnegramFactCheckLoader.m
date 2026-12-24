#import "TGOnegramFactCheckLoader.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageViewCountContentProperty.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#import "TGDatabase.h"
#import "TGDatabaseUpdateMessage.h"
#import "TGTLDynamic.h"
#import "TGStoriesSignals.h"

static const NSUInteger TGOnegramFactCheckBatchLimit = 100;

@implementation TGOnegramFactCheckLoader

+ (NSMutableSet *)requestedKeys
{
    static NSMutableSet *keys = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        keys = [[NSMutableSet alloc] init];
    });
    return keys;
}

+ (bool)messageNeedsFactCheck:(id)message
{
    if (![message isKindOfClass:[TGMessage class]])
        return false;
    TGMessage *concreteMessage = message;
    if (concreteMessage.mid <= 0 || concreteMessage.mid >= TGMessageLocalMidBaseline)
        return false;
    TGMessageFactCheckContentProperty *factCheck = concreteMessage.contentProperties[TGMessageFactCheckContentPropertyKey];
    return [factCheck isKindOfClass:[TGMessageFactCheckContentProperty class]] && factCheck.text.length == 0;
}

+ (NSString *)textOfObject:(id)object
{
    if ([object isKindOfClass:[NSString class]])
        return object;
    if ([object isKindOfClass:[TGTLDynamicObject class]])
        return [(TGTLDynamicObject *)object stringField:@"text"];
    if ([object respondsToSelector:@selector(text)])
    {
        id text = [(NSObject *)object valueForKey:@"text"];
        return [text isKindOfClass:[NSString class]] ? text : nil;
    }
    return nil;
}

+ (void)loadFactChecksForMessages:(NSArray *)messages peerId:(int64_t)peerId
{
    if (peerId == 0 || TGPeerIdIsSecretChat(peerId))
        return;
    NSMutableArray *pending = [[NSMutableArray alloc] init];
    @synchronized ([self requestedKeys])
    {
        for (TGMessage *message in messages)
        {
            if (![self messageNeedsFactCheck:message])
                continue;
            NSString *key = [[NSString alloc] initWithFormat:@"%lld:%d", (long long)peerId, (int)message.mid];
            if ([[self requestedKeys] containsObject:key])
                continue;
            [[self requestedKeys] addObject:key];
            [pending addObject:message];
        }
    }
    if (pending.count == 0)
        return;
    id inputPeer = [TGStoriesSignals inputPeerForPeerId:peerId];
    if (inputPeer == nil)
    {
        [self forgetMessages:pending peerId:peerId];
        return;
    }
    for (NSUInteger offset = 0; offset < pending.count; offset += TGOnegramFactCheckBatchLimit)
    {
        NSArray *batch = [pending subarrayWithRange:NSMakeRange(offset, MIN(TGOnegramFactCheckBatchLimit, pending.count - offset))];
        NSMutableArray *messageIds = [[NSMutableArray alloc] init];
        for (TGMessage *message in batch)
            [messageIds addObject:@(message.mid)];
        [[TGTLDynamicRpc requestSignalWithMethod:@"messages.getFactCheck" parameters:@{@"peer": inputPeer, @"msg_id": messageIds}] startWithNext:^(id result)
        {
            [self applyResult:result toMessages:batch peerId:peerId];
        } error:^(__unused id error)
        {
            [self forgetMessages:batch peerId:peerId];
        } completed:nil];
    }
}

+ (void)forgetMessages:(NSArray *)messages peerId:(int64_t)peerId
{
    @synchronized ([self requestedKeys])
    {
        for (TGMessage *message in messages)
            [[self requestedKeys] removeObject:[[NSString alloc] initWithFormat:@"%lld:%d", (long long)peerId, (int)message.mid]];
    }
}

+ (void)applyResult:(id)result toMessages:(NSArray *)messages peerId:(int64_t)peerId
{
    NSArray *factChecks = [result isKindOfClass:[NSArray class]] ? result : nil;
    if (factChecks.count != messages.count)
    {
        [self forgetMessages:messages peerId:peerId];
        return;
    }
    NSMutableArray *updates = [[NSMutableArray alloc] init];
    for (NSUInteger index = 0; index < messages.count; index++)
    {
        TGTLDynamicObject *factCheck = [factChecks[index] isKindOfClass:[TGTLDynamicObject class]] ? factChecks[index] : nil;
        NSString *text = [self textOfObject:[factCheck field:@"text"]];
        if (text.length == 0)
            continue;
        NSString *country = [factCheck stringField:@"country"];
        TGMessage *stored = [TGDatabaseInstance() loadMessageWithMid:((TGMessage *)messages[index]).mid peerId:peerId] ?: messages[index];
        TGMessage *updated = [stored copy];
        NSMutableDictionary *properties = [[NSMutableDictionary alloc] initWithDictionary:updated.contentProperties ?: @{}];
        properties[TGMessageFactCheckContentPropertyKey] = [[TGMessageFactCheckContentProperty alloc] initWithCountry:country text:text];
        updated.contentProperties = properties;
        [updates addObject:[[TGDatabaseUpdateMessageWithMessage alloc] initWithPeerId:peerId messageId:updated.mid message:updated dispatchEdited:true]];
    }
    if (updates.count != 0)
        [TGDatabaseInstance() transactionUpdateMessages:updates updateConversationDatas:nil];
}

@end
