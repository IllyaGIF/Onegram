#import <Foundation/Foundation.h>

@interface TGOnegramGhostReceipts : NSObject

+ (bool)suppressContentReadOfMessageId:(int32_t)messageId peerId:(int64_t)peerId mention:(bool)mention expiringMedia:(bool)expiringMedia;
+ (bool)isSuppressedMessageId:(int32_t)messageId peerId:(int64_t)peerId;
+ (bool)isConsumedMessageId:(int32_t)messageId peerId:(int64_t)peerId;
+ (int32_t)suppressedMentionCountForPeerId:(int64_t)peerId;
+ (NSUInteger)pendingReceiptCount;
+ (void)sendSuppressedReceiptsIfAllowed;

@end
