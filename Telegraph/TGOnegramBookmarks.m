#import "TGOnegramBookmarks.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAppDelegate.h"
#import "TGTelegraph.h"
#import "TGDatabase.h"
#import "TGStoryMediaAttachment.h"
#import "TGPollMediaAttachment.h"
#import "TGStructuredMediaAttachment.h"

NSString *const TGOnegramBookmarksDidChangeNotification = @"TGOnegramBookmarksDidChangeNotification";

static const NSUInteger TGOnegramBookmarkPreviewLimit = 240;

@interface TGOnegramBookmark ()

@property (nonatomic) int64_t peerId;
@property (nonatomic) int32_t messageId;
@property (nonatomic) int32_t date;
@property (nonatomic) int32_t messageDate;
@property (nonatomic, strong) NSString *chatTitle;
@property (nonatomic, strong) NSString *authorName;
@property (nonatomic, strong) NSString *text;

@end

@implementation TGOnegramBookmark

- (instancetype)initWithDictionary:(NSDictionary *)dictionary
{
    self = [super init];
    if (self != nil)
    {
        _peerId = [dictionary[@"peerId"] longLongValue];
        _messageId = [dictionary[@"messageId"] intValue];
        _date = [dictionary[@"date"] intValue];
        _messageDate = [dictionary[@"messageDate"] intValue];
        _chatTitle = [dictionary[@"chatTitle"] isKindOfClass:[NSString class]] ? dictionary[@"chatTitle"] : @"";
        _authorName = [dictionary[@"authorName"] isKindOfClass:[NSString class]] ? dictionary[@"authorName"] : @"";
        _text = [dictionary[@"text"] isKindOfClass:[NSString class]] ? dictionary[@"text"] : @"";
    }
    return self;
}

- (NSDictionary *)dictionary
{
    return @{
        @"peerId": @(_peerId),
        @"messageId": @(_messageId),
        @"date": @(_date),
        @"messageDate": @(_messageDate),
        @"chatTitle": _chatTitle ?: @"",
        @"authorName": _authorName ?: @"",
        @"text": _text ?: @""
    };
}

@end

@implementation TGOnegramBookmarks

static NSMutableArray *TGOnegramBookmarksCache = nil;
static int64_t TGOnegramBookmarksCacheUserId = 0;

+ (NSString *)storagePathForUserId:(int64_t)userId
{
    return [[TGAppDelegate documentsPath] stringByAppendingPathComponent:[[NSString alloc] initWithFormat:@"onegram-bookmarks-%lld.plist", (long long)userId]];
}

+ (NSMutableArray *)storage
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    if (TGOnegramBookmarksCache == nil || TGOnegramBookmarksCacheUserId != userId)
    {
        NSMutableArray *bookmarks = [[NSMutableArray alloc] init];
        NSArray *stored = [[NSArray alloc] initWithContentsOfFile:[self storagePathForUserId:userId]];
        for (id entry in stored)
        {
            if (![entry isKindOfClass:[NSDictionary class]])
                continue;
            TGOnegramBookmark *bookmark = [[TGOnegramBookmark alloc] initWithDictionary:entry];
            if (bookmark.peerId != 0 && bookmark.messageId != 0)
                [bookmarks addObject:bookmark];
        }
        TGOnegramBookmarksCache = bookmarks;
        TGOnegramBookmarksCacheUserId = userId;
    }
    return TGOnegramBookmarksCache;
}

+ (void)commit
{
    NSMutableArray *serialized = [[NSMutableArray alloc] init];
    for (TGOnegramBookmark *bookmark in TGOnegramBookmarksCache)
        [serialized addObject:[bookmark dictionary]];
    [serialized writeToFile:[self storagePathForUserId:TGOnegramBookmarksCacheUserId] atomically:true];
    [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramBookmarksDidChangeNotification object:nil];
}

+ (NSArray *)bookmarks
{
    return [[NSArray alloc] initWithArray:[self storage]];
}

+ (NSUInteger)count
{
    return [self storage].count;
}

+ (NSUInteger)indexOfMessageId:(int32_t)messageId peerId:(int64_t)peerId
{
    NSArray *storage = [self storage];
    for (NSUInteger index = 0; index < storage.count; index++)
    {
        TGOnegramBookmark *bookmark = storage[index];
        if (bookmark.messageId == messageId && bookmark.peerId == peerId)
            return index;
    }
    return NSNotFound;
}

+ (bool)isBookmarkedMessageId:(int32_t)messageId peerId:(int64_t)peerId
{
    return [self indexOfMessageId:messageId peerId:peerId] != NSNotFound;
}

