#import "TGPreparedMessage.h"

@class TGRichMessage;

@interface TGPreparedRichMessage : TGPreparedMessage

@property (nonatomic, strong, readonly) TGRichMessage *richMessage;

- (instancetype)initWithRichMessage:(TGRichMessage *)richMessage replyMessage:(TGMessage *)replyMessage replyMarkup:(TGReplyMarkupAttachment *)replyMarkup;

- (NSData *)serializedInput;

@end
