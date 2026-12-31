#import "TGReactionCatalog.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGAnimatedStickerFrames.h"
#import "TGAnimatedStickerView.h"
#import "TGAppDelegate.h"
#import "TGDocumentMediaAttachment+Telegraph.h"
#import "TGMediaOriginInfo+Telegraph.h"
#import "TGMessageReactionsLayout.h"
#import "TGOnegramPowerSaving.h"
#import "TGTLDynamic.h"
#import "TGTelegraph.h"
#import "TL/TLMetaScheme.h"

static const NSTimeInterval TGReactionCatalogRefreshInterval = 3.0 * 60.0 * 60.0;
static const NSTimeInterval TGReactionCatalogReferenceLifetime = 24.0 * 60.0 * 60.0;
static const int32_t TGReactionCatalogTopLimit = 32;
static const int32_t TGReactionCatalogRecentLimit = 100;
static const NSUInteger TGReactionCatalogPreparedCount = 8;

static TGDocumentMediaAttachment *TGReactionDocument(TGTLDynamicObject *object, NSString *field)
{
    id document = [object field:field];
    if (![document isKindOfClass:[TLDocument class]])
        return nil;
    TGDocumentMediaAttachment *attachment = [[TGDocumentMediaAttachment alloc] initWithTelegraphDocumentDesc:document];
    if (attachment.documentId == 0)
        return nil;
    attachment.originInfo = [TGMediaOriginInfo mediaOriginInfoForDocument:document];
    return attachment;
}

static NSString *TGReactionValue(id object)
{
    if (![object isKindOfClass:[TGTLDynamicObject class]])
        return nil;
    TGTLDynamicObject *reaction = object;
    if ([reaction isConstructor:@"reactionEmoji"])
        return [reaction stringField:@"emoticon"];
    if ([reaction isConstructor:@"reactionCustomEmoji"])
        return [TGMessageReactionItem reactionWithCustomEmojiId:[reaction int64Field:@"document_id"]];
    return nil;
}

static NSArray *TGReactionDocumentFields(void)
{
    return @[@"appear_animation", @"select_animation", @"activate_animation", @"effect_animation", @"around_animation", @"center_icon"];
}

@interface TGReactionEntry ()

- (instancetype)initWithReaction:(NSString *)reaction inactive:(bool)inactive documents:(NSDictionary *)documents;
- (instancetype)initWithDictionary:(NSDictionary *)dictionary;
- (NSDictionary *)dictionary;

@end

@implementation TGReactionEntry
{
    NSDictionary *_documents;
}

- (instancetype)initWithReaction:(NSString *)reaction inactive:(bool)inactive documents:(NSDictionary *)documents
{
    self = [super init];
    if (self != nil)
    {
        _reaction = [reaction copy];
        _inactive = inactive;
        _documents = [documents copy];
    }
    return self;
}

- (instancetype)initWithDictionary:(NSDictionary *)dictionary
{
    NSMutableDictionary *documents = [[NSMutableDictionary alloc] init];
    for (NSString *field in TGReactionDocumentFields())
    {
        TGDocumentMediaAttachment *document = dictionary[field];
        if ([document isKindOfClass:[TGDocumentMediaAttachment class]])
            documents[field] = document;
    }
    NSString *reaction = dictionary[@"reaction"];
    return [self initWithReaction:[reaction isKindOfClass:[NSString class]] ? reaction : nil inactive:[dictionary[@"inactive"] boolValue] documents:documents];
}

- (NSDictionary *)dictionary
{
    NSMutableDictionary *dictionary = [[NSMutableDictionary alloc] initWithDictionary:_documents];
    dictionary[@"reaction"] = _reaction;
    dictionary[@"inactive"] = @(_inactive);
    return dictionary;
}

- (TGDocumentMediaAttachment *)appearAnimation
{
    return _documents[@"appear_animation"];
}

- (TGDocumentMediaAttachment *)selectAnimation
{
    return _documents[@"select_animation"];
}

