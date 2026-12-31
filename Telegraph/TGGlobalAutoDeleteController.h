#import "TGCollectionMenuController.h"

@interface TGGlobalAutoDeleteController : TGCollectionMenuController

@property (nonatomic, copy) void (^periodChanged)(int32_t period);

- (instancetype)initWithPeriod:(int32_t)period;

+ (NSString *)summaryForPeriod:(int32_t)period;

@end
