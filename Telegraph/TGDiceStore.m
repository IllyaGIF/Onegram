#import "TGDiceStore.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGAppConfiguration.h"
#import "TGDocumentMediaAttachment+Telegraph.h"
#import "TGMediaOriginInfo+Telegraph.h"
#import "TGTLDynamic.h"
#import "TL/TLMetaScheme.h"

static const NSTimeInterval TGDiceStoreRefreshInterval = 24.0 * 60.0 * 60.0;
static const double TGDiceAnimationFramesPerSecond = 60.0;

@implementation TGDiceStore

+ (NSMutableDictionary *)documentsByEmoji
{
    static NSMutableDictionary *documentsByEmoji = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        documentsByEmoji = [[NSMutableDictionary alloc] init];
    });
    return documentsByEmoji;
}

+ (NSMutableDictionary *)pendingCompletions
{
    static NSMutableDictionary *pendingCompletions = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        pendingCompletions = [[NSMutableDictionary alloc] init];
    });
    return pendingCompletions;
}

+ (NSString *)strippedEmoji:(NSString *)emoji
{
    return [emoji stringByReplacingOccurrencesOfString:@"\uFE0F" withString:@""];
}

+ (NSString *)sendableEmojiForText:(NSString *)text
{
    NSString *emoji = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (emoji.length == 0 || emoji.length > 8)
        return nil;
    NSArray *supportedEmoji = [TGAppConfiguration currentConfiguration][@"emojies_send_dice"];
    if (![supportedEmoji isKindOfClass:[NSArray class]])
        supportedEmoji = @[@"🎲", @"🎯", @"🏀", @"⚽", @"🎰", @"🎳"];
    NSString *strippedEmoji = [self strippedEmoji:emoji];
    for (id candidate in supportedEmoji)
    {
        if ([candidate isKindOfClass:[NSString class]] && [[self strippedEmoji:candidate] isEqualToString:strippedEmoji])
            return emoji;
    }
    return nil;
}

+ (NSString *)hintForEmoji:(NSString *)emoji
{
    NSData *codePoints = [[self strippedEmoji:emoji] dataUsingEncoding:NSUTF32BigEndianStringEncoding];
    const uint8_t *bytes = codePoints.bytes;
    NSMutableString *key = [[NSMutableString alloc] initWithString:@"Conversation.Dice.u"];
    for (NSUInteger offset = 0; offset + 4 <= codePoints.length; offset += 4)
        [key appendFormat:@"%02X", (unsigned int)((bytes[offset] << 24) | (bytes[offset + 1] << 16) | (bytes[offset + 2] << 8) | bytes[offset + 3])];
    NSString *hint = TGLocalized(key);
    return hint.length == 0 || [hint isEqualToString:key] ? nil : hint;
}

+ (bool)successForEmoji:(NSString *)emoji value:(int32_t)value delay:(NSTimeInterval *)delay
{
    NSDictionary *successByEmoji = [TGAppConfiguration currentConfiguration][@"emojies_send_dice_success"];
    if (![successByEmoji isKindOfClass:[NSDictionary class]])
        return false;
    NSDictionary *parameters = successByEmoji[emoji] ?: successByEmoji[[self strippedEmoji:emoji]];
    if (![parameters isKindOfClass:[NSDictionary class]] || [parameters[@"value"] intValue] != value)
        return false;
    if (delay != NULL)
        *delay = [parameters[@"frame_start"] doubleValue] / TGDiceAnimationFramesPerSecond;
    return true;
}

+ (NSString *)cachePathForEmoji:(NSString *)emoji
{
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, true);
    NSString *caches = paths.count != 0 ? paths[0] : NSTemporaryDirectory();
    NSData *emojiData = [emoji dataUsingEncoding:NSUTF8StringEncoding];
    return [caches stringByAppendingPathComponent:[[NSString alloc] initWithFormat:@"dice-%@.pack", [emojiData stringByEncodingInHex]]];
}