- (TGDocumentMediaAttachment *)activateAnimation
{
    return _documents[@"activate_animation"];
}

- (TGDocumentMediaAttachment *)effectAnimation
{
    return _documents[@"effect_animation"];
}

- (TGDocumentMediaAttachment *)aroundAnimation
{
    return _documents[@"around_animation"];
}

- (TGDocumentMediaAttachment *)centerAnimation
{
    return _documents[@"center_icon"];
}

@end

@implementation TGReactionSection

- (instancetype)initWithTitle:(NSString *)title reactions:(NSArray *)reactions
{
    self = [super init];
    if (self != nil)
    {
        _title = [title copy];
        _reactions = [reactions copy];
    }
    return self;
}

@end

@implementation TGReactionCatalog

static NSArray *TGReactionEntries = nil;
static NSDictionary *TGReactionEntriesByKey = nil;
static NSArray *TGReactionTopList = nil;
static NSArray *TGReactionRecentList = nil;
static int32_t TGReactionEntriesHash = 0;
static int64_t TGReactionTopHash = 0;
static int64_t TGReactionRecentHash = 0;
static NSTimeInterval TGReactionEntriesDate = 0.0;
static NSTimeInterval TGReactionRefreshDate = 0.0;
static int64_t TGReactionListsUserId = 0;
static bool TGReactionDiskLoaded = false;
static bool TGReactionRefreshing = false;

+ (NSString *)storagePath
{
    return [[TGAppDelegate documentsPath] stringByAppendingPathComponent:@"reactions.catalog"];
}

+ (void)applyEntries:(NSArray *)entries
{
    NSMutableDictionary *entriesByKey = [[NSMutableDictionary alloc] init];
    for (TGReactionEntry *entry in entries)
        entriesByKey[[TGMessageReactionItem keyForReaction:entry.reaction]] = entry;
    TGReactionEntries = [entries copy];
    TGReactionEntriesByKey = entriesByKey;
}

+ (void)prepareState
{
    if (!TGReactionDiskLoaded)
    {
        TGReactionDiskLoaded = true;
        [self loadFromDisk];
    }
    int64_t userId = TGTelegraphInstance.clientUserId;
    if (TGReactionListsUserId == userId)
        return;
    TGReactionListsUserId = userId;
    TGReactionTopList = nil;
    TGReactionRecentList = nil;
    TGReactionTopHash = 0;
    TGReactionRecentHash = 0;
    TGReactionRefreshDate = 0.0;
}

+ (void)loadFromDisk
{
    NSData *data = [[NSData alloc] initWithContentsOfFile:[self storagePath]];
    if (data.length == 0)
        return;
    NSDictionary *stored = nil;
    @try
    {
        stored = [NSKeyedUnarchiver unarchiveObjectWithData:data];
    }
    @catch (NSException *exception)
    {
        TGLog(@"REACTION catalog.unreadable %@", exception);
    }
    if (![stored isKindOfClass:[NSDictionary class]])
        return;
    NSMutableArray *entries = [[NSMutableArray alloc] init];
    for (NSDictionary *dictionary in stored[@"entries"])
    {
        TGReactionEntry *entry = [[TGReactionEntry alloc] initWithDictionary:dictionary];
        if (entry.reaction.length != 0)
            [entries addObject:entry];
    }
    [self applyEntries:entries];
    TGReactionEntriesHash = [stored[@"entriesHash"] intValue];
    TGReactionEntriesDate = [stored[@"entriesDate"] doubleValue];
    TGReactionTopList = stored[@"top"];
    TGReactionTopHash = [stored[@"topHash"] longLongValue];
    TGReactionRecentList = stored[@"recent"];
    TGReactionRecentHash = [stored[@"recentHash"] longLongValue];
    TGReactionListsUserId = [stored[@"userId"] longLongValue];
}

