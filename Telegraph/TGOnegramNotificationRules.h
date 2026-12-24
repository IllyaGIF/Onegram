#import <Foundation/Foundation.h>

@interface TGOnegramNotificationRules : NSObject

+ (bool)mentionBypassesMuteInPeerId:(int64_t)peerId;
+ (bool)suppressesPinnedInPeerId:(int64_t)peerId;
+ (bool)mentionBypassesMuteInPeerId:(int64_t)peerId userId:(int64_t)userId;
+ (bool)suppressesPinnedInPeerId:(int64_t)peerId userId:(int64_t)userId;

@end
