#import <Foundation/Foundation.h>

@class TGRichMessage;

@interface TGRichMessageInput : NSObject

+ (bool)canSendRichMessage:(TGRichMessage *)richMessage;
+ (NSData *)serializedInputForRichMessage:(TGRichMessage *)richMessage;

@end
