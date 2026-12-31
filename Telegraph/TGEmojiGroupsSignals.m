#import "TGEmojiGroupsSignals.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGCustomEmojiSignals.h"
#import "TGCustomEmojiThumbnail.h"
#import "TGDocumentMediaAttachment+Telegraph.h"
#import "TGEmojiSuggestions.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGAlphacode.h"
#import "TGMediaOriginInfo+Telegraph.h"
#import "TGTLDynamic.h"

#import "TL/TLMetaScheme.h"

static const int32_t TGEmojiSearchLimit = 128;
static const NSTimeInterval TGEmojiGroupsCacheLifetime = 60.0 * 60.0;
static NSString *const TGEmojiPremiumStickersEmoticon = @"\U0001F4C2\u2B50\uFE0F";

@interface TGEmojiGroup ()

- (instancetype)initWithObject:(TGTLDynamicObject *)object;

@end

@implementation TGEmojiGroup

- (instancetype)initWithObject:(TGTLDynamicObject *)object
{
    self = [super init];
    if (self != nil)
    {
        _title = [object stringField:@"title"] ?: @"";
        _iconDocumentId = [object int64Field:@"icon_emoji_id"];
        _isPremium = [object isConstructor:@"emojiGroupPremium"];
        _emoticons = _isPremium ? @[TGEmojiPremiumStickersEmoticon] : ([object arrayField:@"emoticons"] ?: @[]);
    }
    return self;
}

@end

@implementation TGEmojiGroupsSignals

+ (NSMutableDictionary *)groupsCache
{
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSMutableDictionary alloc] init];
    });
    return cache;
}

+ (NSString *)methodForKind:(TGEmojiGroupsKind)kind
{
    switch (kind)
    {
        case TGEmojiGroupsKindStickers:
            return @"messages.getEmojiStickerGroups";
        case TGEmojiGroupsKindStatus:
            return @"messages.getEmojiStatusGroups";
        case TGEmojiGroupsKindProfilePhoto:
            return @"messages.getEmojiProfilePhotoGroups";
        default:
            return @"messages.getEmojiGroups";
    }
}

+ (SSignal *)groupsForKind:(TGEmojiGroupsKind)kind
{
    return [SSignal defer:^SSignal *
    {
        NSMutableDictionary *cache = [self groupsCache];
        NSDictionary *cached = nil;
        @synchronized (cache)
        {
            cached = cache[@(kind)];
        }
        if (cached != nil && CFAbsoluteTimeGetCurrent() - [cached[@"date"] doubleValue] < TGEmojiGroupsCacheLifetime)
            return [SSignal single:cached[@"groups"]];

        return [[TGTLDynamicRpc requestSignalWithMethod:[self methodForKind:kind] parameters:@{@"hash": @0}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
        {
            if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"messages.emojiGroups"])
                return [SSignal complete];
            NSMutableArray *groups = [[NSMutableArray alloc] init];
            for (TGTLDynamicObject *object in [result arrayField:@"groups"])
            {
                if (![object isKindOfClass:[TGTLDynamicObject class]])
                    continue;
                TGEmojiGroup *group = [[TGEmojiGroup alloc] initWithObject:object];
                if (group.iconDocumentId == 0 || group.emoticons.count == 0 || (group.isPremium && ![TGCustomEmojiSignals canSendCustomEmoji]))
                    continue;
                [groups addObject:group];
            }
            @synchronized (cache)
            {
                cache[@(kind)] = @{@"date": @(CFAbsoluteTimeGetCurrent()), @"groups": groups};
            }
            return [SSignal single:groups];
        }];
    }];
}

+ (NSString *)normalizedEmoticon:(NSString *)emoticon
{
    return [emoticon stringByReplacingOccurrencesOfString:@"\uFE0F" withString:@""];
}

