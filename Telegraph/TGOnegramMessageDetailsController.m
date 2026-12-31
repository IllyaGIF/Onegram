#import "TGOnegramMessageDetailsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "TGOnegramMessageHistory.h"
#import "TGOnegramActivityLog.h"
#import "TGCommentCollectionItem.h"
#import "TGCustomAlertView.h"
#import "TGTLDynamic.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTRpcError.h"

@interface TGOnegramMessageDetailsController ()
{
    TGMessage *_message;
    int64_t _peerId;
    NSDictionary *_serverCounters;
    id<SDisposable> _serverCountersDisposable;
    id<SDisposable> _readDateDisposable;
    id<SDisposable> _serverJSONDisposable;
    int32_t _serverReadDate;
    NSString *_serverReadDateError;
}

@end

static void TGOnegramAppendJSON(NSMutableString *output, id value, NSUInteger depth)
{
    NSString *indent = [@"" stringByPaddingToLength:depth * 2 withString:@" " startingAtIndex:0];
    NSString *innerIndent = [@"" stringByPaddingToLength:(depth + 1) * 2 withString:@" " startingAtIndex:0];
    if ([value isKindOfClass:[NSDictionary class]])
    {
        NSArray *keys = [[(NSDictionary *)value allKeys] sortedArrayUsingSelector:@selector(compare:)];
        if (keys.count == 0)
        {
            [output appendString:@"{}"];
            return;
        }
        [output appendString:@"{\n"];
        NSUInteger index = 0;
        for (NSString *key in keys)
        {
            [output appendString:innerIndent];
            TGOnegramAppendJSON(output, key, depth + 1);
            [output appendString:@": "];
            TGOnegramAppendJSON(output, ((NSDictionary *)value)[key], depth + 1);
            index++;
            [output appendString:index < keys.count ? @",\n" : @"\n"];
        }
        [output appendFormat:@"%@}", indent];
    }
    else if ([value isKindOfClass:[NSArray class]])
    {
        NSArray *array = value;
        if (array.count == 0)
        {
            [output appendString:@"[]"];
            return;
        }
        [output appendString:@"[\n"];
        NSUInteger index = 0;
        for (id item in array)
        {
            [output appendString:innerIndent];
            TGOnegramAppendJSON(output, item, depth + 1);
            index++;
            [output appendString:index < array.count ? @",\n" : @"\n"];
        }
        [output appendFormat:@"%@]", indent];
    }
    else if ([value isKindOfClass:[NSNumber class]])
    {
        if (value == (id)kCFBooleanTrue || value == (id)kCFBooleanFalse)
            [output appendString:[value boolValue] ? @"true" : @"false"];
        else
            [output appendString:[value stringValue]];
    }
    else if ([value isKindOfClass:[NSString class]])
    {
        NSString *string = value;
        [output appendString:@"\""];
        for (NSUInteger i = 0; i < string.length; i++)
        {
            unichar c = [string characterAtIndex:i];
            switch (c)
            {
                case '"': [output appendString:@"\\\""]; break;
                case '\\': [output appendString:@"\\\\"]; break;
                case '\n': [output appendString:@"\\n"]; break;
                case '\r': [output appendString:@"\\r"]; break;
                case '\t': [output appendString:@"\\t"]; break;
                default:
                    if (c < 0x20)
                        [output appendFormat:@"\\u%04x", (unsigned int)c];
                    else
                        [output appendFormat:@"%C", c];
                    break;
            }
        }
        [output appendString:@"\""];
    }
    else
        [output appendString:@"null"];
}

static NSString *TGOnegramCallbackDataString(NSData *data)
{
    if (data.length == 0)
        return @"";
    NSString *string = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (string != nil)
        return string;
    NSMutableString *hex = [[NSMutableString alloc] initWithCapacity:data.length * 2];
    const uint8_t *bytes = (const uint8_t *)data.bytes;
    for (NSUInteger i = 0; i < data.length; i++)
        [hex appendFormat:@"%02x", bytes[i]];
    return hex;
}

@implementation TGOnegramMessageDetailsController

- (instancetype)initWithMessage:(TGMessage *)message peerId:(int64_t)peerId
{
    self = [super initWithTitle:TGLocalized(@"OnegramDetails.Title")];
    if (self != nil)
    {
        _message = message;
        _peerId = peerId;
        [self requestServerCounters];
        [self requestServerReadDate];
    }
    return self;
}

- (void)dealloc
{
    [_serverCountersDisposable dispose];
    [_readDateDisposable dispose];
    [_serverJSONDisposable dispose];
}

