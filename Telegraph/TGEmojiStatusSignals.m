#import "TGEmojiStatusSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGChannelManagementSignals.h"
#import "TGCustomEmojiThumbnail.h"
#import "TGDatabase.h"
#import "TGTelegramNetworking.h"
#import "TGTelegraph.h"
#import "TGTLDynamic.h"
#import "TGUserDataRequestBuilder.h"

@implementation TGCollectibleEmojiItem

- (instancetype)initWithCollectibleId:(int64_t)collectibleId documentId:(int64_t)documentId title:(NSString *)title thumbnailUri:(NSString *)thumbnailUri
{
    self = [super initWithDocumentId:documentId alt:@"" thumbnailUri:thumbnailUri];
    if (self != nil)
    {
        _collectibleId = collectibleId;
        _title = title;
    }
    return self;
}

@end

@implementation TGEmojiStatusSignals

+ (SSignal *)statusesWithMethod:(NSString *)method
{
    NSSet *dynamicTypes = [NSSet setWithObjects:@"account.EmojiStatuses", @"EmojiStatus", nil];
    return [[[TGTLDynamicRpc requestSignalWithMethod:method parameters:@{@"hash": @(0)} dynamicTypes:dynamicTypes failOnFloodErrors:true] map:^id(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]])
            return @[];
        return [result arrayField:@"statuses"] ?: @[];
    }] catch:^SSignal *(__unused id error)
    {
        return [SSignal single:@[]];
    }];
}

+ (SSignal *)itemWithDocumentId:(int64_t)documentId builder:(TGCustomEmojiItem *(^)(NSString *thumbnailUri))builder
{
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        TGCustomEmojiLoadThumbnail(documentId, ^(NSString *thumbnailUri)
        {
            [subscriber putNext:thumbnailUri.length == 0 ? [NSNull null] : builder(thumbnailUri)];
            [subscriber putCompletion];
        });
        return nil;
    }];
}

+ (SSignal *)loadedItems:(NSArray *)itemSignals
{
    if (itemSignals.count == 0)
        return [SSignal single:@[]];
    return [[SSignal combineSignals:itemSignals] map:^id(NSArray *items)
    {
        NSMutableArray *loadedItems = [[NSMutableArray alloc] init];
        for (id item in items)
        {
            if ([item isKindOfClass:[TGCustomEmojiItem class]])
                [loadedItems addObject:item];
        }
        return loadedItems;
    }];
}

+ (SSignal *)suggestedStatusItems
{
    SSignal *statuses = [SSignal combineSignals:@[[self statusesWithMethod:@"account.getRecentEmojiStatuses"], [self statusesWithMethod:@"account.getDefaultEmojiStatuses"]]];
    return [statuses mapToSignal:^SSignal *(NSArray *lists)
    {
        NSMutableSet *addedDocumentIds = [[NSMutableSet alloc] init];
        NSMutableArray *itemSignals = [[NSMutableArray alloc] init];
        for (NSArray *list in lists)
        {
            for (TGTLDynamicObject *status in list)
            {
                if (![status isConstructor:@"emojiStatus"])
                    continue;
                int64_t documentId = [status int64Field:@"document_id"];
                if ([addedDocumentIds containsObject:@(documentId)])
                    continue;
                [addedDocumentIds addObject:@(documentId)];
                [itemSignals addObject:[self itemWithDocumentId:documentId builder:^TGCustomEmojiItem *(NSString *thumbnailUri)
                {
                    return [[TGCustomEmojiItem alloc] initWithDocumentId:documentId alt:@"" thumbnailUri:thumbnailUri];
                }]];
            }
        }
        return [self loadedItems:itemSignals];
    }];
}

+ (SSignal *)collectibleStatusItems
{
    return [[self statusesWithMethod:@"account.getCollectibleEmojiStatuses"] mapToSignal:^SSignal *(NSArray *statuses)
    {
        NSMutableArray *itemSignals = [[NSMutableArray alloc] init];
        for (TGTLDynamicObject *status in statuses)
        {
            if (![status isConstructor:@"emojiStatusCollectible"])
                continue;
            int64_t collectibleId = [status int64Field:@"collectible_id"];
            int64_t documentId = [status int64Field:@"document_id"];
            NSString *title = [status stringField:@"title"];
            [itemSignals addObject:[self itemWithDocumentId:documentId builder:^TGCustomEmojiItem *(NSString *thumbnailUri)
            {
                return [[TGCollectibleEmojiItem alloc] initWithCollectibleId:collectibleId documentId:documentId title:title thumbnailUri:thumbnailUri];
            }]];
        }
        return [self loadedItems:itemSignals];
    }];
}

+ (TGTLDynamicObject *)inputStatusWithDocumentId:(int64_t)documentId collectibleId:(int64_t)collectibleId until:(int32_t)until
{
    if (documentId == 0 && collectibleId == 0)
        return [TGTLDynamicObject objectWithConstructor:@"emojiStatusEmpty" fields:@{}];
    NSMutableDictionary *fields = [[NSMutableDictionary alloc] init];
    if (until > 0)
        fields[@"until"] = @(until);
    if (collectibleId != 0)
    {
        fields[@"collectible_id"] = @(collectibleId);
        return [TGTLDynamicObject objectWithConstructor:@"inputEmojiStatusCollectible" fields:fields];
    }
    fields[@"document_id"] = @(documentId);
    return [TGTLDynamicObject objectWithConstructor:@"emojiStatus" fields:fields];
}

+ (SSignal *)setStatusWithDocumentId:(int64_t)documentId collectibleId:(int64_t)collectibleId until:(int32_t)until peerId:(int64_t)peerId
{
    TGTLDynamicObject *status = [self inputStatusWithDocumentId:documentId collectibleId:collectibleId until:until];
    if (peerId != TGTelegraphInstance.clientUserId)
    {
        TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:peerId];
        if (conversation == nil)
            return [SSignal fail:nil];
        id inputChannel = [TGChannelManagementSignals inputChannelForPeerId:peerId accessHash:conversation.accessHash];
        return [[TGTLDynamicRpc requestSignalWithMethod:@"channels.updateEmojiStatus" parameters:@{@"channel": inputChannel, @"emoji_status": status} dynamicTypes:[NSSet set] failOnFloodErrors:true] mapToSignal:^SSignal *(id updates)
        {
            [[TGTelegramNetworking instance] addUpdates:updates];
            return [SSignal complete];
        }];
    }
    return [[TGTLDynamicRpc requestSignalWithMethod:@"account.updateEmojiStatus" parameters:@{@"emoji_status": status} dynamicTypes:nil failOnFloodErrors:true] mapToSignal:^SSignal *(__unused id result)
    {
        TGUser *user = [[TGDatabaseInstance() loadUser:peerId] copy];
        if (user != nil)
        {
            user.emojiStatusId = documentId;
            user.emojiStatusCollectibleId = collectibleId;
            user.emojiStatusUntil = until;
            [TGUserDataRequestBuilder executeUserObjectsUpdate:@[user]];
        }
        return [SSignal complete];
    }];
}

@end