+ (NSArray *)installedItemsFromPacks:(NSArray *)packs emoticons:(NSArray *)emoticons query:(NSString *)query
{
    NSMutableSet *normalizedEmoticons = [[NSMutableSet alloc] init];
    for (NSString *emoticon in emoticons)
        [normalizedEmoticons addObject:[self normalizedEmoticon:emoticon]];
    NSMutableArray *items = [[NSMutableArray alloc] init];
    NSMutableSet *documentIds = [[NSMutableSet alloc] init];
    for (TGCustomEmojiPack *pack in packs)
    {
        bool titleMatches = query.length != 0 && [pack.title rangeOfString:query options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location != NSNotFound;
        for (TGCustomEmojiItem *item in pack.items)
        {
            if (!titleMatches && ![normalizedEmoticons containsObject:[self normalizedEmoticon:item.alt ?: @""]])
                continue;
            if ([documentIds containsObject:@(item.documentId)])
                continue;
            [documentIds addObject:@(item.documentId)];
            [items addObject:item];
        }
    }
    return items;
}

+ (NSArray *)items:(NSArray *)items mergedWithItems:(NSArray *)additionalItems
{
    NSMutableArray *result = [[NSMutableArray alloc] initWithArray:items];
    NSMutableSet *documentIds = [[NSMutableSet alloc] init];
    for (TGCustomEmojiItem *item in items)
        [documentIds addObject:@(item.documentId)];
    for (TGCustomEmojiItem *item in additionalItems)
    {
        if ([documentIds containsObject:@(item.documentId)])
            continue;
        [documentIds addObject:@(item.documentId)];
        [result addObject:item];
    }
    return result;
}

+ (NSArray *)attachmentsFromDocuments:(NSArray *)documents
{
    NSMutableArray *attachments = [[NSMutableArray alloc] init];
    for (TLDocument *document in documents)
    {
        if (![document isKindOfClass:[TLDocument$document class]])
            continue;
        TGDocumentMediaAttachment *attachment = [[TGDocumentMediaAttachment alloc] initWithTelegraphDocumentDesc:document];
        attachment.originInfo = [TGMediaOriginInfo mediaOriginInfoForDocument:document];
        [attachments addObject:attachment];
    }
    return attachments;
}

+ (NSArray *)itemsFromDocuments:(NSArray *)documents
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    for (TGDocumentMediaAttachment *attachment in [self attachmentsFromDocuments:documents])
    {
        NSString *alt = @"";
        for (id attribute in attachment.attributes)
        {
            if ([attribute isKindOfClass:[TGDocumentAttributeSticker class]])
                alt = ((TGDocumentAttributeSticker *)attribute).alt ?: @"";
        }
        [items addObject:[[TGCustomEmojiItem alloc] initWithDocumentId:attachment.documentId alt:alt thumbnailUri:TGCustomEmojiThumbnailUri(attachment)]];
    }
    return items;
}

+ (NSDictionary *)dictionaryWithItems:(NSArray *)items isFinal:(bool)isFinal
{
    return @{@"items": items ?: @[], @"final": @(isFinal)};
}

+ (SSignal *)resultWithInstalledItems:(NSArray *)installedItems remoteItems:(SSignal *)remoteItems
{
    SSignal *intermediate = [SSignal single:[self dictionaryWithItems:installedItems isFinal:false]];
    SSignal *remote = [[remoteItems catch:^SSignal *(__unused id error)
    {
        return [SSignal single:@[]];
    }] map:^id(NSArray *items)
    {
        return [self dictionaryWithItems:[self items:installedItems mergedWithItems:items] isFinal:true];
    }];
    return [intermediate then:remote];
}

+ (SSignal *)customEmojiInGroup:(TGEmojiGroup *)group installedPacks:(NSArray *)installedPacks
{
    NSArray *installedItems = [self installedItemsFromPacks:installedPacks emoticons:group.emoticons query:nil];
    return [self resultWithInstalledItems:installedItems remoteItems:[self remoteCustomEmojiForEmoticons:group.emoticons]];
}

+ (SSignal *)remoteCustomEmojiForEmoticons:(NSArray *)emoticons
{
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.searchCustomEmoji" parameters:@{@"emoticon": [emoticons componentsJoinedByString:@""], @"hash": @0LL}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        NSArray *documentIds = [result isKindOfClass:[TGTLDynamicObject class]] ? [result arrayField:@"document_id"] : nil;
        if (documentIds.count == 0)
            return [SSignal single:@[]];
        if (documentIds.count > (NSUInteger)TGEmojiSearchLimit)
            documentIds = [documentIds subarrayWithRange:NSMakeRange(0, TGEmojiSearchLimit)];
        return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.getCustomEmojiDocuments" parameters:@{@"document_id": documentIds}] map:^id(NSArray *documents)
        {
            return [documents isKindOfClass:[NSArray class]] ? [self itemsFromDocuments:documents] : @[];
        }];
    }];
}

