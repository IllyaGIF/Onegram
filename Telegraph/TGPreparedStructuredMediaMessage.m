#import "TGPreparedStructuredMediaMessage.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGStructuredMediaAttachment.h"
#import "TLRPCmessages_sendMessage_manual.h"

@implementation TGPreparedStructuredMediaMessage

- (instancetype)initWithAttachment:(TGStructuredMediaAttachment *)attachment replyMessage:(TGMessage *)replyMessage replyMarkup:(TGReplyMarkupAttachment *)replyMarkup
{
    self = [super init];
    if (self != nil)
    {
        _attachment = [attachment attachmentForSending];
        self.replyMessage = replyMessage;
        self.replyMarkup = replyMarkup;
    }
    return self;
}

- (TLInputMedia *)inputMedia
{
    return [TLInputMedia$inputMediaDynamic_manual inputMediaWithObject:[_attachment telegraphInputMedia]];
}

- (TGMessage *)message
{
    TGMessage *message = [[TGMessage alloc] init];
    message.mid = self.mid;
    message.date = self.date;
    message.isBroadcast = self.isBroadcast;
    message.messageLifetime = self.messageLifetime;
    
    NSMutableArray *attachments = [[NSMutableArray alloc] initWithObjects:_attachment, nil];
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