- (void)requestServerReadDate
{
    if (!_message.outgoing || _peerId <= 0 || _peerId == TGTelegraphInstance.clientUserId || TGPeerIdIsSecretChat(_peerId) || _message.mid <= 0 || _message.mid >= TGMessageLocalMidBaseline)
        return;
    TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:_peerId];
    if (conversation == nil || [conversation isMessageUnread:_message])
        return;
    TGUser *user = [TGDatabaseInstance() loadUser:(int32_t)_peerId];
    if (user == nil || user.kind != TGUserKindGeneric)
        return;
    TGTLDynamicObject *inputPeer = [TGTLDynamicObject objectWithConstructor:@"inputPeerUser" fields:@{@"user_id": @(TGUserIdFromPeerId(_peerId)), @"access_hash": @(user.phoneNumberHash)}];
    __weak TGOnegramMessageDetailsController *weakSelf = self;
    _readDateDisposable = [[[TGTLDynamicRpc requestSignalWithMethod:@"messages.getOutboxReadDate" parameters:@{@"peer": inputPeer, @"msg_id": @(_message.mid)}] deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *result)
    {
        __strong TGOnegramMessageDetailsController *strongSelf = weakSelf;
        if (strongSelf == nil || ![result isKindOfClass:[TGTLDynamicObject class]])
            return;
        int32_t date = [result int32Field:@"date"];
        if (date > 0)
        {
            strongSelf->_serverReadDate = date;
            [strongSelf rebuild];
        }
    } error:^(id error)
    {
        NSString *description = [error isKindOfClass:[MTRpcError class]] ? ((MTRpcError *)error).errorDescription : [error description];
        TGLog(@"[Onegram] outbox read date request failed: %@", description);
        __strong TGOnegramMessageDetailsController *strongSelf = weakSelf;
        if (strongSelf == nil || description.length == 0)
            return;
        NSString *key = nil;
        if ([description rangeOfString:@"PRIVACY"].location != NSNotFound)
            key = @"OnegramDetails.ReadDateHidden";
        else if ([description rangeOfString:@"TOO_OLD"].location != NSNotFound)
            key = @"OnegramDetails.ReadDateTooOld";
        if (key != nil)
        {
            strongSelf->_serverReadDateError = TGLocalized(key);
            [strongSelf rebuild];
        }
    } completed:nil];
}

- (void)requestServerCounters
{
    if (!TGPeerIdIsChannel(_peerId) || _message.mid <= 0 || _message.mid >= TGMessageLocalMidBaseline)
        return;
    int64_t accessHash = [TGDatabaseInstance() loadConversationWithId:_peerId].accessHash;
    TGTLDynamicObject *inputChannel = [TGTLDynamicObject objectWithConstructor:@"inputChannel" fields:@{@"channel_id": @(TGChannelIdFromPeerId(_peerId)), @"access_hash": @(accessHash)}];
    TGTLDynamicObject *inputMessage = [TGTLDynamicObject objectWithConstructor:@"inputMessageID" fields:@{@"id": @(_message.mid)}];
    int32_t messageId = _message.mid;
    __weak TGOnegramMessageDetailsController *weakSelf = self;
    _serverCountersDisposable = [[[TGTLDynamicRpc requestSignalWithMethod:@"channels.getMessages" parameters:@{@"channel": inputChannel, @"id": @[inputMessage]}] deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]])
            return;
        for (TGTLDynamicObject *message in [result arrayField:@"messages"])
        {
            if (![message isKindOfClass:[TGTLDynamicObject class]] || ![message isConstructor:@"message"] || [message int32Field:@"id"] != messageId)
                continue;
            NSMutableDictionary *counters = [[NSMutableDictionary alloc] init];
            if ([message field:@"views"] != nil)
                counters[@"views"] = @([message int32Field:@"views"]);
            if ([message field:@"forwards"] != nil)
                counters[@"forwards"] = @([message int32Field:@"forwards"]);
            TGTLDynamicObject *replies = [message field:@"replies"];
            if ([replies isKindOfClass:[TGTLDynamicObject class]])
                counters[@"replies"] = @([replies int32Field:@"replies"]);
            TGTLDynamicObject *reactions = [message field:@"reactions"];
            if ([reactions isKindOfClass:[TGTLDynamicObject class]])
            {
                int32_t total = 0;
                for (TGTLDynamicObject *reactionCount in [reactions arrayField:@"results"])
                {
                    if ([reactionCount isKindOfClass:[TGTLDynamicObject class]])
                        total += [reactionCount int32Field:@"count"];
                }
                counters[@"reactions"] = @(total);
            }
            __strong TGOnegramMessageDetailsController *strongSelf = weakSelf;
            if (strongSelf != nil && counters.count != 0)
            {
                strongSelf->_serverCounters = counters;
                [strongSelf rebuild];
            }
        }
    } error:^(id error)
    {
        TGLog(@"[Onegram] message counters request failed: %@", error);
    } completed:nil];
}

