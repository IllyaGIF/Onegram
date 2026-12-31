#import "TGCollectionMenuController.h"

@interface TGBusinessTimezoneController : TGCollectionMenuController

@property (nonatomic, copy) void (^timezoneSelected)(NSString *timezoneId);

- (instancetype)initWithTimezoneId:(NSString *)timezoneId;

@end
