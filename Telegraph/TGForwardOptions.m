#import "TGForwardOptions.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTelegraph.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPeerIdAdapter.h"
#import "TGDialogFilterSignals.h"
#import "TGOnegramSettings.h"
#import "TGRichMessageMediaAttachment.h"

NSString *const TGForwardOptionsContentPropertyKey = @"onegramForwardOptions";

static const int32_t TGForwardOptionsDropAuthorFlag = 1 << 11;
static const int32_t TGForwardOptionsDropCaptionsFlag = 1 << 12;

static const int32_t TGForwardOptionsStoredNames = 1 << 0;
static const int32_t TGForwardOptionsStoredCaptions = 1 << 1;
static const int32_t TGForwardOptionsStoredNamesFollowCaptions = 1 << 2;
static const int32_t TGForwardOptionsStoredPresence = 1 << 3;

@interface TGForwardOptions ()
{
    bool _namesFollowCaptions;
}
@end

@implementation TGForwardOptions

- (instancetype)initWithHideNames:(bool)hideNames hideCaptions:(bool)hideCaptions
{
    return [self initWithHideNames:hideNames hideCaptions:hideCaptions namesFollowCaptions:false];
}

- (instancetype)initWithHideNames:(bool)hideNames hideCaptions:(bool)hideCaptions namesFollowCaptions:(bool)namesFollowCaptions
{
    self = [super init];
    if (self != nil)
    {
        _hideNames = hideNames;
        _hideCaptions = hideCaptions;
        _namesFollowCaptions = namesFollowCaptions;
    }
    return self;
}

- (instancetype)initWithStoredValue:(int32_t)storedValue
{
    if (storedValue == 0)
        return nil;
    return [self initWithHideNames:(storedValue & TGForwardOptionsStoredNames) != 0 hideCaptions:(storedValue & TGForwardOptionsStoredCaptions) != 0 namesFollowCaptions:(storedValue & TGForwardOptionsStoredNamesFollowCaptions) != 0];
}

- (int32_t)storedValue
{
    return TGForwardOptionsStoredPresence | (_hideNames ? TGForwardOptionsStoredNames : 0) | (_hideCaptions ? TGForwardOptionsStoredCaptions : 0) | (_namesFollowCaptions ? TGForwardOptionsStoredNamesFollowCaptions : 0);
}

- (int32_t)requestFlags
{
    if (_hideCaptions)
        return TGForwardOptionsDropAuthorFlag | TGForwardOptionsDropCaptionsFlag;
    return _hideNames ? TGForwardOptionsDropAuthorFlag : 0;
}

- (TGForwardOptions *)optionsByTogglingNames
{
    if (_hideNames)
        return [[TGForwardOptions alloc] initWithHideNames:false hideCaptions:false];
    return [[TGForwardOptions alloc] initWithHideNames:true hideCaptions:_hideCaptions];
}

- (TGForwardOptions *)optionsByTogglingCaptionsWithRemovableNames:(bool)removableNames
{
    if (_hideCaptions)
    {
        bool restoresNames = removableNames && _namesFollowCaptions;
        return [[TGForwardOptions alloc] initWithHideNames:_hideNames && !restoresNames hideCaptions:false];
    }
    bool removesNames = removableNames && !_hideNames;
    return [[TGForwardOptions alloc] initWithHideNames:_hideNames || removesNames hideCaptions:true namesFollowCaptions:removesNames];
}

+ (TGForwardOptions *)defaultOptions
{
    bool hideCaptions = [TGOnegramSettings boolForKey:TGOnegramSettingMessagesForwardNoCaption];
    bool hideNames = hideCaptions || [TGOnegramSettings boolForKey:TGOnegramSettingMessagesForwardNoAuthor];
    return [[TGForwardOptions alloc] initWithHideNames:hideNames hideCaptions:hideCaptions];
}