- (NSString *)dateString:(NSTimeInterval)date
{
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.dateStyle = NSDateFormatterMediumStyle;
    formatter.timeStyle = NSDateFormatterMediumStyle;
    return [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:date]];
}

- (NSString *)nameForPeerId:(int64_t)peerId
{
    if (peerId > 0)
        return [[TGDatabaseInstance() loadUser:peerId] displayName];
    return [TGDatabaseInstance() loadConversationWithId:peerId].chatTitle;
}

- (NSString *)sizeString:(int64_t)size
{
    if (size < 1024)
        return [[NSString alloc] initWithFormat:@"%lld B", (long long)size];
    if (size < 1024 * 1024)
        return [[NSString alloc] initWithFormat:@"%.1f KB (%lld B)", (double)size / 1024.0, (long long)size];
    return [[NSString alloc] initWithFormat:@"%.2f MB (%lld B)", (double)size / (1024.0 * 1024.0), (long long)size];
}

- (NSString *)durationString:(int)duration
{
    if (duration >= 3600)
        return [[NSString alloc] initWithFormat:@"%d:%02d:%02d", duration / 3600, (duration / 60) % 60, duration % 60];
    return [[NSString alloc] initWithFormat:@"%d:%02d", duration / 60, duration % 60];
}

- (void)addRowWithTitle:(NSString *)title value:(NSString *)value toItems:(NSMutableArray *)items
{
    if (value.length == 0)
        return;
    [items addObject:[self actionWithTitle:title variant:value pressed:^
    {
        [[UIPasteboard generalPasteboard] setString:value];
    }]];
}

- (void)addPeerRowWithTitle:(NSString *)title peerId:(int64_t)peerId toItems:(NSMutableArray *)items
{
    if (peerId == 0)
        return;
    NSString *name = [self nameForPeerId:peerId];
    NSString *identifier = [[NSString alloc] initWithFormat:@"%lld", (long long)peerId];
    if (name.length != 0)
        [self addRowWithTitle:title value:name toItems:items];
    [self addRowWithTitle:name.length != 0 ? TGLocalized(@"OnegramDetails.Id") : title value:identifier toItems:items];
}

