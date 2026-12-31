#import "TGStoryMediaAttachment.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/NSInputStream+TL.h"

#import "TGDatabase.h"
#import "TGStoryItem.h"

@implementation TGStoryMediaAttachment

- (instancetype)init
{
    self = [super init];
    if (self != nil)
        self.type = TGStoryMediaAttachmentType;
    return self;
}

- (instancetype)initWithPeerId:(int64_t)peerId storyId:(int32_t)storyId viaMention:(bool)viaMention state:(TGStoryMediaState)state
{
    self = [self init];
    if (self != nil)
    {
        _peerId = peerId;
        _storyId = storyId;
        _viaMention = viaMention;
        _state = state;
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    return [self initWithPeerId:[coder decodeInt64ForKey:@"peerId"] storyId:[coder decodeInt32ForKey:@"storyId"] viaMention:[coder decodeBoolForKey:@"viaMention"] state:(TGStoryMediaState)[coder decodeInt32ForKey:@"state"]];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInt64:_peerId forKey:@"peerId"];
    [coder encodeInt32:_storyId forKey:@"storyId"];
    [coder encodeBool:_viaMention forKey:@"viaMention"];
    [coder encodeInt32:(int32_t)_state forKey:@"state"];
}

- (NSUInteger)hash
{
    return (NSUInteger)_storyId;
}

- (BOOL)isEqual:(id)object
{
    if (![object isKindOfClass:[TGStoryMediaAttachment class]])
        return false;
    TGStoryMediaAttachment *other = object;
    return _peerId == other->_peerId && _storyId == other->_storyId && _viaMention == other->_viaMention && _state == other->_state;
}

- (void)serialize:(NSMutableData *)data
{
    NSData *serializedData = [NSKeyedArchiver archivedDataWithRootObject:self];
    int32_t length = (int32_t)serializedData.length;
    [data appendBytes:&length length:4];
    [data appendData:serializedData];
}

- (TGMediaAttachment *)parseMediaAttachment:(NSInputStream *)is
{
    int32_t length = [is readInt32];
    NSData *data = [is readData:length];
    @try
    {
        id attachment = [NSKeyedUnarchiver unarchiveObjectWithData:data];
        if ([attachment isKindOfClass:[TGStoryMediaAttachment class]])
            return attachment;
    }
    @catch (__unused NSException *e)
    {
    }
    return nil;
}

- (NSArray *)attachmentsWithStory:(TGStoryItem *)story conversationId:(int64_t)conversationId messageId:(int32_t)messageId
{
    TGStoryMediaState state = TGStoryMediaStateNotLoaded;
    TGMediaAttachment *media = nil;
    if (story.kind == TGStoryItemKindDeleted)
        state = TGStoryMediaStateUnavailable;
    else if ([story hasMedia])
    {
        state = TGStoryMediaStateLoaded;
        if (story.image != nil)
        {
            story.image.caption = story.caption;
            story.image.originInfo = [self originInfo:story.image.originInfo conversationId:conversationId messageId:messageId];
            media = story.image;
        }
        else
        {
            story.video.caption = story.caption;
            story.video.originInfo = [self originInfo:story.video.originInfo conversationId:conversationId messageId:messageId];
            media = story.video;
        }
    }
    TGStoryMediaAttachment *attachment = [[TGStoryMediaAttachment alloc] initWithPeerId:_peerId storyId:_storyId viaMention:_viaMention state:state];
    return media != nil ? @[attachment, media] : @[attachment];
}

- (TGMediaOriginInfo *)originInfo:(TGMediaOriginInfo *)originInfo conversationId:(int64_t)conversationId messageId:(int32_t)messageId
{
    if (originInfo == nil || conversationId == 0 || messageId == 0)
        return originInfo;
    return [TGMediaOriginInfo mediaOriginInfoWithFileReference:originInfo.fileReference fileReferences:originInfo.fileReferences cid:conversationId mid:messageId];
}

+ (TGStoryMediaAttachment *)storyInMediaAttachments:(NSArray *)mediaAttachments
{
    for (TGMediaAttachment *attachment in mediaAttachments)
    {
        if (attachment.type == TGStoryMediaAttachmentType)
            return (TGStoryMediaAttachment *)attachment;
    }
    return nil;
}

+ (NSString *)displayTextForMessage:(TGMessage *)message
{
    TGStoryMediaAttachment *story = [self storyInMediaAttachments:message.mediaAttachments];
    if (story == nil || story.state == TGStoryMediaStateLoaded)
        return message.text;
    NSString *peerName = @"";
    if (TGPeerIdIsUser(story.peerId))
        peerName = [TGDatabaseInstance() loadUser:story.peerId].displayName ?: @"";
    else
        peerName = [TGDatabaseInstance() loadConversationWithId:story.peerId].chatTitle ?: @"";
    return [[NSString alloc] initWithFormat:TGLocalized(story.state == TGStoryMediaStateUnavailable ? @"Message.ForwardedExpiredStoryShort" : @"Message.ForwardedStoryShort"), peerName];
}

@end