+ (TGForwardOptions *)optionsForMessage:(TGMessage *)message
{
    id options = message.contentProperties[TGForwardOptionsContentPropertyKey];
    return [options isKindOfClass:[TGForwardOptions class]] ? options : [self defaultOptions];
}

+ (NSArray *)messages:(NSArray *)messages withOptions:(TGForwardOptions *)options
{
    if (options == nil)
        return messages;
    NSMutableArray *result = [[NSMutableArray alloc] initWithCapacity:messages.count];
    for (TGMessage *message in messages)
    {
        TGMessage *configuredMessage = [message copy];
        NSMutableDictionary *properties = [[NSMutableDictionary alloc] initWithDictionary:message.contentProperties ?: @{}];
        properties[TGForwardOptionsContentPropertyKey] = options;
        configuredMessage.contentProperties = properties;
        [result addObject:configuredMessage];
    }
    return result;
}

+ (bool)attachmentCarriesCaption:(id)attachment
{
    if ([attachment isKindOfClass:[TGImageMediaAttachment class]] || [attachment isKindOfClass:[TGVideoMediaAttachment class]] || [attachment isKindOfClass:[TGAudioMediaAttachment class]])
        return true;
    return [attachment isKindOfClass:[TGDocumentMediaAttachment class]] && ![(TGDocumentMediaAttachment *)attachment isSticker];
}

+ (bool)messageHasCaption:(TGMessage *)message
{
    if (message.text.length == 0 && message.caption.length == 0)
        return false;
    for (id attachment in message.mediaAttachments)
    {
        if ([self attachmentCarriesCaption:attachment])
            return true;
    }
    return false;
}

+ (id)attachmentByRemovingCaption:(id)attachment
{
    if (![attachment respondsToSelector:@selector(caption)] || ![attachment respondsToSelector:@selector(setCaption:)] || ![attachment conformsToProtocol:@protocol(NSCopying)] || [attachment caption].length == 0)
        return attachment;
    id result = [attachment copy];
    [result setCaption:nil];
    return result;
}

+ (TGMessage *)messageByRemovingCaption:(TGMessage *)message
{
    if (![self messageHasCaption:message])
        return message;
    TGMessage *result = [message copy];
    result.text = nil;
    result.entities = nil;
    NSMutableArray *attachments = [[NSMutableArray alloc] init];
    for (id attachment in message.mediaAttachments)
        [attachments addObject:[self attachmentByRemovingCaption:attachment]];
    result.mediaAttachments = attachments;
    return result;
}

+ (int64_t)authorIdOfMessage:(TGMessage *)message
{
    return message.forwardPeerId != 0 ? message.forwardPeerId : message.fromUid;
}

+ (bool)canHideNamesOfMessages:(NSArray *)messages toPeerId:(int64_t)peerId
{
    if (TGPeerIdIsSecretChat(peerId))
        return false;
    bool hasForeignMessages = false;
    for (TGMessage *message in messages)
    {
        if (message.cid != TGTelegraphInstance.clientUserId || message.forwardPeerId != 0)
            hasForeignMessages = true;
    }
    return hasForeignMessages;
}

+ (bool)canHideCaptionsOfMessages:(NSArray *)messages
{
    for (TGMessage *message in messages)
    {
        if ([self messageHasCaption:message])
            return true;
    }
    return false;
}

+ (bool)hidingNamesRequiresPremiumForMessages:(NSArray *)messages
{
    if ([TGDialogFilterSignals hasPremium])
        return false;
    for (TGMessage *message in messages)
    {
        for (id attachment in message.mediaAttachments)
        {
            if ([attachment isKindOfClass:[TGRichMessageMediaAttachment class]])
                return true;
        }
    }
    return false;
}

+ (NSUInteger)authorCountInMessages:(NSArray *)messages
{
    NSMutableSet *authorIds = [[NSMutableSet alloc] init];
    for (TGMessage *message in messages)
        [authorIds addObject:@([self authorIdOfMessage:message])];
    return authorIds.count;
}

@end
