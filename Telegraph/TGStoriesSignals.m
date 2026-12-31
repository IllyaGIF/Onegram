#import "TGStoriesSignals.h"
#import "TGFormattedCaption.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTLDynamic.h"
#import "TGStoryItem.h"
#import "TGTelegraph.h"
#import "TGDatabase.h"
#import "TGUserDataRequestBuilder.h"
#import "TGConversation+Telegraph.h"
#import "TL/TLMetaScheme.h"
#import "TGSharedPhotoSignals.h"
#import "TGSharedVideoSignals.h"
#import "TGSharedMediaUtils.h"
#import "TGTelegramNetworking.h"
#import "TLRPCmessages_sendMessage_manual.h"

@implementation TGStoriesPage

- (instancetype)initWithTotalCount:(int32_t)totalCount stories:(NSArray *)stories pinnedToTopIds:(NSArray *)pinnedToTopIds
{
    self = [super init];
    if (self != nil)
    {
        _totalCount = totalCount;
        _stories = stories == nil ? @[] : stories;
        _pinnedToTopIds = pinnedToTopIds == nil ? @[] : pinnedToTopIds;
    }
    return self;
}

@end

@implementation TGAllStoriesResult

- (instancetype)initWithNotModified:(bool)notModified hasMore:(bool)hasMore state:(NSString *)state peerStories:(NSArray *)peerStories
{
    self = [super init];
    if (self != nil)
    {
        _notModified = notModified;
        _hasMore = hasMore;
        _state = state;
        _peerStories = peerStories == nil ? @[] : peerStories;
    }
    return self;
}

@end

@implementation TGStoryViewer

- (instancetype)initWithUserId:(int64_t)userId date:(int32_t)date hasReaction:(bool)hasReaction reaction:(NSString *)reaction blocked:(bool)blocked
{
    self = [super init];
    if (self != nil)
    {
        _userId = userId;
        _date = date;
        _hasReaction = hasReaction;
        _reaction = reaction;
        _blocked = blocked;
    }
    return self;
}

@end

@implementation TGStoryViewersPage

- (instancetype)initWithCount:(int32_t)count viewsCount:(int32_t)viewsCount reactionsCount:(int32_t)reactionsCount viewers:(NSArray *)viewers nextOffset:(NSString *)nextOffset
{
    self = [super init];
    if (self != nil)
    {
        _count = count;
        _viewsCount = viewsCount;
        _reactionsCount = reactionsCount;
        _viewers = viewers == nil ? @[] : viewers;
        _nextOffset = nextOffset.length != 0 ? nextOffset : nil;
    }
    return self;
}

@end

static NSArray *TGStoriesCachedAvailableReactions = nil;

static NSArray *TGStoriesNumberArray(NSArray *values)
{
    NSMutableArray *numbers = [[NSMutableArray alloc] initWithCapacity:values.count];
    for (id value in values)
    {
        if ([value isKindOfClass:[NSNumber class]])
            [numbers addObject:value];
    }
    return numbers;
}

static int64_t TGStoriesRandomId(void)
{
    return (int64_t)(((uint64_t)arc4random() << 32) | (uint64_t)arc4random());
}

@implementation TGStoriesSignals

+ (id)inputPeerForPeerId:(int64_t)peerId
{
    if (peerId == TGTelegraphInstance.clientUserId)
        return [TGTLDynamicObject objectWithConstructor:@"inputPeerSelf" fields:nil];
    int64_t accessHash = 0;
    if (TGPeerIdIsChannel(peerId))
        accessHash = [TGDatabaseInstance() loadConversationWithId:peerId].accessHash;
    return [TGTelegraphInstance createInputPeerForConversation:peerId accessHash:accessHash];
}

+ (id)inputUserForUserId:(int64_t)userId
{
    if (userId == TGTelegraphInstance.clientUserId)
        return [TGTLDynamicObject objectWithConstructor:@"inputUserSelf" fields:nil];
    TGUser *user = [TGDatabaseInstance() loadUser:userId];
    if (user == nil)
        return nil;
    return [TGTLDynamicObject objectWithConstructor:@"inputUser" fields:@{@"user_id": @(TGUserIdFromPeerId(userId)), @"access_hash": @(user.phoneNumberHash)}];
}

