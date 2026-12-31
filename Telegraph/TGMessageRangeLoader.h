#import <Foundation/Foundation.h>

@class SSignal;
@class TGMessage;

#ifdef __cplusplus
extern "C" {
#endif

extern const NSUInteger TGServerMessageBatchSize;

NSArray *TGServerMessageBatches(NSArray *items);

#ifdef __cplusplus
}
#endif

@interface TGMessageRangeLoader : NSObject

@property (nonatomic, readonly) int64_t peerId;
@property (nonatomic) int64_t attachedPeerId;
@property (nonatomic) int32_t attachedMessageIdOffset;
@property (nonatomic) int32_t topicId;
@property (nonatomic) int64_t threadPeerId;

- (instancetype)initWithPeerId:(int64_t)peerId;

- (bool)containsMessageId:(int32_t)messageId;
- (int64_t)positionForMessageId:(int32_t)messageId;
- (SSignal *)messagesFromPosition:(int64_t)minPosition toPosition:(int64_t)maxPosition;

@end
