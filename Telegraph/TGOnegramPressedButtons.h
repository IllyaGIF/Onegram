#import <Foundation/Foundation.h>

extern NSString *const TGOnegramPressedButtonsDidChangeNotification;

@interface TGOnegramPressedButtons : NSObject

+ (bool)isButtonPressedAtIndex:(NSInteger)index text:(NSString *)text messageId:(int32_t)messageId peerId:(int64_t)peerId;
+ (void)markButtonPressedAtIndex:(NSInteger)index text:(NSString *)text messageId:(int32_t)messageId peerId:(int64_t)peerId;
+ (void)clearAll;

@end