+ (SSignal *)thumbnailForStory:(TGStoryItem *)story size:(CGSize)size
{
    if (story.image != nil)
        return [TGSharedPhotoSignals squarePhotoThumbnail:story.image ofSize:size threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] pixelProcessingBlock:nil downloadLargeImage:true placeholder:nil];
    if (story.video != nil)
        return [TGSharedVideoSignals squareVideoThumbnail:story.video ofSize:size threadPool:[TGSharedMediaUtils sharedMediaImageProcessingThreadPool] memoryCache:[TGSharedMediaUtils sharedMediaMemoryImageCache] pixelProcessingBlock:nil downloadLargeThumbnail:true];
    return [SSignal single:nil];
}

+ (void)processUsers:(NSArray *)users chats:(NSArray *)chats
{
    NSMutableArray *nativeUsers = [[NSMutableArray alloc] init];
    for (id user in users)
    {
        if ([user isKindOfClass:[TLUser class]])
            [nativeUsers addObject:user];
    }
    if (nativeUsers.count != 0)
        [TGUserDataRequestBuilder executeUserDataUpdate:nativeUsers];

    NSMutableArray *channels = [[NSMutableArray alloc] init];
    for (id chat in chats)
    {
        if (![chat isKindOfClass:[TLChat class]])
            continue;
        TGConversation *conversation = [[TGConversation alloc] initWithTelegraphChatDesc:chat];
        if (conversation != nil && TGPeerIdIsChannel(conversation.conversationId))
            [channels addObject:conversation];
    }
    if (channels.count != 0)
        [TGDatabaseInstance() updateChannels:channels];
}

+ (TGStoriesPage *)pageWithStoriesObject:(TGTLDynamicObject *)object peerId:(int64_t)peerId
{
    if (![object isConstructor:@"stories.stories"])
        return nil;
    [self processUsers:[object arrayField:@"users"] chats:[object arrayField:@"chats"]];
    NSMutableArray *stories = [[NSMutableArray alloc] init];
    for (TGTLDynamicObject *storyObject in [object arrayField:@"stories"])
    {
        TGStoryItem *item = [TGStoryItem storyItemWithObject:storyObject peerId:peerId];
        if (item != nil)
            [stories addObject:item];
    }
    return [[TGStoriesPage alloc] initWithTotalCount:[object int32Field:@"count"] stories:stories pinnedToTopIds:TGStoriesNumberArray([object arrayField:@"pinned_to_top"])];
}

+ (SSignal *)storiesPageWithMethod:(NSString *)method peerId:(int64_t)peerId parameters:(NSDictionary *)parameters
{
    return [[TGTLDynamicRpc requestSignalWithMethod:method parameters:parameters] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        TGStoriesPage *page = [self pageWithStoriesObject:result peerId:peerId];
        if (page == nil)
            return [SSignal fail:nil];
        return [SSignal single:page];
    }];
}

+ (SSignal *)peerStories:(int64_t)peerId
{
    id inputPeer = [self inputPeerForPeerId:peerId];
    if (inputPeer == nil)
        return [SSignal fail:nil];
    return [[TGTLDynamicRpc requestSignalWithMethod:@"stories.getPeerStories" parameters:@{@"peer": inputPeer}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isConstructor:@"stories.peerStories"])
            return [SSignal fail:nil];
        [self processUsers:[result arrayField:@"users"] chats:[result arrayField:@"chats"]];
        TGPeerStories *peerStories = [TGPeerStories peerStoriesWithObject:[result objectField:@"stories"]];
        if (peerStories == nil)
            peerStories = [[TGPeerStories alloc] initWithPeerId:peerId maxReadId:0 stories:@[]];
        return [SSignal single:peerStories];
    }];
}

+ (SSignal *)pinnedStories:(int64_t)peerId offsetId:(int32_t)offsetId limit:(int32_t)limit
{
    id inputPeer = [self inputPeerForPeerId:peerId];
    if (inputPeer == nil)
        return [SSignal fail:nil];
    return [self storiesPageWithMethod:@"stories.getPinnedStories" peerId:peerId parameters:@{@"peer": inputPeer, @"offset_id": @(offsetId), @"limit": @(limit)}];
}

+ (SSignal *)storiesArchiveWithOffsetId:(int32_t)offsetId limit:(int32_t)limit
{
    int64_t peerId = TGTelegraphInstance.clientUserId;
    return [self storiesPageWithMethod:@"stories.getStoriesArchive" peerId:peerId parameters:@{@"peer": [self inputPeerForPeerId:peerId], @"offset_id": @(offsetId), @"limit": @(limit)}];
}

