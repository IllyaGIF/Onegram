#import <Foundation/Foundation.h>

@class SSignal;
@class TGMessage;
@class TLMessage;
@class TLPeer;

extern NSString *const TGScheduledMessagesDidChangeNotification;

@interface TGScheduledMessages : NSObject

+ (bool)supportsPeerId:(int64_t)peerId;
+ (bool)peerIsReminderTarget:(int64_t)peerId;
+ (bool)peerSupportsSendingWhenOnline:(int64_t)peerId;

+ (NSArray *)messagesForPeerId:(int64_t)peerId;
+ (NSUInteger)countForPeerId:(int64_t)peerId;
+ (void)refreshPeerId:(int64_t)peerId force:(bool)force;

+ (void)applyNewScheduledMessage:(TLMessage *)messageDesc;
+ (void)applyDeletedMessageIds:(NSArray *)messageIds peer:(TLPeer *)peer;

+ (SSignal *)sendNowMessageIds:(NSArray *)messageIds peerId:(int64_t)peerId;
+ (SSignal *)deleteMessageIds:(NSArray *)messageIds peerId:(int64_t)peerId;
+ (SSignal *)rescheduleMessageIds:(NSArray *)messageIds peerId:(int64_t)peerId date:(int32_t)date;
+ (SSignal *)editMessage:(TGMessage *)message peerId:(int64_t)peerId text:(NSString *)text entities:(NSArray *)entities;

+ (SSignal *)remindAboutMessageIds:(NSArray *)messageIds fromPeerId:(int64_t)peerId date:(int32_t)date;
+ (void)presentReminderRequestForMessageIds:(NSArray *)messageIds fromPeerId:(int64_t)peerId date:(int32_t)date;

+ (void)reloadForAccountSwitch;

@end