+ (NSString *)titleForPeerId:(int64_t)peerId
{
    if (peerId == TGTelegraphInstance.clientUserId)
        return TGLocalized(@"DialogList.SavedMessages");
    if (peerId > 0)
        return [[TGDatabaseInstance() loadUser:peerId] displayName] ?: @"";
    return [TGDatabaseInstance() loadConversationWithId:peerId].chatTitle ?: @"";
}

+ (NSString *)previewTextForMessage:(TGMessage *)message
{
    NSString *caption = message.caption;
    NSString *text = caption.length == 0 ? message.text : caption;
    if (text.length == 0)
    {
        for (TGMediaAttachment *attachment in message.mediaAttachments)
        {
            if ([attachment isKindOfClass:[TGImageMediaAttachment class]])
                text = TGLocalized(@"Message.Photo");
            else if ([attachment isKindOfClass:[TGVideoMediaAttachment class]])
                text = ((TGVideoMediaAttachment *)attachment).roundMessage ? TGLocalized(@"Message.VideoMessage") : TGLocalized(@"Message.Video");
            else if ([attachment isKindOfClass:[TGAudioMediaAttachment class]])
                text = TGLocalized(@"Message.Audio");
            else if ([attachment isKindOfClass:[TGLocationMediaAttachment class]])
                text = TGLocalized(@"Message.Location");
            else if ([attachment isKindOfClass:[TGContactMediaAttachment class]])
                text = TGLocalized(@"Message.Contact");
            else if ([attachment isKindOfClass:[TGStoryMediaAttachment class]])
            {
                text = TGLocalized(@"Message.Story");
                break;
            }
            else if ([attachment isKindOfClass:[TGStructuredMediaAttachment class]])
                text = [(TGStructuredMediaAttachment *)attachment previewText];
            else if ([attachment isKindOfClass:[TGPollMediaAttachment class]])
                text = ((TGPollMediaAttachment *)attachment).question;
            else if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]])
            {
                TGDocumentMediaAttachment *document = (TGDocumentMediaAttachment *)attachment;
                if ([document isSticker])
                    text = TGLocalized(@"Message.Sticker");
                else if ([document isVoice])
                    text = TGLocalized(@"Message.Audio");
                else if ([document isRoundVideo])
                    text = TGLocalized(@"Message.VideoMessage");
                else if ([document isAnimated])
                    text = TGLocalized(@"Message.Animation");
                else
                    text = [document fileName].length != 0 ? [document fileName] : TGLocalized(@"Message.File");
            }
            if (text.length != 0)
                break;
        }
    }
    if (text.length > TGOnegramBookmarkPreviewLimit)
        text = [[text substringToIndex:[text rangeOfComposedCharacterSequenceAtIndex:TGOnegramBookmarkPreviewLimit].location] stringByAppendingString:@"…"];
    return text ?: @"";
}

+ (void)addBookmarkForMessage:(TGMessage *)message peerId:(int64_t)peerId
{
    if (message == nil || message.mid == 0 || peerId == 0 || [self isBookmarkedMessageId:message.mid peerId:peerId])
        return;

    TGOnegramBookmark *bookmark = [[TGOnegramBookmark alloc] init];
    bookmark.peerId = peerId;
    bookmark.messageId = message.mid;
    bookmark.date = (int32_t)[[NSDate date] timeIntervalSince1970];
    bookmark.messageDate = (int32_t)message.date;
    bookmark.chatTitle = [self titleForPeerId:peerId];
    bookmark.authorName = message.fromUid > 0 ? ([[TGDatabaseInstance() loadUser:message.fromUid] displayName] ?: @"") : [self titleForPeerId:message.fromUid != 0 ? message.fromUid : peerId];
    bookmark.text = [self previewTextForMessage:message];
    [[self storage] insertObject:bookmark atIndex:0];
    [self commit];
}

+ (void)removeBookmarkWithMessageId:(int32_t)messageId peerId:(int64_t)peerId
{
    NSUInteger index = [self indexOfMessageId:messageId peerId:peerId];
    if (index == NSNotFound)
        return;
    [[self storage] removeObjectAtIndex:index];
    [self commit];
}

+ (void)removeBookmarksWithPeerId:(int64_t)peerId
{
    NSMutableArray *storage = [self storage];
    NSUInteger initialCount = storage.count;
    for (NSInteger index = (NSInteger)storage.count - 1; index >= 0; index--)
    {
        if (((TGOnegramBookmark *)storage[(NSUInteger)index]).peerId == peerId)
            [storage removeObjectAtIndex:(NSUInteger)index];
    }
    if (storage.count != initialCount)
        [self commit];
}

+ (void)removeAllBookmarks
{
    NSMutableArray *storage = [self storage];
    if (storage.count == 0)
        return;
    [storage removeAllObjects];
    [self commit];
}

@end