+ (void)storeToDisk
{
    NSMutableArray *entries = [[NSMutableArray alloc] init];
    for (TGReactionEntry *entry in TGReactionEntries)
        [entries addObject:[entry dictionary]];
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:@{
        @"entries": entries,
        @"entriesHash": @(TGReactionEntriesHash),
        @"entriesDate": @(TGReactionEntriesDate),
        @"top": TGReactionTopList ?: @[],
        @"topHash": @(TGReactionTopHash),
        @"recent": TGReactionRecentList ?: @[],
        @"recentHash": @(TGReactionRecentHash),
        @"userId": @(TGReactionListsUserId)
    }];
    [data writeToFile:[self storagePath] atomically:true];
}

+ (void)applyAvailableReactions:(id)result
{
    if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"messages.availableReactions"])
        return;
    TGTLDynamicObject *response = result;
    NSMutableArray *entries = [[NSMutableArray alloc] init];
    for (TGTLDynamicObject *object in [response arrayField:@"reactions"])
    {
        if (![object isKindOfClass:[TGTLDynamicObject class]] || ![object isConstructor:@"availableReaction"])
            continue;
        NSString *reaction = [object stringField:@"reaction"];
        if (reaction.length == 0)
            continue;
        NSMutableDictionary *documents = [[NSMutableDictionary alloc] init];
        for (NSString *field in TGReactionDocumentFields())
        {
            TGDocumentMediaAttachment *document = TGReactionDocument(object, field);
            if (document != nil)
                documents[field] = document;
        }
        [entries addObject:[[TGReactionEntry alloc] initWithReaction:reaction inactive:[object flag:@"inactive"] documents:documents]];
    }
    [self applyEntries:entries];
    TGReactionEntriesHash = [response int32Field:@"hash"];
    TGReactionEntriesDate = [[NSDate date] timeIntervalSince1970];
}

+ (NSArray *)reactionsInResponse:(id)result hash:(int64_t *)hash
{
    if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"messages.reactions"])
        return nil;
    TGTLDynamicObject *response = result;
    NSMutableArray *reactions = [[NSMutableArray alloc] init];
    for (id object in [response arrayField:@"reactions"])
    {
        NSString *reaction = TGReactionValue(object);
        if (reaction.length != 0)
            [reactions addObject:reaction];
    }
    *hash = [response int64Field:@"hash"];
    return reactions;
}

+ (void)applyResponses:(NSArray *)responses userId:(int64_t)userId
{
    @synchronized (self)
    {
        [self applyAvailableReactions:responses[0]];
        if (TGReactionListsUserId == userId)
        {
            int64_t hash = 0;
            NSArray *topReactions = [self reactionsInResponse:responses[1] hash:&hash];
            if (topReactions != nil)
            {
                TGReactionTopList = topReactions;
                TGReactionTopHash = hash;
            }
            NSArray *recentReactions = [self reactionsInResponse:responses[2] hash:&hash];
            if (recentReactions != nil)
            {
                TGReactionRecentList = recentReactions;
                TGReactionRecentHash = hash;
            }
            if (responses[1] != [NSNull null])
                TGReactionRefreshDate = [[NSDate date] timeIntervalSince1970];
        }
        TGReactionRefreshing = false;
        [self storeToDisk];
    }
}

+ (SSignal *)responseSignalWithMethod:(NSString *)method parameters:(NSDictionary *)parameters
{
    return [[TGTLDynamicRpc requestSignalWithMethod:method parameters:parameters] catch:^SSignal *(__unused id error)
    {
        return [SSignal single:[NSNull null]];
    }];
}

