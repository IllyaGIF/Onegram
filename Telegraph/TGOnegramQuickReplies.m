#import "TGOnegramQuickReplies.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAppConfiguration.h"
#import "TGTLDynamic.h"
#import "TGStoriesSignals.h"
#import "TGTelegramNetworking.h"
#import "TLUpdates+TG.h"

#import "TL/TLMetaScheme.h"

static const NSUInteger TGQuickReplyShortcutMaximumLength = 32;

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

static NSString *TGQuickReplyDocumentTitle(TLDocument$document *document)
{
    NSString *fileName = nil;
    NSString *title = nil;
    for (id attribute in document.attributes)
    {
        if ([attribute isKindOfClass:[TLDocumentAttribute$documentAttributeStickerMeta class]])
            title = TGLocalized(@"Message.Sticker");
        else if ([attribute isKindOfClass:[TLDocumentAttribute$documentAttributeVideo class]] && title == nil)
            title = TGLocalized(@"Message.Video");
        else if ([attribute isKindOfClass:[TLDocumentAttribute$documentAttributeAnimated class]] && title == nil)
            title = TGLocalized(@"Message.Animation");
        else if ([attribute isKindOfClass:[TLDocumentAttribute$documentAttributeFilename class]])
            fileName = ((TLDocumentAttribute$documentAttributeFilename *)attribute).file_name;
    }
    if (title != nil)
        return title;
    return fileName.length != 0 ? fileName : TGLocalized(@"Message.File");
}

static NSString *TGQuickReplyMediaTitle(TGTLDynamicObject *media)
{
    if (media == nil || [media isConstructor:@"messageMediaEmpty"] || [media isConstructor:@"messageMediaWebPage"])
        return nil;
    if ([media isConstructor:@"messageMediaPhoto"])
        return TGLocalized(@"Message.Photo");
    if ([media isConstructor:@"messageMediaDocument"])
    {
        id document = [media field:@"document"];
        return [document isKindOfClass:[TLDocument$document class]] ? TGQuickReplyDocumentTitle(document) : TGLocalized(@"Message.File");
    }
    if ([media isConstructor:@"messageMediaGeo"] || [media isConstructor:@"messageMediaVenue"])
        return TGLocalized(@"Message.Location");
    if ([media isConstructor:@"messageMediaContact"])
        return TGLocalized(@"Message.Contact");
    return TGLocalized(@"Message.File");
}

@implementation TGQuickReplyMessage

- (instancetype)initWithObject:(TGTLDynamicObject *)object
{
    self = [super init];
    if (self != nil)
    {
        _messageId = [object int32Field:@"id"];
        _text = [object stringField:@"message"] ?: @"";
        _entities = [object arrayField:@"entities"] ?: @[];
        id media = [object field:@"media"];
        _mediaTitle = [media isKindOfClass:[TGTLDynamicObject class]] ? TGQuickReplyMediaTitle(media) : nil;
    }
    return self;
}