+ (NSArray *)storedDocumentsForEmoji:(NSString *)emoji needsRefresh:(bool *)needsRefresh
{
    NSString *path = [self cachePathForEmoji:emoji];
    NSDate *modificationDate = [[[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil] fileModificationDate];
    *needsRefresh = modificationDate == nil || -[modificationDate timeIntervalSinceNow] > TGDiceStoreRefreshInterval;
    if (modificationDate == nil)
        return nil;
    @try
    {
        id documents = [NSKeyedUnarchiver unarchiveObjectWithFile:path];
        if ([documents isKindOfClass:[NSArray class]] && ((NSArray *)documents).count != 0)
            return documents;
    }
    @catch (__unused NSException *exception)
    {
    }
    *needsRefresh = true;
    return nil;
}

+ (NSArray *)cachedDocumentsForEmoji:(NSString *)emoji
{
    return [self documentsByEmoji][[self strippedEmoji:emoji]];
}

+ (void)loadDocumentsForEmoji:(NSString *)emoji completion:(void (^)(NSArray *documents))completion
{
    NSString *key = [self strippedEmoji:emoji];
    if (key.length == 0)
        return;
    NSArray *documents = [self documentsByEmoji][key];
    if (documents == nil)
    {
        bool needsRefresh = false;
        documents = [self storedDocumentsForEmoji:key needsRefresh:&needsRefresh];
        if (documents != nil)
        {
            [self documentsByEmoji][key] = documents;
            if (needsRefresh)
                [self requestDocumentsForEmoji:key];
        }
    }
    if (documents != nil)
    {
        completion(documents);
        return;
    }
    
    NSMutableArray *completions = [self pendingCompletions][key];
    if (completions == nil)
    {
        completions = [[NSMutableArray alloc] init];
        [self pendingCompletions][key] = completions;
        [self requestDocumentsForEmoji:key];
    }
    [completions addObject:[completion copy]];
}

+ (NSArray *)documentsWithStickerSet:(TGTLDynamicObject *)stickerSet
{
    TGTLDynamicObject *set = [stickerSet objectField:@"set"];
    NSMutableArray *documents = [[NSMutableArray alloc] init];
    for (id remoteDocument in [stickerSet arrayField:@"documents"])
    {
        if (![remoteDocument isKindOfClass:[TLDocument class]])
            continue;
        TGDocumentMediaAttachment *document = [[TGDocumentMediaAttachment alloc] initWithTelegraphDocumentDesc:remoteDocument];
        document.originInfo = [TGMediaOriginInfo mediaOriginInfoForDocument:remoteDocument stickerPackId:[set int64Field:@"id"] stickerPackAccessHash:[set int64Field:@"access_hash"]];
        if (document.documentId != 0)
            [documents addObject:document];
    }
    return documents;
}

+ (void)requestDocumentsForEmoji:(NSString *)emoji
{
    TGTLDynamicObject *reference = [TGTLDynamicObject objectWithConstructor:@"inputStickerSetDice" fields:@{@"emoticon": emoji}];
    SSignal *request = [TGTLDynamicRpc requestSignalWithMethod:@"messages.getStickerSet" parameters:@{@"stickerset": reference, @"hash": @0}];
    [[request deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *result)
    {
        NSArray *documents = [result isKindOfClass:[TGTLDynamicObject class]] ? [self documentsWithStickerSet:result] : nil;
        [self finishLoadingDocuments:documents forEmoji:emoji];
    } error:^(__unused id error)
    {
        [self finishLoadingDocuments:nil forEmoji:emoji];
    } completed:nil];
}

+ (void)finishLoadingDocuments:(NSArray *)documents forEmoji:(NSString *)emoji
{
    NSArray *completions = [self pendingCompletions][emoji];
    [[self pendingCompletions] removeObjectForKey:emoji];
    if (documents.count == 0)
        return;
    [self documentsByEmoji][emoji] = documents;
    [NSKeyedArchiver archiveRootObject:documents toFile:[self cachePathForEmoji:emoji]];
    for (void (^completion)(NSArray *) in completions)
        completion(documents);
}

@end