- (NSArray *)buildSections
{
    NSMutableArray *sections = [[NSMutableArray alloc] init];

    NSMutableArray *messageItems = [[NSMutableArray alloc] init];
    [self addRowWithTitle:TGLocalized(@"OnegramDetails.MessageId") value:[[NSString alloc] initWithFormat:@"%d", (int)_message.mid] toItems:messageItems];
    [self addRowWithTitle:TGLocalized(@"OnegramDetails.Date") value:[self dateString:_message.date] toItems:messageItems];
    if ([TGOnegramMessageHistory isDeletedMessageId:_message.mid peerId:_message.cid])
        [self addRowWithTitle:TGLocalized(@"OnegramHistory.DeletedRow") value:TGLocalized(@"OnegramHistory.DeletedRowValue") toItems:messageItems];
    if (_message.editDate > 0)
        [self addRowWithTitle:TGLocalized(@"OnegramDetails.EditDate") value:[self dateString:_message.editDate] toItems:messageItems];
    if (_message.outgoing)
    {
        int32_t readDate = [TGOnegramActivityLog readDateForMessageId:_message.mid peerId:_message.cid];
        if (_serverReadDate > 0)
            [self addRowWithTitle:TGLocalized(@"OnegramDetails.ReadDate") value:[self dateString:_serverReadDate] toItems:messageItems];
        else if (_serverReadDateError != nil && readDate <= 0)
            [self addRowWithTitle:TGLocalized(@"OnegramDetails.ReadDate") value:_serverReadDateError toItems:messageItems];
        if (_serverReadDate <= 0 && readDate > 0)
            [self addRowWithTitle:TGLocalized(@"OnegramDetails.ReadDate") value:[[NSString alloc] initWithFormat:TGLocalized(@"OnegramDetails.Approximately"), [self dateString:readDate]] toItems:messageItems];
    }
    else if (_message.fromUid > 0)
    {
        int32_t onlineDate = [TGOnegramActivityLog lastOnlineDateForUserId:_message.fromUid];
        if (onlineDate > 0)
            [self addRowWithTitle:TGLocalized(@"OnegramDetails.LastOnline") value:[self dateString:onlineDate] toItems:messageItems];
    }
    if (_serverCounters[@"views"] != nil)
        [self addRowWithTitle:TGLocalized(@"OnegramDetails.Views") value:[_serverCounters[@"views"] stringValue] toItems:messageItems];
    else if (_message.viewCount != nil)
        [self addRowWithTitle:TGLocalized(@"OnegramDetails.Views") value:[[NSString alloc] initWithFormat:@"%d", (int)_message.viewCount.viewCount] toItems:messageItems];
    if (_serverCounters[@"forwards"] != nil)
        [self addRowWithTitle:TGLocalized(@"OnegramDetails.Forwards") value:[_serverCounters[@"forwards"] stringValue] toItems:messageItems];
    if (_serverCounters[@"replies"] != nil)
        [self addRowWithTitle:TGLocalized(@"OnegramDetails.Replies") value:[_serverCounters[@"replies"] stringValue] toItems:messageItems];
    if (_serverCounters[@"reactions"] != nil)
        [self addRowWithTitle:TGLocalized(@"OnegramDetails.Reactions") value:[_serverCounters[@"reactions"] stringValue] toItems:messageItems];
    if (_message.groupedId != 0)
        [self addRowWithTitle:TGLocalized(@"OnegramDetails.GroupedId") value:[[NSString alloc] initWithFormat:@"%lld", (long long)_message.groupedId] toItems:messageItems];
    if (_message.authorSignature.length != 0)
        [self addRowWithTitle:TGLocalized(@"OnegramDetails.Signature") value:_message.authorSignature toItems:messageItems];
    NSString *text = _message.caption.length != 0 ? _message.caption : _message.text;
    if (text.length != 0)
        [self addRowWithTitle:TGLocalized(@"OnegramDetails.Length") value:[[NSString alloc] initWithFormat:@"%lu", (unsigned long)text.length] toItems:messageItems];
    if (_message.entities.count != 0)
        [self addRowWithTitle:TGLocalized(@"OnegramDetails.Entities") value:[[NSString alloc] initWithFormat:@"%lu", (unsigned long)_message.entities.count] toItems:messageItems];
    [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramDetails.Message") items:messageItems footer:nil]];

    TGMessageFactCheckContentProperty *factCheck = _message.contentProperties[TGMessageFactCheckContentPropertyKey];
    if ([factCheck isKindOfClass:[TGMessageFactCheckContentProperty class]] && factCheck.text.length != 0)
    {
        NSString *header = factCheck.country.length != 0 ? [[NSString alloc] initWithFormat:TGLocalized(@"OnegramFactCheck.TitleCountry"), factCheck.country] : TGLocalized(@"OnegramFactCheck.Title");
        NSString *factText = factCheck.text;
        [sections addObject:[self sectionWithHeader:header items:@[[self actionWithTitle:TGLocalized(@"Conversation.ContextMenuCopy") variant:nil pressed:^
        {
            [[UIPasteboard generalPasteboard] setString:factText];
        }]] footer:factText]];
    }

    NSMutableArray *peerItems = [[NSMutableArray alloc] init];
    [self addPeerRowWithTitle:TGLocalized(@"OnegramDetails.Chat") peerId:_peerId toItems:peerItems];
    if (_message.fromUid != 0 && _message.fromUid != _peerId)
        [self addPeerRowWithTitle:TGLocalized(@"OnegramDetails.Sender") peerId:_message.fromUid toItems:peerItems];
    if (peerItems.count != 0)
        [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramDetails.Peers") items:peerItems footer:nil]];

    for (TGMediaAttachment *attachment in _message.mediaAttachments)
    {
        NSMutableArray *items = [[NSMutableArray alloc] init];
        NSString *header = nil;
        if ([attachment isKindOfClass:[TGForwardedMessageMediaAttachment class]])
        {
            TGForwardedMessageMediaAttachment *forward = (TGForwardedMessageMediaAttachment *)attachment;
            header = TGLocalized(@"OnegramDetails.Forward");
            [self addPeerRowWithTitle:TGLocalized(@"OnegramDetails.ForwardFrom") peerId:forward.forwardPeerId toItems:items];
            if (forward.forwardAuthorUserId != 0 && forward.forwardAuthorUserId != forward.forwardPeerId)
                [self addPeerRowWithTitle:TGLocalized(@"OnegramDetails.Sender") peerId:forward.forwardAuthorUserId toItems:items];
            if (forward.forwardAuthorSignature.length != 0)
                [self addRowWithTitle:TGLocalized(@"OnegramDetails.Signature") value:forward.forwardAuthorSignature toItems:items];
            if (forward.forwardDate > 0)
                [self addRowWithTitle:TGLocalized(@"OnegramDetails.Date") value:[self dateString:forward.forwardDate] toItems:items];
            if (forward.forwardPostId != 0)
                [self addRowWithTitle:TGLocalized(@"OnegramDetails.MessageId") value:[[NSString alloc] initWithFormat:@"%d", (int)forward.forwardPostId] toItems:items];
        }
        else if ([attachment isKindOfClass:[TGImageMediaAttachment class]])
        {
            TGImageMediaAttachment *image = (TGImageMediaAttachment *)attachment;
            header = TGLocalized(@"Message.Photo");
            [self addRowWithTitle:TGLocalized(@"OnegramDetails.Id") value:[[NSString alloc] initWithFormat:@"%lld", (long long)image.imageId] toItems:items];
            CGSize dimensions = CGSizeZero;
            [image.imageInfo imageUrlForLargestSize:&dimensions];
            if (dimensions.width > 0)
                [self addRowWithTitle:TGLocalized(@"OnegramDetails.Dimensions") value:[[NSString alloc] initWithFormat:@"%d × %d", (int)dimensions.width, (int)dimensions.height] toItems:items];
            if (image.date > 0)
                [self addRowWithTitle:TGLocalized(@"OnegramDetails.Date") value:[self dateString:image.date] toItems:items];
        }
        else if ([attachment isKindOfClass:[TGVideoMediaAttachment class]])
        {
            TGVideoMediaAttachment *video = (TGVideoMediaAttachment *)attachment;
            header = video.roundMessage ? TGLocalized(@"Message.VideoMessage") : TGLocalized(@"Message.Video");
            [self addRowWithTitle:TGLocalized(@"OnegramDetails.Id") value:[[NSString alloc] initWithFormat:@"%lld", (long long)video.videoId] toItems:items];
            if (video.dimensions.width > 0)
                [self addRowWithTitle:TGLocalized(@"OnegramDetails.Dimensions") value:[[NSString alloc] initWithFormat:@"%d × %d", (int)video.dimensions.width, (int)video.dimensions.height] toItems:items];
            [self addRowWithTitle:TGLocalized(@"OnegramDetails.Duration") value:[self durationString:video.duration] toItems:items];
            int size = 0;
            [video.videoInfo urlWithQuality:1 actualQuality:NULL actualSize:&size];
            if (size > 0)
                [self addRowWithTitle:TGLocalized(@"OnegramDetails.Size") value:[self sizeString:size] toItems:items];
        }
        else if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]])
        {
            TGDocumentMediaAttachment *document = (TGDocumentMediaAttachment *)attachment;
            header = TGLocalized(@"Message.File");
            [self addRowWithTitle:TGLocalized(@"OnegramDetails.FileName") value:[document fileName] toItems:items];
            [self addRowWithTitle:TGLocalized(@"OnegramDetails.Id") value:[[NSString alloc] initWithFormat:@"%lld", (long long)document.documentId] toItems:items];
            [self addRowWithTitle:TGLocalized(@"OnegramDetails.MimeType") value:document.mimeType toItems:items];
            if (document.size > 0)
                [self addRowWithTitle:TGLocalized(@"OnegramDetails.Size") value:[self sizeString:document.size] toItems:items];
            if (document.datacenterId != 0)
                [self addRowWithTitle:TGLocalized(@"OnegramDetails.Datacenter") value:[[NSString alloc] initWithFormat:@"DC%d", document.datacenterId] toItems:items];
            if (document.date > 0)
                [self addRowWithTitle:TGLocalized(@"OnegramDetails.Date") value:[self dateString:document.date] toItems:items];
        }
        else if ([attachment isKindOfClass:[TGAudioMediaAttachment class]])
        {
            TGAudioMediaAttachment *audio = (TGAudioMediaAttachment *)attachment;
            header = TGLocalized(@"Message.Audio");
            [self addRowWithTitle:TGLocalized(@"OnegramDetails.Id") value:[[NSString alloc] initWithFormat:@"%lld", (long long)audio.audioId] toItems:items];
            [self addRowWithTitle:TGLocalized(@"OnegramDetails.Duration") value:[self durationString:audio.duration] toItems:items];
            if (audio.fileSize > 0)
                [self addRowWithTitle:TGLocalized(@"OnegramDetails.Size") value:[self sizeString:audio.fileSize] toItems:items];
            if (audio.datacenterId != 0)
                [self addRowWithTitle:TGLocalized(@"OnegramDetails.Datacenter") value:[[NSString alloc] initWithFormat:@"DC%d", (int)audio.datacenterId] toItems:items];
        }
        if (items.count != 0)
            [sections addObject:[self sectionWithHeader:[header uppercaseString] items:items footer:nil]];
    }

    NSMutableArray *buttonItems = [[NSMutableArray alloc] init];
    for (TGBotReplyMarkupRow *row in _message.replyMarkup.rows)
    {
        for (TGBotReplyMarkupButton *button in row.buttons)
        {
            NSString *title = button.text.length != 0 ? button.text : TGLocalized(@"OnegramDetails.Button");
            if ([button.action isKindOfClass:[TGBotReplyMarkupButtonActionCallback class]])
                [self addRowWithTitle:title value:TGOnegramCallbackDataString(((TGBotReplyMarkupButtonActionCallback *)button.action).data) toItems:buttonItems];
            else if ([button.action isKindOfClass:[TGBotReplyMarkupButtonActionUrl class]])
                [self addRowWithTitle:title value:((TGBotReplyMarkupButtonActionUrl *)button.action).url toItems:buttonItems];
            else if ([button.action isKindOfClass:[TGBotReplyMarkupButtonActionWebApp class]])
                [self addRowWithTitle:title value:((TGBotReplyMarkupButtonActionWebApp *)button.action).url toItems:buttonItems];
            else if ([button.action isKindOfClass:[TGBotReplyMarkupButtonActionCopyText class]])
                [self addRowWithTitle:title value:((TGBotReplyMarkupButtonActionCopyText *)button.action).text toItems:buttonItems];
            else if ([button.action isKindOfClass:[TGBotReplyMarkupButtonActionSwitchInline class]])
                [self addRowWithTitle:title value:((TGBotReplyMarkupButtonActionSwitchInline *)button.action).query toItems:buttonItems];
        }
    }
    if (buttonItems.count != 0)
        [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramDetails.Buttons") items:buttonItems footer:nil]];

    __weak TGOnegramMessageDetailsController *weakSelf = self;
    [sections addObject:[self sectionWithHeader:nil items:@[[self actionWithTitle:TGLocalized(@"OnegramDetails.CopyJSON") variant:nil pressed:^
    {
        __strong TGOnegramMessageDetailsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [[UIPasteboard generalPasteboard] setString:[strongSelf jsonDescription]];
    }]] footer:nil]];
    if (_message.mid > 0 && _message.mid < TGMessageLocalMidBaseline && !TGPeerIdIsSecretChat(_peerId))
    {
        [(TGCollectionMenuSection *)sections.lastObject addItem:[self actionWithTitle:TGLocalized(@"OnegramDetails.CopyServerJSON") variant:nil pressed:^
        {
            __strong TGOnegramMessageDetailsController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf copyServerJSON];
        }]];
    }

    [(TGCollectionMenuSection *)sections.lastObject addItem:[[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"OnegramDetails.CopyInfo")]];
    return sections;
}

