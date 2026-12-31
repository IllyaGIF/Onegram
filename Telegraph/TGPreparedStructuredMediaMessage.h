#import "TGPreparedMessage.h"

@class TGStructuredMediaAttachment;
@class TLInputMedia;

@interface TGPreparedStructuredMediaMessage : TGPreparedMessage

@property (nonatomic, strong, readonly) TGStructuredMediaAttachment *attachment;

- (instancetype)initWithAttachment:(TGStructuredMediaAttachment *)attachment replyMessage:(TGMessage *)replyMessage replyMarkup:(TGReplyMarkupAttachment *)replyMarkup;

- (TLInputMedia *)inputMedia;

@end