+ (SSignal *)storiesWithPeerId:(int64_t)peerId storyIds:(NSArray *)storyIds
{
    id inputPeer = [self inputPeerForPeerId:peerId];
    if (inputPeer == nil || storyIds.count == 0)
        return [SSignal fail:nil];
    return [self storiesPageWithMethod:@"stories.getStoriesByID" peerId:peerId parameters:@{@"peer": inputPeer, @"id": storyIds}];
}

+ (SSignal *)allStoriesWithState:(NSString *)state next:(bool)next hidden:(bool)hidden
{
    NSMutableDictionary *parameters = [[NSMutableDictionary alloc] init];
    if (state.length != 0)
        parameters[@"state"] = state;
    if (next)
        parameters[@"next"] = @true;
    if (hidden)
        parameters[@"hidden"] = @true;
    return [[TGTLDynamicRpc requestSignalWithMethod:@"stories.getAllStories" parameters:parameters] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if ([result isConstructor:@"stories.allStoriesNotModified"])
            return [SSignal single:[[TGAllStoriesResult alloc] initWithNotModified:true hasMore:false state:[result stringField:@"state"] peerStories:nil]];
        if (![result isConstructor:@"stories.allStories"])
            return [SSignal fail:nil];
        [self processUsers:[result arrayField:@"users"] chats:[result arrayField:@"chats"]];
        NSMutableArray *peerStories = [[NSMutableArray alloc] init];
        for (TGTLDynamicObject *peerStoriesObject in [result arrayField:@"peer_stories"])
        {
            TGPeerStories *item = [TGPeerStories peerStoriesWithObject:peerStoriesObject];
            if (item != nil && item.stories.count != 0)
                [peerStories addObject:item];
        }
        return [SSignal single:[[TGAllStoriesResult alloc] initWithNotModified:false hasMore:[result flag:@"has_more"] state:[result stringField:@"state"] peerStories:peerStories]];
    }];
}

+ (SSignal *)readStories:(int64_t)peerId maxId:(int32_t)maxId
{
    id inputPeer = [self inputPeerForPeerId:peerId];
    if (inputPeer == nil)
        return [SSignal fail:nil];
    return [TGTLDynamicRpc requestSignalWithMethod:@"stories.readStories" parameters:@{@"peer": inputPeer, @"max_id": @(maxId)}];
}

+ (SSignal *)incrementViews:(int64_t)peerId storyIds:(NSArray *)storyIds
{
    id inputPeer = [self inputPeerForPeerId:peerId];
    if (inputPeer == nil || storyIds.count == 0)
        return [SSignal complete];
    return [TGTLDynamicRpc requestSignalWithMethod:@"stories.incrementStoryViews" parameters:@{@"peer": inputPeer, @"id": storyIds}];
}

+ (SSignal *)deleteStories:(int64_t)peerId storyIds:(NSArray *)storyIds
{
    id inputPeer = [self inputPeerForPeerId:peerId];
    if (inputPeer == nil || storyIds.count == 0)
        return [SSignal fail:nil];
    return [[TGTLDynamicRpc requestSignalWithMethod:@"stories.deleteStories" parameters:@{@"peer": inputPeer, @"id": storyIds}] map:^id(NSArray *result)
    {
        return TGStoriesNumberArray([result isKindOfClass:[NSArray class]] ? result : nil);
    }];
}

+ (SSignal *)exportLinkForStoryId:(int32_t)storyId peerId:(int64_t)peerId
{
    id inputPeer = [self inputPeerForPeerId:peerId];
    if (inputPeer == nil)
        return [SSignal fail:nil];
    return [[TGTLDynamicRpc requestSignalWithMethod:@"stories.exportStoryLink" parameters:@{@"peer": inputPeer, @"id": @(storyId)}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        NSString *link = [result isKindOfClass:[TGTLDynamicObject class]] ? [result stringField:@"link"] : nil;
        return link.length != 0 ? [SSignal single:link] : [SSignal fail:nil];
    }];
}

