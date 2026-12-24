#import "TGCollectionMenuController.h"

@class TGPollMediaAttachment;

@interface TGPollResultsController : TGCollectionMenuController

- (instancetype)initWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash messageId:(int32_t)messageId poll:(TGPollMediaAttachment *)poll focusOption:(NSData *)focusOption;

@end