- (NSString *)summary
{
    if (_mediaTitle.length == 0)
        return _text;
    return _text.length == 0 ? _mediaTitle : [[NSString alloc] initWithFormat:@"%@\n%@", _mediaTitle, _text];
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

+ (NSString *)greetingShortcut
{
    return @"hello";
}

+ (NSString *)awayShortcut
{
    return @"away";
}

+ (NSUInteger)quickRepliesLimit
{
    return (NSUInteger)TGAppConfigurationDouble([TGAppConfiguration currentConfiguration], @"quick_replies_limit", 100.0);
}

+ (NSUInteger)messagesLimit
{
    return (NSUInteger)TGAppConfigurationDouble([TGAppConfiguration currentConfiguration], @"quick_reply_messages_limit", 20.0);
}

+ (bool)isValidShortcut:(NSString *)shortcut
{
    if (shortcut.length == 0 || shortcut.length > TGQuickReplyShortcutMaximumLength)
        return false;
    NSMutableCharacterSet *allowedCharacters = [[NSCharacterSet letterCharacterSet] mutableCopy];
    [allowedCharacters formUnionWithCharacterSet:[NSCharacterSet decimalDigitCharacterSet]];
    [allowedCharacters addCharactersInString:@"_\u200c\u00b7"];
    return [shortcut rangeOfCharacterFromSet:[allowedCharacters invertedSet]].location == NSNotFound;
}

+ (SSignal *)messagesForShortcutId:(int32_t)shortcutId
{
    return [[TGTLDynamicRpc requestSignalWithMethod:@"messages.getQuickReplyMessages" parameters:@{@"shortcut_id": @(shortcutId), @"hash": @0LL}] map:^id(TGTLDynamicObject *result)
    {
        NSMutableArray *messages = [[NSMutableArray alloc] init];
        if ([result isKindOfClass:[TGTLDynamicObject class]])
        {
            for (TGTLDynamicObject *message in [result arrayField:@"messages"])
            {
                if ([message isKindOfClass:[TGTLDynamicObject class]] && [message isConstructor:@"message"])
                    [messages addObject:[[TGQuickReplyMessage alloc] initWithObject:message]];
            }
        }
        [messages sortUsingComparator:^NSComparisonResult(TGQuickReplyMessage *first, TGQuickReplyMessage *second)
        {
            return [@(first.messageId) compare:@(second.messageId)];
        }];
        return messages;
    }];
}

+ (SSignal *)confirmedRequestWithMethod:(NSString *)method parameters:(NSDictionary *)parameters
{
    return [[TGTLDynamicRpc requestSignalWithMethod:method parameters:parameters dynamicTypes:nil failOnFloodErrors:true] mapToSignal:^SSignal *(__unused id result)
    {
        return [SSignal complete];
    }];
}

+ (NSMutableDictionary *)sendingParametersForShortcut:(NSString *)shortcut
{
    int64_t randomId = (int64_t)(((uint64_t)arc4random() << 32) | arc4random());
    return [[NSMutableDictionary alloc] initWithDictionary:@{
        @"peer": [TGTLDynamicObject objectWithConstructor:@"inputPeerSelf" fields:@{}],
        @"random_id": @(randomId),
        @"quick_reply_shortcut": [TGTLDynamicObject objectWithConstructor:@"inputQuickReplyShortcut" fields:@{@"shortcut": shortcut}]
    }];
}

+ (SSignal *)addText:(NSString *)text toShortcut:(NSString *)shortcut
{
    NSMutableDictionary *parameters = [self sendingParametersForShortcut:shortcut];
    parameters[@"message"] = text;
    return [self confirmedRequestWithMethod:@"messages.sendMessage" parameters:parameters];
}

+ (SSignal *)addMedia:(TLInputMedia *)media toShortcut:(NSString *)shortcut
{
    NSMutableDictionary *parameters = [self sendingParametersForShortcut:shortcut];
    parameters[@"message"] = @"";
    parameters[@"media"] = media;
    return [self confirmedRequestWithMethod:@"messages.sendMedia" parameters:parameters];
}

+ (SSignal *)editText:(NSString *)text ofMessage:(TGQuickReplyMessage *)message shortcutId:(int32_t)shortcutId
{
    return [self confirmedRequestWithMethod:@"messages.editMessage" parameters:@{
        @"peer": [TGTLDynamicObject objectWithConstructor:@"inputPeerSelf" fields:@{}],
        @"id": @(message.messageId),
        @"message": text,
        @"quick_reply_shortcut_id": @(shortcutId)
    }];
}

+ (SSignal *)deleteMessage:(TGQuickReplyMessage *)message shortcutId:(int32_t)shortcutId
{
    return [self confirmedRequestWithMethod:@"messages.deleteQuickReplyMessages" parameters:@{@"shortcut_id": @(shortcutId), @"id": @[@(message.messageId)]}];
}

+ (SSignal *)renameShortcutId:(int32_t)shortcutId toShortcut:(NSString *)shortcut
{
    return [self confirmedRequestWithMethod:@"messages.editQuickReplyShortcut" parameters:@{@"shortcut_id": @(shortcutId), @"shortcut": shortcut}];
}

+ (SSignal *)deleteShortcutId:(int32_t)shortcutId
{
    return [self confirmedRequestWithMethod:@"messages.deleteQuickReplyShortcut" parameters:@{@"shortcut_id": @(shortcutId)}];
}

+ (SSignal *)reorderShortcutIds:(NSArray *)shortcutIds
{
    return [self confirmedRequestWithMethod:@"messages.reorderQuickReplies" parameters:@{@"order": shortcutIds}];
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