+ (SSignal *)editCaption:(NSString *)caption entities:(NSArray *)entities storyId:(int32_t)storyId peerId:(int64_t)peerId
{
    id inputPeer = [self inputPeerForPeerId:peerId];
    if (inputPeer == nil)
        return [SSignal fail:nil];
    return [[TGTLDynamicRpc requestSignalWithMethod:@"stories.editStory" parameters:@{@"peer": inputPeer, @"id": @(storyId), @"caption": caption ?: @"", @"entities": [TGFormattedCaption inputObjectsForEntities:entities]}] map:^id(TGTLDynamicObject *updates)
    {
        if ([updates isKindOfClass:[TGTLDynamicObject class]])
            [self processUsers:[updates arrayField:@"users"] chats:[updates arrayField:@"chats"]];
        return @true;
    }];
}

+ (NSArray *)storiesFromUpdates:(TGTLDynamicObject *)updates peerId:(int64_t)peerId
{
    NSMutableArray *stories = [[NSMutableArray alloc] init];
    if (![updates isKindOfClass:[TGTLDynamicObject class]])
        return stories;
    [self processUsers:[updates arrayField:@"users"] chats:[updates arrayField:@"chats"]];
    for (TGTLDynamicObject *update in [updates arrayField:@"updates"])
    {
        if (![update isConstructor:@"updateStory"])
            continue;
        int64_t storyPeerId = TGStoryPeerIdFromObject([update objectField:@"peer"]);
        TGStoryItem *item = [TGStoryItem storyItemWithObject:[update objectField:@"story"] peerId:storyPeerId == 0 ? peerId : storyPeerId];
        if (item != nil)
            [stories addObject:item];
    }
    return stories;
}

+ (SSignal *)editStoryId:(int32_t)storyId peerId:(int64_t)peerId media:(TGTLDynamicObject *)media caption:(NSString *)caption entities:(NSArray *)entities audience:(TGStoryAudience *)audience
{
    id inputPeer = [self inputPeerForPeerId:peerId];
    if (inputPeer == nil || storyId == 0)
        return [SSignal fail:nil];
    NSMutableDictionary *parameters = [[NSMutableDictionary alloc] init];
    parameters[@"peer"] = inputPeer;
    parameters[@"id"] = @(storyId);
    if (media != nil)
        parameters[@"media"] = media;
    if (caption != nil)
    {
        parameters[@"caption"] = caption;
        parameters[@"entities"] = [TGFormattedCaption inputObjectsForEntities:entities];
    }
    if (audience != nil)
        parameters[@"privacy_rules"] = [audience inputRules];
    if (parameters.count == 2)
        return [SSignal single:@[]];
    return [[TGTLDynamicRpc requestSignalWithMethod:@"stories.editStory" parameters:parameters] map:^id(TGTLDynamicObject *updates)
    {
        return [self storiesFromUpdates:updates peerId:peerId];
    }];
}

+ (TGTLDynamicObject *)uploadedPhotoMediaWithFile:(TLInputFile *)file
{
    if (file == nil)
        return nil;
    return [TGTLDynamicObject objectWithConstructor:@"inputMediaUploadedPhoto" fields:@{@"file": file}];
}

+ (TGTLDynamicObject *)uploadedVideoMediaWithFile:(TLInputFile *)file thumbnail:(TLInputFile *)thumbnail duration:(NSTimeInterval)duration dimensions:(CGSize)dimensions
{
    if (file == nil)
        return nil;
    TGTLDynamicObject *videoAttribute = [TGTLDynamicObject objectWithConstructor:@"documentAttributeVideo" fields:@{
        @"supports_streaming": @true,
        @"duration": @(duration),
        @"w": @((int32_t)dimensions.width),
        @"h": @((int32_t)dimensions.height)
    }];
    TGTLDynamicObject *filenameAttribute = [TGTLDynamicObject objectWithConstructor:@"documentAttributeFilename" fields:@{@"file_name": @"story.mp4"}];
    NSMutableDictionary *fields = [[NSMutableDictionary alloc] init];
    fields[@"file"] = file;
    if (thumbnail != nil)
        fields[@"thumb"] = thumbnail;
    fields[@"mime_type"] = @"video/mp4";
    fields[@"attributes"] = @[videoAttribute, filenameAttribute];
    return [TGTLDynamicObject objectWithConstructor:@"inputMediaUploadedDocument" fields:fields];
}

+ (SSignal *)setPeerStoriesHidden:(bool)hidden peerId:(int64_t)peerId
{
    id inputPeer = [self inputPeerForPeerId:peerId];
    if (inputPeer == nil)
        return [SSignal fail:nil];
    return [TGTLDynamicRpc requestSignalWithMethod:@"stories.togglePeerStoriesHidden" parameters:@{@"peer": inputPeer, @"hidden": @(hidden)}];
}

