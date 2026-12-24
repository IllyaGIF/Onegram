#import "TGOnegramGhostReceipts.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"

#import "TGAppDelegate.h"
#import "TGTelegraph.h"
#import "TGDatabase.h"
#import "TGOnegramSettings.h"

static const int TGOnegramGhostReceiptMention = 1 << 0;
static const int TGOnegramGhostReceiptExpiringMedia = 1 << 1;

@implementation TGOnegramGhostReceipts

static NSMutableDictionary *TGOnegramGhostReceiptsByPeer = nil;
static int64_t TGOnegramGhostReceiptsUserId = 0;
static bool TGOnegramGhostReceiptsPersistScheduled = false;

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
    return [[TGAppDelegate documentsPath] stringByAppendingPathComponent:[[NSString alloc] initWithFormat:@"onegram-ghost-receipts-%lld.plist", (long long)userId]];
}

+ (NSString *)keyForPeerId:(int64_t)peerId
{
    return [[NSString alloc] initWithFormat:@"%lld", (long long)peerId];
}

+ (NSString *)keyForMessageId:(int32_t)messageId
{
    return [[NSString alloc] initWithFormat:@"%d", (int)messageId];
}

+ (void)loadIfNeeded
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    if (TGOnegramGhostReceiptsByPeer != nil && TGOnegramGhostReceiptsUserId == userId)
        return;

    TGOnegramGhostReceiptsUserId = userId;
    TGOnegramGhostReceiptsByPeer = [[NSMutableDictionary alloc] init];
    NSDictionary *stored = [[NSDictionary alloc] initWithContentsOfFile:[self storagePathForUserId:userId]];
    for (NSString *peerKey in stored)
    {
        NSDictionary *receipts = stored[peerKey];
        if ([peerKey isKindOfClass:[NSString class]] && [receipts isKindOfClass:[NSDictionary class]] && receipts.count != 0)
            TGOnegramGhostReceiptsByPeer[peerKey] = [[NSMutableDictionary alloc] initWithDictionary:receipts];
    }
}

+ (NSDictionary *)snapshot
{
    NSMutableDictionary *snapshot = [[NSMutableDictionary alloc] init];
    for (NSString *peerKey in TGOnegramGhostReceiptsByPeer)
        snapshot[peerKey] = [[NSDictionary alloc] initWithDictionary:TGOnegramGhostReceiptsByPeer[peerKey]];
    return snapshot;
}

+ (void)schedulePersist
{
    if (TGOnegramGhostReceiptsPersistScheduled)
        return;
    TGOnegramGhostReceiptsPersistScheduled = true;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^
    {
        NSDictionary *serialized = nil;
        NSString *path = nil;
        @synchronized ([self lock])
        {
            TGOnegramGhostReceiptsPersistScheduled = false;
            serialized = [self snapshot];
            path = [self storagePathForUserId:TGOnegramGhostReceiptsUserId];
            [serialized writeToFile:path atomically:true];
        }
    });
}

+ (int)flagsForMessageId:(int32_t)messageId peerId:(int64_t)peerId
{
    if (messageId == 0 || peerId == 0)
        return -1;
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        if (TGOnegramGhostReceiptsByPeer.count == 0)
            return -1;
        NSNumber *flags = TGOnegramGhostReceiptsByPeer[[self keyForPeerId:peerId]][[self keyForMessageId:messageId]];
        return flags != nil ? [flags intValue] : -1;
    }
}

+ (bool)suppressContentReadOfMessageId:(int32_t)messageId peerId:(int64_t)peerId mention:(bool)mention expiringMedia:(bool)expiringMedia
{
    if (![TGOnegramSettings boolForKey:TGOnegramSettingGhostNoContentRead] || TGPeerIdIsSecretChat(peerId))
        return false;

    int flags = (mention ? TGOnegramGhostReceiptMention : 0) | (expiringMedia ? TGOnegramGhostReceiptExpiringMedia : 0);
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        NSString *peerKey = [self keyForPeerId:peerId];
        NSString *messageKey = [self keyForMessageId:messageId];
        NSMutableDictionary *receipts = TGOnegramGhostReceiptsByPeer[peerKey];
        if (receipts == nil)
        {
            receipts = [[NSMutableDictionary alloc] init];
            TGOnegramGhostReceiptsByPeer[peerKey] = receipts;
        }
        NSNumber *storedFlags = receipts[messageKey];
        if (storedFlags == nil || ([storedFlags intValue] | flags) != [storedFlags intValue])
        {
            receipts[messageKey] = @([storedFlags intValue] | flags);
            [self schedulePersist];
        }
    }
    return true;
}

+ (bool)isSuppressedMessageId:(int32_t)messageId peerId:(int64_t)peerId
{
    return [self flagsForMessageId:messageId peerId:peerId] >= 0;
}

+ (bool)isConsumedMessageId:(int32_t)messageId peerId:(int64_t)peerId
{
    int flags = [self flagsForMessageId:messageId peerId:peerId];
    return flags >= 0 && (flags & TGOnegramGhostReceiptExpiringMedia) != 0;
}

+ (int32_t)suppressedMentionCountForPeerId:(int64_t)peerId
{
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        int32_t count = 0;
        for (NSNumber *flags in [TGOnegramGhostReceiptsByPeer[[self keyForPeerId:peerId]] allValues])
        {
            if (([flags intValue] & TGOnegramGhostReceiptMention) != 0)
                count++;
        }
        return count;
    }
}

+ (NSUInteger)pendingReceiptCount
{
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        NSUInteger count = 0;
        for (NSString *peerKey in TGOnegramGhostReceiptsByPeer)
            count += ((NSDictionary *)TGOnegramGhostReceiptsByPeer[peerKey]).count;
        return count;
    }
}

+ (void)sendSuppressedReceiptsIfAllowed
{
    if ([TGOnegramSettings boolForKey:TGOnegramSettingGhostNoContentRead])
        return;

    NSDictionary *pending = nil;
    @synchronized ([self lock])
    {
        [self loadIfNeeded];
        if (TGOnegramGhostReceiptsByPeer.count == 0)
            return;
        pending = [self snapshot];
        [TGOnegramGhostReceiptsByPeer removeAllObjects];
        [self schedulePersist];
    }

    NSMutableArray *actions = [[NSMutableArray alloc] init];
    for (NSString *peerKey in pending)
    {
        int64_t peerId = [peerKey longLongValue];
        int32_t conversationType = 0;
        int64_t conversationPeerId = 0;
        if (TGPeerIdIsChannel(peerId))
        {
            conversationType = 1;
            conversationPeerId = TGChannelIdFromPeerId(peerId);
        }
        for (NSString *messageKey in pending[peerKey])
        {
            TGDatabaseAction action = { .type = TGDatabaseActionReadMessageContents, .subject = [messageKey intValue], .arg0 = conversationPeerId, .arg1 = conversationType};
            [actions addObject:[[NSValue alloc] initWithBytes:&action objCType:@encode(TGDatabaseAction)]];
        }
    }
    if (actions.count == 0)
        return;

    [TGDatabaseInstance() storeQueuedActions:actions];
    [ActionStageInstance() requestActor:@"/tg/service/synchronizeactionqueue/(global)" options:nil watcher:TGTelegraphInstance];
}

@end