+ (SSignal *)refreshSignal
{
    int32_t entriesHash = 0;
    int64_t topHash = 0;
    int64_t recentHash = 0;
    int64_t userId = 0;
    @synchronized (self)
    {
        [self prepareState];
        bool referencesExpired = [[NSDate date] timeIntervalSince1970] - TGReactionEntriesDate > TGReactionCatalogReferenceLifetime;
        entriesHash = referencesExpired ? 0 : TGReactionEntriesHash;
        topHash = TGReactionTopHash;
        recentHash = TGReactionRecentHash;
        userId = TGReactionListsUserId;
    }
    SSignal *entries = [self responseSignalWithMethod:@"messages.getAvailableReactions" parameters:@{@"hash": @(entriesHash)}];
    SSignal *top = [self responseSignalWithMethod:@"messages.getTopReactions" parameters:@{@"limit": @(TGReactionCatalogTopLimit), @"hash": @(topHash)}];
    SSignal *recent = [self responseSignalWithMethod:@"messages.getRecentReactions" parameters:@{@"limit": @(TGReactionCatalogRecentLimit), @"hash": @(recentHash)}];
    return [[SSignal combineSignals:@[entries, top, recent]] map:^id(NSArray *responses)
    {
        [self applyResponses:responses userId:userId];
        return @true;
    }];
}

+ (SSignal *)loadedSignal
{
    if ([self activeReactions].count != 0)
    {
        [self refreshIfNeeded];
        return [SSignal single:@true];
    }
    return [[self refreshSignal] mapToSignal:^SSignal *(__unused id next)
    {
        if ([self activeReactions].count == 0)
            return [SSignal fail:[NSError errorWithDomain:@"TGReactionCatalog" code:1 userInfo:nil]];
        return [SSignal single:@true];
    }];
}

+ (void)refreshIfNeeded
{
    @synchronized (self)
    {
        [self prepareState];
        if (TGReactionRefreshing || [[NSDate date] timeIntervalSince1970] - TGReactionRefreshDate < TGReactionCatalogRefreshInterval)
            return;
        TGReactionRefreshing = true;
    }
    [[self refreshSignal] startWithNext:nil];
}

+ (void)setNeedsRefresh
{
    @synchronized (self)
    {
        TGReactionRefreshDate = 0.0;
    }
}

+ (NSArray *)activeReactions
{
    @synchronized (self)
    {
        [self prepareState];
        NSMutableArray *reactions = [[NSMutableArray alloc] init];
        for (TGReactionEntry *entry in TGReactionEntries)
        {
            if (!entry.inactive)
                [reactions addObject:entry.reaction];
        }
        return reactions;
    }
}

+ (NSArray *)topReactions
{
    @synchronized (self)
    {
        [self prepareState];
        return TGReactionTopList ?: @[];
    }
}

+ (NSArray *)recentReactions
{
    @synchronized (self)
    {
        [self prepareState];
        return TGReactionRecentList ?: @[];
    }
}

+ (TGReactionEntry *)entryForReaction:(NSString *)reaction
{
    NSString *key = [TGMessageReactionItem keyForReaction:reaction];
    if (key == nil)
        return nil;
    @synchronized (self)
    {
        [self prepareState];
        return TGReactionEntriesByKey[key];
    }
}

+ (bool)animationsEnabled
{
    return TGAnimatedStickerCurrentTier().maximumPlayingCount > 1 && ![TGOnegramPowerSaving restricts:TGOnegramPowerSavingOptionEmoji];
}

+ (void)prepareTopReactionsWithSide:(CGFloat)side
{
    [self refreshIfNeeded];
    if (![self animationsEnabled])
        return;
    NSUInteger preparedCount = 0;
    for (NSString *reaction in [self topReactions])
    {
        TGReactionEntry *entry = [self entryForReaction:reaction];
        if (entry == nil)
            continue;
        [TGAnimatedStickerView prepareFramesForDocument:entry.appearAnimation pointSize:CGSizeMake(side, side)];
        for (TGDocumentMediaAttachment *document in [NSArray arrayWithObjects:entry.selectAnimation, entry.centerAnimation, entry.aroundAnimation, nil])
            [TGAnimatedStickerView ensureFileForDocument:document completion:^(__unused NSString *filePath) {}];
        if (++preparedCount == TGReactionCatalogPreparedCount)
            break;
    }
}

@end
