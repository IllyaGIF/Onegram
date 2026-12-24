#import <Foundation/Foundation.h>

@interface TGOnegramActivityLog : NSObject

+ (void)recordOnline:(bool)online lastSeen:(int32_t)lastSeen userId:(int64_t)userId;
+ (void)recordOutgoingReadInPeerId:(int64_t)peerId maxMessageId:(int32_t)maxMessageId;

+ (int32_t)lastOnlineDateForUserId:(int64_t)userId;
+ (int32_t)readDateForMessageId:(int32_t)messageId peerId:(int64_t)peerId;
+ (void)clear;

@end
