#import "TGPostSearchSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TL/TLMetaScheme.h"

#import "TGConversation+Telegraph.h"
#import "TGDatabase.h"
#import "TGMessage+Telegraph.h"
#import "TGStoriesSignals.h"
#import "TGTLDynamic.h"

@implementation TGPostSearchLimits

- (instancetype)initWithObject:(TGTLDynamicObject *)object
{
    self = [super init];
    if (self != nil)
    {
        _dailyFreeSearches = [object int32Field:@"total_daily"];
        _remainingFreeSearches = [object int32Field:@"remains"];
        _unlockDate = [object int32Field:@"wait_till"];
        _starsPrice = [object int64Field:@"stars_amount"];
        _queryIsFree = [object flag:@"query_is_free"];
    }
    return self;
}

@end

@implementation TGPostSearchPage

- (instancetype)initWithPosts:(NSArray *)posts totalCount:(int32_t)totalCount nextRate:(int32_t)nextRate completed:(bool)completed limits:(TGPostSearchLimits *)limits
{
    self = [super init];
    if (self != nil)
    {
        _posts = posts;
        _totalCount = totalCount;
        _nextRate = nextRate;
        _completed = completed;
        _limits = limits;
    }
    return self;
}

@end

@implementation TGPostSearchSignals

+ (SSignal *)limitsForQuery:(NSString *)query
{
    NSDictionary *parameters = query.length == 0 ? @{} : @{@"query": query};
    return [[TGTLDynamicRpc requestSignalWithMethod:@"channels.checkSearchPostsFlood" parameters:parameters dynamicTypes:nil failOnFloodErrors:true] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]])
            return [SSignal fail:nil];
        return [SSignal single:[[TGPostSearchLimits alloc] initWithObject:result]];
    }];
}

+ (SSignal *)postsWithHashtag:(NSString *)hashtag nextRate:(int32_t)nextRate lastPost:(TGConversation *)lastPost limit:(int32_t)limit
{
    if (hashtag.length < 2)
        return [SSignal single:[[TGPostSearchPage alloc] initWithPosts:@[] totalCount:0 nextRate:0 completed:true limits:nil]];
    return [self postsWithParameters:@{@"hashtag": hashtag} nextRate:nextRate lastPost:lastPost limit:limit];
}

+ (SSignal *)postsWithQuery:(NSString *)query allowedStars:(int64_t)allowedStars nextRate:(int32_t)nextRate lastPost:(TGConversation *)lastPost limit:(int32_t)limit
{
    NSMutableDictionary *parameters = [[NSMutableDictionary alloc] initWithObjectsAndKeys:query ?: @"", @"query", nil];
    if (allowedStars > 0)
        parameters[@"allow_paid_stars"] = @(allowedStars);
    return [self postsWithParameters:parameters nextRate:nextRate lastPost:lastPost limit:limit];
}

+ (SSignal *)postsWithParameters:(NSDictionary *)searchParameters nextRate:(int32_t)nextRate lastPost:(TGConversation *)lastPost limit:(int32_t)limit
{
    id offsetPeer = lastPost == nil ? nil : [TGStoriesSignals inputPeerForPeerId:lastPost.conversationId];
    int32_t offsetId = [lastPost.additionalProperties[@"searchMessageId"] intValue];
    if (offsetPeer == nil)
        offsetPeer = [[TLInputPeer$inputPeerEmpty alloc] init];

    NSMutableDictionary *parameters = [[NSMutableDictionary alloc] initWithDictionary:searchParameters];
    parameters[@"offset_rate"] = @(nextRate);
    parameters[@"offset_peer"] = offsetPeer;
    parameters[@"offset_id"] = @(offsetId);
    parameters[@"limit"] = @(limit);
    NSSet *dynamicTypes = [NSSet setWithObjects:@"messages.Messages", @"SearchPostsFlood", nil];
    return [[[TGTLDynamicRpc requestSignalWithMethod:@"channels.searchPosts" parameters:parameters dynamicTypes:dynamicTypes failOnFloodErrors:true] deliverOn:[SQueue wrapConcurrentNativeQueue:[TGDatabaseInstance() databaseQueue]]] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]])
            return [SSignal fail:nil];
        return [SSignal single:[self pageFromResult:result]];
    }];
}

+ (TGPostSearchPage *)pageFromResult:(TGTLDynamicObject *)result
{
    NSArray *chats = [result arrayField:@"chats"];
    [TGStoriesSignals processUsers:[result arrayField:@"users"] chats:chats];

    NSMutableDictionary *conversations = [[NSMutableDictionary alloc] init];
    for (id chat in chats)
    {
        if (![chat isKindOfClass:[TLChat class]])
            continue;
        TGConversation *conversation = [[TGConversation alloc] initWithTelegraphChatDesc:chat];
        if (conversation != nil)
            conversations[@(conversation.conversationId)] = conversation;
    }

    NSArray *messages = [result arrayField:@"messages"];
    bool sliced = [result isConstructor:@"messages.messagesSlice"];
    int32_t totalCount = [result isConstructor:@"messages.messages"] ? (int32_t)messages.count : [result int32Field:@"count"];
    NSMutableArray *posts = [[NSMutableArray alloc] init];
    for (id messageDesc in messages)
    {
        if (![messageDesc isKindOfClass:[TLMessage class]])
            continue;
        TGMessage *message = [[TGMessage alloc] initWithTelegraphMessageDesc:messageDesc];
        TGConversation *conversation = [conversations[@(message.cid)] copy];
        if (message.mid == 0 || conversation == nil)
            continue;
        [conversation mergeMessage:message];
        conversation.additionalProperties = @{@"searchMessageId": @(message.mid), @"totalCount": @(totalCount)};
        [posts addObject:conversation];
    }

    TGTLDynamicObject *flood = [result objectField:@"search_flood"];
    TGPostSearchLimits *limits = flood == nil ? nil : [[TGPostSearchLimits alloc] initWithObject:flood];
    return [[TGPostSearchPage alloc] initWithPosts:posts totalCount:totalCount nextRate:[result int32Field:@"next_rate"] completed:!sliced || posts.count == 0 limits:limits];
}

@end