+ (id)jsonValueForDynamicValue:(id)value
{
    if ([value isKindOfClass:[TGTLDynamicObject class]])
    {
        TGTLDynamicObject *object = value;
        NSMutableDictionary *result = [[NSMutableDictionary alloc] init];
        result[@"_"] = object.constructor ?: @"";
        [object.fields enumerateKeysAndObjectsUsingBlock:^(NSString *key, id fieldValue, __unused BOOL *stop)
        {
            id converted = [self jsonValueForDynamicValue:fieldValue];
            if (converted != nil)
                result[key] = converted;
        }];
        return result;
    }
    if ([value isKindOfClass:[NSArray class]])
    {
        NSMutableArray *result = [[NSMutableArray alloc] init];
        for (id item in (NSArray *)value)
        {
            id converted = [self jsonValueForDynamicValue:item];
            if (converted != nil)
                [result addObject:converted];
        }
        return result;
    }
    if ([value isKindOfClass:[NSData class]])
    {
        NSData *data = value;
        NSMutableString *hex = [[NSMutableString alloc] initWithCapacity:data.length * 2];
        const uint8_t *bytes = data.bytes;
        for (NSUInteger i = 0; i < data.length; i++)
            [hex appendFormat:@"%02x", bytes[i]];
        return hex;
    }
    if ([value isKindOfClass:[NSString class]] || [value isKindOfClass:[NSNumber class]])
        return value;
    return value == nil ? nil : [value description];
}

