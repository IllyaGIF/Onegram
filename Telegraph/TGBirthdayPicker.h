#import <Foundation/Foundation.h>

@interface TGBirthdayPicker : NSObject

+ (void)presentWithCompletion:(void (^)(int32_t day, int32_t month, int32_t year))completion;
+ (void)presentWithDay:(int32_t)day month:(int32_t)month year:(int32_t)year completion:(void (^)(int32_t day, int32_t month, int32_t year))completion;

@end