+ (SSignal *)reportStoryId:(int32_t)storyId peerId:(int64_t)peerId option:(NSData *)option message:(NSString *)message
{
    id inputPeer = [self inputPeerForPeerId:peerId];
    if (inputPeer == nil)
        return [SSignal fail:nil];
    return [TGTLDynamicRpc requestSignalWithMethod:@"stories.report" parameters:@{@"peer": inputPeer, @"id": @[@(storyId)], @"option": option ?: [NSData data], @"message": message ?: @""}];
}

+ (SSignal *)setStories:(int64_t)peerId storyIds:(NSArray *)storyIds pinned:(bool)pinned
{
    id inputPeer = [self inputPeerForPeerId:peerId];
    if (inputPeer == nil || storyIds.count == 0)
        return [SSignal fail:nil];
    return [[TGTLDynamicRpc requestSignalWithMethod:@"stories.togglePinned" parameters:@{@"peer": inputPeer, @"id": storyIds, @"pinned": @(pinned)}] map:^id(NSArray *result)
    {
        return TGStoriesNumberArray([result isKindOfClass:[NSArray class]] ? result : nil);
    }];
}

+ (SSignal *)sendReaction:(NSString *)reaction toStory:(TGStoryItem *)story
{
    id inputPeer = story == nil ? nil : [self inputPeerForPeerId:story.peerId];
    if (inputPeer == nil)
        return [SSignal fail:nil];
    TGTLDynamicObject *reactionObject = reaction.length != 0 ? [TGTLDynamicObject objectWithConstructor:@"reactionEmoji" fields:@{@"emoticon": reaction}] : [TGTLDynamicObject objectWithConstructor:@"reactionEmpty" fields:nil];
    NSMutableDictionary *parameters = [[NSMutableDictionary alloc] init];
    parameters[@"peer"] = inputPeer;
    parameters[@"story_id"] = @(story.storyId);
    parameters[@"reaction"] = reactionObject;
    if (reaction.length != 0)
        parameters[@"add_to_recent"] = @true;
    return [TGTLDynamicRpc requestSignalWithMethod:@"stories.sendReaction" parameters:parameters];
}

+ (SSignal *)viewersForStory:(TGStoryItem *)story offset:(NSString *)offset limit:(int32_t)limit
{
    id inputPeer = story == nil ? nil : [self inputPeerForPeerId:story.peerId];
    if (inputPeer == nil)
        return [SSignal fail:nil];
    NSDictionary *parameters = @{@"peer": inputPeer, @"id": @(story.storyId), @"offset": offset ?: @"", @"limit": @(limit), @"reactions_first": @true};
    return [[TGTLDynamicRpc requestSignalWithMethod:@"stories.getStoryViewsList" parameters:parameters] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isConstructor:@"stories.storyViewsList"])
            return [SSignal fail:nil];
        [self processUsers:[result arrayField:@"users"] chats:[result arrayField:@"chats"]];
        NSMutableArray *viewers = [[NSMutableArray alloc] init];
        for (TGTLDynamicObject *view in [result arrayField:@"views"])
        {
            if (![view isKindOfClass:[TGTLDynamicObject class]] || ![view isConstructor:@"storyView"])
                continue;
            TGTLDynamicObject *reaction = [view objectField:@"reaction"];
            bool hasReaction = reaction != nil && ![reaction isConstructor:@"reactionEmpty"];
            bool blocked = [view flag:@"blocked"] || [view flag:@"blocked_my_stories_from"];
            [viewers addObject:[[TGStoryViewer alloc] initWithUserId:TGPeerIdFromUserId([view int64Field:@"user_id"]) date:[view int32Field:@"date"] hasReaction:hasReaction reaction:hasReaction ? TGStoryReactionEmoticon(reaction) : nil blocked:blocked]];
        }
        return [SSignal single:[[TGStoryViewersPage alloc] initWithCount:[result int32Field:@"count"] viewsCount:[result int32Field:@"views_count"] reactionsCount:[result int32Field:@"reactions_count"] viewers:viewers nextOffset:[result stringField:@"next_offset"]]];
    }];
}

