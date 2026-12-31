#import "TGPreparedRichMessage.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGRichMessage.h"
#import "TGRichMessageInput.h"
#import "TGRichMessageMediaAttachment.h"

@implementation TGPreparedRichMessage

- (instancetype)initWithRichMessage:(TGRichMessage *)richMessage replyMessage:(TGMessage *)replyMessage replyMarkup:(TGReplyMarkupAttachment *)replyMarkup
{
    self = [super init];
    if (self != nil)
    {
        _richMessage = richMessage;
        self.replyMessage = replyMessage;
        self.replyMarkup = replyMarkup;
    }
    return self;
}

- (NSData *)serializedInput
{
    return [TGRichMessageInput serializedInputForRichMessage:_richMessage];
}

- (TGMessage *)message
{
    TGMessage *message = [[TGMessage alloc] init];
    message.mid = self.mid;
    message.date = self.date;
    message.isBroadcast = self.isBroadcast;
    message.messageLifetime = self.messageLifetime;
    message.text = [_richMessage plainText];

    NSMutableArray *attachments = [[NSMutableArray alloc] init];
    [attachments addObject:[[TGRichMessageMediaAttachment alloc] initWithRichMessage:_richMessage]];

    if (self.replyMessage != nil)
    {
        TGReplyMessageMediaAttachment *replyMedia = [[TGReplyMessageMediaAttachment alloc] init];
        replyMedia.replyMessageId = self.replyMessage.mid;
        replyMedia.replyMessage = self.replyMessage;
        [attachments addObject:replyMedia];
    }

    if (self.replyMarkup != nil)
        [attachments addObject:self.replyMarkup];

    message.mediaAttachments = attachments;
    return message;
}

@end
