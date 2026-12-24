#import <Foundation/Foundation.h>

@interface TGOnegramFactCheckLoader : NSObject

+ (bool)messageNeedsFactCheck:(id)message;
+ (void)loadFactChecksForMessages:(NSArray *)messages peerId:(int64_t)peerId;

@end