+ (SSignal *)availableReactions
{
    @synchronized([TGStoriesSignals class])
    {
        if (TGStoriesCachedAvailableReactions != nil)
            return [SSignal single:TGStoriesCachedAvailableReactions];
    }

    TLRPCmessages_fetchReactionCatalog_manual *request = [[TLRPCmessages_fetchReactionCatalog_manual alloc] init];
    request.hashValue = 0;
    return [[[TGTelegramNetworking instance] requestSignal:request] mapToSignal:^SSignal *(TLReactionCatalog_manual *result)
    {
        if (![result isKindOfClass:[TLReactionCatalog_manual class]] || result.activeEmojis.count == 0)
            return [SSignal fail:nil];
        NSArray *reactions = [result.activeEmojis copy];
        @synchronized([TGStoriesSignals class])
        {
            TGStoriesCachedAvailableReactions = reactions;
        }
        return [SSignal single:reactions];
    }];
}

+ (SSignal *)canSendStory:(int64_t)peerId
{
    id inputPeer = [self inputPeerForPeerId:peerId];
    if (inputPeer == nil)
        return [SSignal fail:nil];
    return [[TGTLDynamicRpc requestSignalWithMethod:@"stories.canSendStory" parameters:@{@"peer": inputPeer}] map:^id(TGTLDynamicObject *result)
    {
        return @([result isConstructor:@"stories.canSendStoryCount"] ? [result int32Field:@"count_remains"] : 0);
    }];
}

+ (SSignal *)sendStoryWithMedia:(TGTLDynamicObject *)media peerId:(int64_t)peerId caption:(NSString *)caption entities:(NSArray *)entities audience:(TGStoryAudience *)audience period:(int32_t)period pinned:(bool)pinned
{
    id inputPeer = [self inputPeerForPeerId:peerId];
    if (inputPeer == nil || media == nil)
        return [SSignal fail:nil];
    NSMutableDictionary *parameters = [[NSMutableDictionary alloc] init];
    parameters[@"peer"] = inputPeer;
    parameters[@"media"] = media;
    parameters[@"privacy_rules"] = [audience ?: [[TGStoryAudience alloc] initWithPrivacy:TGStoryPrivacyEveryone peerIds:nil] inputRules];
    parameters[@"random_id"] = @(TGStoriesRandomId());
    if (caption.length != 0)
    {
        parameters[@"caption"] = caption;
        parameters[@"entities"] = [TGFormattedCaption inputObjectsForEntities:entities];
    }
    if (period > 0)
        parameters[@"period"] = @(period);
    if (pinned)
        parameters[@"pinned"] = @true;
    return [[TGTLDynamicRpc requestSignalWithMethod:@"stories.sendStory" parameters:parameters] map:^id(TGTLDynamicObject *updates)
    {
        if ([updates isKindOfClass:[TGTLDynamicObject class]])
            [self processUsers:[updates arrayField:@"users"] chats:[updates arrayField:@"chats"]];
        NSMutableArray *stories = [[NSMutableArray alloc] init];
        for (TGTLDynamicObject *update in [updates arrayField:@"updates"])
        {
            if (![update isConstructor:@"updateStory"])
                continue;
            int64_t storyPeerId = TGStoryPeerIdFromObject([update objectField:@"peer"]);
            TGStoryItem *item = [TGStoryItem storyItemWithObject:[update objectField:@"story"] peerId:storyPeerId == 0 ? peerId : storyPeerId];
            if (item != nil)
                [stories addObject:item];
        }
        return stories;
    }];
}

+ (NSArray *)inputStickersForDocuments:(NSArray *)documents
{
    NSMutableArray *inputStickers = [[NSMutableArray alloc] init];
    for (id item in documents)
    {
        if (![item isKindOfClass:[TGDocumentMediaAttachment class]])
            continue;
        TGDocumentMediaAttachment *document = (TGDocumentMediaAttachment *)item;
        if (document.documentId == 0)
            continue;
        TGMediaOriginInfo *originInfo = document.originInfo ?: [TGMediaOriginInfo mediaOriginInfoForDocumentAttachment:document];
        NSData *fileReference = [originInfo fileReferenceForDocumentId:document.documentId accessHash:document.accessHash] ?: originInfo.fileReference;
        [inputStickers addObject:[TGTLDynamicObject objectWithConstructor:@"inputDocument" fields:@{@"id": @(document.documentId), @"access_hash": @(document.accessHash), @"file_reference": fileReference ?: [NSData data]}]];
    }
    return inputStickers;
}

