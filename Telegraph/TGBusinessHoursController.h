#import "TGCollectionMenuController.h"

@class TGBusinessWorkHours;

@interface TGBusinessHoursController : TGCollectionMenuController

@property (nonatomic, copy) void (^workHoursChanged)(TGBusinessWorkHours *workHours);

- (instancetype)initWithWorkHours:(TGBusinessWorkHours *)workHours;

@end
