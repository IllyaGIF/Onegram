#import <Foundation/Foundation.h>

@interface TGOnegramPushFilter : NSObject

+ (bool)suppressesPushForPeerId:(int64_t)peerId messageId:(int32_t)messageId payload:(NSDictionary *)payload;
+ (void)removeFilteredDeliveredNotifications;

@end
