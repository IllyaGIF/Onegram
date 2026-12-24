#import "TGMediaAttachment.h"

@class TGMessage;

#define TGReplyMessageMediaAttachmentType ((int)414002169)

@interface TGReplyMessageMediaAttachment : TGMediaAttachment <NSCopying, TGMediaAttachmentParser>

@property (nonatomic) int32_t replyMessageId;
@property (nonatomic, strong) TGMessage *replyMessage;
@property (nonatomic, strong) NSString *quoteText;
@property (nonatomic, strong) NSArray *quoteEntities;
@property (nonatomic, strong) NSData *pollOption;
@property (nonatomic) int64_t replyPeerId;

@end