- (void)copyServerJSON
{
    TGTLDynamicObject *inputMessage = [TGTLDynamicObject objectWithConstructor:@"inputMessageID" fields:@{@"id": @(_message.mid)}];
    SSignal *request = nil;
    if (TGPeerIdIsChannel(_peerId))
    {
        int64_t accessHash = [TGDatabaseInstance() loadConversationWithId:_peerId].accessHash;
        TGTLDynamicObject *inputChannel = [TGTLDynamicObject objectWithConstructor:@"inputChannel" fields:@{@"channel_id": @(TGChannelIdFromPeerId(_peerId)), @"access_hash": @(accessHash)}];
        request = [TGTLDynamicRpc requestSignalWithMethod:@"channels.getMessages" parameters:@{@"channel": inputChannel, @"id": @[inputMessage]}];
    }
    else
        request = [TGTLDynamicRpc requestSignalWithMethod:@"messages.getMessages" parameters:@{@"id": @[inputMessage]}];
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.2];
    int32_t messageId = _message.mid;
    [_serverJSONDisposable dispose];
    _serverJSONDisposable = [[request deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *result)
    {
        [progressWindow dismiss:true];
        TGTLDynamicObject *found = nil;
        for (TGTLDynamicObject *message in [result isKindOfClass:[TGTLDynamicObject class]] ? [result arrayField:@"messages"] : nil)
        {
            if ([message isKindOfClass:[TGTLDynamicObject class]] && [message int32Field:@"id"] == messageId && ![message isConstructor:@"messageEmpty"])
                found = message;
        }
        if (found == nil)
        {
            [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramDetails.ServerJSONMissing") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
            return;
        }
        NSMutableString *output = [[NSMutableString alloc] init];
        TGOnegramAppendJSON(output, [TGOnegramMessageDetailsController jsonValueForDynamicValue:found], 0);
        [[UIPasteboard generalPasteboard] setString:output];
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"OnegramDetails.ServerJSONCopied") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } error:^(id error)
    {
        [progressWindow dismiss:true];
        NSString *description = [error isKindOfClass:[MTRpcError class]] ? ((MTRpcError *)error).errorDescription : ([error isKindOfClass:[NSError class]] ? ((NSError *)error).localizedDescription : nil);
        [TGCustomAlertView presentAlertWithTitle:nil message:description.length != 0 ? description : TGLocalized(@"OnegramDetails.ServerJSONMissing") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil];
}

- (NSDictionary *)jsonForEntity:(TGMessageEntity *)entity
{
    NSMutableDictionary *result = [[NSMutableDictionary alloc] init];
    NSString *type = NSStringFromClass([entity class]);
    if ([type hasPrefix:@"TGMessageEntity"])
        type = [type substringFromIndex:@"TGMessageEntity".length];
    result[@"type"] = [type lowercaseString];
    result[@"offset"] = @(entity.range.location);
    result[@"length"] = @(entity.range.length);
    if ([entity isKindOfClass:[TGMessageEntityTextUrl class]] && ((TGMessageEntityTextUrl *)entity).url != nil)
        result[@"url"] = ((TGMessageEntityTextUrl *)entity).url;
    if ([entity isKindOfClass:[TGMessageEntityPre class]] && ((TGMessageEntityPre *)entity).language.length != 0)
        result[@"language"] = ((TGMessageEntityPre *)entity).language;
    if ([entity isKindOfClass:[TGMessageEntityMentionName class]])
        result[@"user_id"] = @(((TGMessageEntityMentionName *)entity).userId);
    if ([entity isKindOfClass:[TGMessageEntityFormattedDate class]])
        result[@"date"] = @(((TGMessageEntityFormattedDate *)entity).date);
    if ([entity isKindOfClass:[TGMessageEntityCustomEmoji class]])
        result[@"document_id"] = @(((TGMessageEntityCustomEmoji *)entity).documentId);
    return result;
}

- (NSDictionary *)jsonForAttachment:(TGMediaAttachment *)attachment
{
    NSMutableDictionary *result = [[NSMutableDictionary alloc] init];
    if ([attachment isKindOfClass:[TGImageMediaAttachment class]])
    {
        result[@"type"] = @"photo";
        result[@"id"] = @(((TGImageMediaAttachment *)attachment).imageId);
    }
    else if ([attachment isKindOfClass:[TGVideoMediaAttachment class]])
    {
        TGVideoMediaAttachment *video = (TGVideoMediaAttachment *)attachment;
        result[@"type"] = video.roundMessage ? @"video_note" : @"video";
        result[@"id"] = @(video.videoId);
        result[@"duration"] = @(video.duration);
        result[@"w"] = @((int)video.dimensions.width);
        result[@"h"] = @((int)video.dimensions.height);
    }
    else if ([attachment isKindOfClass:[TGDocumentMediaAttachment class]])
    {
        TGDocumentMediaAttachment *document = (TGDocumentMediaAttachment *)attachment;
        result[@"type"] = @"document";
        result[@"id"] = @(document.documentId);
        result[@"size"] = @(document.size);
        result[@"dc_id"] = @(document.datacenterId);
        if (document.mimeType != nil)
            result[@"mime_type"] = document.mimeType;
        if ([document fileName] != nil)
            result[@"file_name"] = [document fileName];
    }
    else if ([attachment isKindOfClass:[TGAudioMediaAttachment class]])
    {
        TGAudioMediaAttachment *audio = (TGAudioMediaAttachment *)attachment;
        result[@"type"] = @"audio";
        result[@"id"] = @(audio.audioId);
        result[@"duration"] = @(audio.duration);
    }
    else if ([attachment isKindOfClass:[TGForwardedMessageMediaAttachment class]])
    {
        TGForwardedMessageMediaAttachment *forward = (TGForwardedMessageMediaAttachment *)attachment;
        result[@"type"] = @"fwd_from";
        result[@"from_id"] = @(forward.forwardPeerId);
        if (forward.forwardAuthorUserId != 0)
            result[@"author_id"] = @(forward.forwardAuthorUserId);
        result[@"date"] = @(forward.forwardDate);
        if (forward.forwardPostId != 0)
            result[@"channel_post"] = @(forward.forwardPostId);
        if (forward.forwardAuthorSignature.length != 0)
            result[@"post_author"] = forward.forwardAuthorSignature;
    }
    else if ([attachment isKindOfClass:[TGReplyMessageMediaAttachment class]])
    {
        result[@"type"] = @"reply_to";
        result[@"reply_to_msg_id"] = @(((TGReplyMessageMediaAttachment *)attachment).replyMessageId);
    }
    else
        result[@"type"] = NSStringFromClass([attachment class]);
    return result;
}

- (NSString *)jsonDescription
{
    NSMutableDictionary *json = [[NSMutableDictionary alloc] init];
    json[@"id"] = @(_message.mid);
    json[@"peer_id"] = @(_peerId);
    if (_message.fromUid != 0)
        json[@"from_id"] = @(_message.fromUid);
    json[@"date"] = @((int32_t)_message.date);
    json[@"out"] = @(_message.outgoing ? true : false);
    if (_message.editDate > 0)
        json[@"edit_date"] = @((int32_t)_message.editDate);
    if (_message.text.length != 0)
        json[@"message"] = _message.text;
    if (_message.viewCount != nil)
        json[@"views"] = @(_message.viewCount.viewCount);
    if (_message.groupedId != 0)
        json[@"grouped_id"] = @(_message.groupedId);
    if (_message.authorSignature.length != 0)
        json[@"post_author"] = _message.authorSignature;
    NSMutableArray *entities = [[NSMutableArray alloc] init];
    for (TGMessageEntity *entity in _message.entities)
    {
        if ([entity isKindOfClass:[TGMessageEntity class]])
            [entities addObject:[self jsonForEntity:entity]];
    }
    if (entities.count != 0)
        json[@"entities"] = entities;
    NSMutableArray *media = [[NSMutableArray alloc] init];
    for (TGMediaAttachment *attachment in _message.mediaAttachments)
        [media addObject:[self jsonForAttachment:attachment]];
    if (media.count != 0)
        json[@"media"] = media;
    NSMutableArray *rows = [[NSMutableArray alloc] init];
    for (TGBotReplyMarkupRow *row in _message.replyMarkup.rows)
    {
        NSMutableArray *buttons = [[NSMutableArray alloc] init];
        for (TGBotReplyMarkupButton *button in row.buttons)
        {
            NSMutableDictionary *buttonJson = [[NSMutableDictionary alloc] init];
            buttonJson[@"text"] = button.text ?: @"";
            if ([button.action isKindOfClass:[TGBotReplyMarkupButtonActionCallback class]])
                buttonJson[@"data"] = TGOnegramCallbackDataString(((TGBotReplyMarkupButtonActionCallback *)button.action).data);
            else if ([button.action isKindOfClass:[TGBotReplyMarkupButtonActionUrl class]] && ((TGBotReplyMarkupButtonActionUrl *)button.action).url != nil)
                buttonJson[@"url"] = ((TGBotReplyMarkupButtonActionUrl *)button.action).url;
            else if ([button.action isKindOfClass:[TGBotReplyMarkupButtonActionWebApp class]] && ((TGBotReplyMarkupButtonActionWebApp *)button.action).url != nil)
                buttonJson[@"web_app"] = ((TGBotReplyMarkupButtonActionWebApp *)button.action).url;
            else if ([button.action isKindOfClass:[TGBotReplyMarkupButtonActionCopyText class]] && ((TGBotReplyMarkupButtonActionCopyText *)button.action).text != nil)
                buttonJson[@"copy_text"] = ((TGBotReplyMarkupButtonActionCopyText *)button.action).text;
            [buttons addObject:buttonJson];
        }
        [rows addObject:buttons];
    }
    if (rows.count != 0)
        json[@"reply_markup"] = rows;
    NSMutableString *output = [[NSMutableString alloc] init];
    TGOnegramAppendJSON(output, json, 0);
    return output;
}

@end
