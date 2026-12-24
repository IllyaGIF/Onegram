#import <Foundation/Foundation.h>
#import "../submodules/LegacyComponents/LegacyComponents/PSCoding.h"

@class TGMessage;

extern NSString *const TGMessageSendOptionsPendingDidChangeNotification;
extern NSString *const TGMessageSendOptionsContentPropertyKey;
extern const int32_t TGMessageSendOptionsWhenOnlineDate;

@interface TGMessageSendOptions : NSObject <PSCoding>

@property (nonatomic, readonly) bool silent;
@property (nonatomic, readonly) int32_t scheduleDate;

- (instancetype)initWithSilent:(bool)silent scheduleDate:(int32_t)scheduleDate;

- (bool)isScheduled;
- (bool)sendsWhenOnline;

+ (TGMessageSendOptions *)optionsForMessage:(TGMessage *)message;

+ (TGMessageSendOptions *)pendingOptionsForPeerId:(int64_t)peerId;
+ (void)setPendingOptions:(TGMessageSendOptions *)options forPeerId:(int64_t)peerId;
+ (TGMessageSendOptions *)takePendingOptionsForPeerId:(int64_t)peerId;
+ (void)reloadForAccountSwitch;

@end
