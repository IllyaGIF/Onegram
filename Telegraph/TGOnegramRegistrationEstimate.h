#import <Foundation/Foundation.h>

@interface TGOnegramRegistrationEstimate : NSObject

+ (NSString *)estimatedRegistrationTextForUserId:(int64_t)userId;
+ (void)loadRegistrationTextForUserId:(int64_t)userId completion:(void (^)(NSString *text))completion;

@end