+ (SSignal *)foundDocumentsForQuery:(NSString *)query emoticons:(NSArray *)emoticons searchesEmoji:(bool)searchesEmoji
{
    NSMutableDictionary *parameters = [[NSMutableDictionary alloc] initWithDictionary:@{
        @"q": query ?: @"",
        @"emoticon": [emoticons componentsJoinedByString:@""] ?: @"",
        @"lang_code": @[effectiveLocalization().languageCode ?: @"en"],
        @"offset": @0,
        @"limit": @(TGEmojiSearchLimit),
        @"hash": @0LL
    }];
    if (searchesEmoji)
        parameters[@"emojis"] = @true;
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.searchStickers" parameters:parameters] map:^id(TGTLDynamicObject *result)
    {
        return ([result isKindOfClass:[TGTLDynamicObject class]] ? [result arrayField:@"stickers"] : nil) ?: @[];
    }];
}

+ (NSArray *)emoticonsForQuery:(NSString *)query
{
    if ([query containsSingleEmoji])
        return @[query];
    NSMutableArray *emoticons = [[NSMutableArray alloc] init];
    for (TGAlphacodeEntry *entry in [TGEmojiSuggestions suggestionsForQuery:[query lowercaseString]])
    {
        if (entry.emoji.length != 0)
            [emoticons addObject:entry.emoji];
    }
    return emoticons;
}

+ (SSignal *)customEmojiForQuery:(NSString *)query installedPacks:(NSArray *)installedPacks
{
    return [[SSignal defer:^SSignal *
    {
        NSArray *emoticons = [self emoticonsForQuery:query];
        NSArray *installedItems = [self installedItemsFromPacks:installedPacks emoticons:emoticons query:query];
        SSignal *remoteItems = nil;
        if ([query containsSingleEmoji])
            remoteItems = [self remoteCustomEmojiForEmoticons:emoticons];
        else
            remoteItems = [[self foundDocumentsForQuery:query emoticons:emoticons searchesEmoji:true] map:^id(NSArray *documents)
            {
                return [self itemsFromDocuments:documents];
            }];
        return [self resultWithInstalledItems:installedItems remoteItems:remoteItems];
    }] startOn:[SQueue concurrentDefaultQueue]];
}

+ (SSignal *)stickersInGroup:(TGEmojiGroup *)group
{
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.getStickers" parameters:@{@"emoticon": [group.emoticons componentsJoinedByString:@""], @"hash": @0LL}] map:^id(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]])
            return @[];
        return [self attachmentsFromDocuments:[result arrayField:@"stickers"]];
    }];
}

+ (SSignal *)stickersForQuery:(NSString *)query emoticons:(NSArray *)emoticons
{
    return [[self foundDocumentsForQuery:query emoticons:emoticons searchesEmoji:false] map:^id(NSArray *documents)
    {
        return [self attachmentsFromDocuments:documents];
    }];
}

+ (TGCustomEmojiPack *)packFromCoveredSet:(TGTLDynamicObject *)coveredSet
{
    TGTLDynamicObject *set = [coveredSet objectField:@"set"];
    NSArray *documents = [coveredSet arrayField:@"documents"] ?: [coveredSet arrayField:@"covers"];
    if (documents == nil && [coveredSet field:@"cover"] != nil)
        documents = @[[coveredSet field:@"cover"]];
    NSArray *items = [self itemsFromDocuments:documents];
    if (set == nil || items.count == 0)
        return nil;
    return [[TGCustomEmojiPack alloc] initWithPackId:[set int64Field:@"id"] accessHash:[set int64Field:@"access_hash"] shortName:[set stringField:@"short_name"] title:[set stringField:@"title"] items:items];
}

+ (SSignal *)featuredEmojiPacks
{
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.getFeaturedEmojiStickers" parameters:@{@"hash": @0LL}] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"messages.featuredStickers"])
            return [SSignal complete];
        NSMutableArray *packs = [[NSMutableArray alloc] init];
        for (TGTLDynamicObject *coveredSet in [result arrayField:@"sets"])
        {
            if (![coveredSet isKindOfClass:[TGTLDynamicObject class]])
                continue;
            TGCustomEmojiPack *pack = [self packFromCoveredSet:coveredSet];
            if (pack != nil)
                [packs addObject:pack];
        }
        return [SSignal single:packs];
    }];
}

+ (SSignal *)installEmojiPackWithId:(int64_t)packId accessHash:(int64_t)accessHash
{
    TGTLDynamicObject *inputSet = [TGTLDynamicObject objectWithConstructor:@"inputStickerSetID" fields:@{@"id": @(packId), @"access_hash": @(accessHash)}];
    return [TGTLDynamicRpc requestSignalWithMethod:@"messages.installStickerSet" parameters:@{@"stickerset": inputSet, @"archived": @false}];
}

@end