+ (SSignal *)sendPhotoStoryWithFile:(TLInputFile *)file peerId:(int64_t)peerId caption:(NSString *)caption entities:(NSArray *)entities audience:(TGStoryAudience *)audience period:(int32_t)period pinned:(bool)pinned
{
    return [self sendPhotoStoryWithFile:file stickers:nil peerId:peerId caption:caption entities:entities audience:audience period:period pinned:pinned];
}

+ (SSignal *)sendPhotoStoryWithFile:(TLInputFile *)file stickers:(NSArray *)stickers peerId:(int64_t)peerId caption:(NSString *)caption entities:(NSArray *)entities audience:(TGStoryAudience *)audience period:(int32_t)period pinned:(bool)pinned
{
    if (file == nil)
        return [SSignal fail:nil];
    SSignal *plainSignal = [self sendStoryWithMedia:[TGTLDynamicObject objectWithConstructor:@"inputMediaUploadedPhoto" fields:@{@"file": file}] peerId:peerId caption:caption entities:entities audience:audience period:period pinned:pinned];
    NSArray *inputStickers = [self inputStickersForDocuments:stickers];
    if (inputStickers.count == 0)
        return plainSignal;
    TGTLDynamicObject *media = [TGTLDynamicObject objectWithConstructor:@"inputMediaUploadedPhoto" fields:@{@"file": file, @"stickers": inputStickers}];
    return [[self sendStoryWithMedia:media peerId:peerId caption:caption entities:entities audience:audience period:period pinned:pinned] catch:^SSignal *(__unused id error)
    {
        return plainSignal;
    }];
}

+ (SSignal *)sendVideoStoryWithFile:(TLInputFile *)file thumbnail:(TLInputFile *)thumbnail duration:(NSTimeInterval)duration dimensions:(CGSize)dimensions peerId:(int64_t)peerId caption:(NSString *)caption entities:(NSArray *)entities audience:(TGStoryAudience *)audience period:(int32_t)period pinned:(bool)pinned
{
    return [self sendVideoStoryWithFile:file thumbnail:thumbnail stickers:nil duration:duration dimensions:dimensions peerId:peerId caption:caption entities:entities audience:audience period:period pinned:pinned];
}

+ (SSignal *)sendVideoStoryWithFile:(TLInputFile *)file thumbnail:(TLInputFile *)thumbnail stickers:(NSArray *)stickers duration:(NSTimeInterval)duration dimensions:(CGSize)dimensions peerId:(int64_t)peerId caption:(NSString *)caption entities:(NSArray *)entities audience:(TGStoryAudience *)audience period:(int32_t)period pinned:(bool)pinned
{
    if (file == nil)
        return [SSignal fail:nil];
    TGTLDynamicObject *videoAttribute = [TGTLDynamicObject objectWithConstructor:@"documentAttributeVideo" fields:@{
        @"supports_streaming": @true,
        @"duration": @(duration),
        @"w": @((int32_t)dimensions.width),
        @"h": @((int32_t)dimensions.height)
    }];
    TGTLDynamicObject *filenameAttribute = [TGTLDynamicObject objectWithConstructor:@"documentAttributeFilename" fields:@{@"file_name": @"story.mp4"}];
    NSMutableDictionary *fields = [[NSMutableDictionary alloc] init];
    fields[@"file"] = file;
    if (thumbnail != nil)
        fields[@"thumb"] = thumbnail;
    fields[@"mime_type"] = @"video/mp4";
    fields[@"attributes"] = @[videoAttribute, filenameAttribute];
    SSignal *plainSignal = [self sendStoryWithMedia:[TGTLDynamicObject objectWithConstructor:@"inputMediaUploadedDocument" fields:fields] peerId:peerId caption:caption entities:entities audience:audience period:period pinned:pinned];
    NSArray *inputStickers = [self inputStickersForDocuments:stickers];
    if (inputStickers.count == 0)
        return plainSignal;
    NSMutableDictionary *stickerFields = [fields mutableCopy];
    stickerFields[@"stickers"] = inputStickers;
    return [[self sendStoryWithMedia:[TGTLDynamicObject objectWithConstructor:@"inputMediaUploadedDocument" fields:stickerFields] peerId:peerId caption:caption entities:entities audience:audience period:period pinned:pinned] catch:^SSignal *(__unused id error)
    {
        return plainSignal;
    }];
}

@end
