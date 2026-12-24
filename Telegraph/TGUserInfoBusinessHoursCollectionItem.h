#import "TGCollectionItem.h"

@class TGBusinessWorkHours;

@interface TGUserInfoBusinessHoursCollectionItem : TGCollectionItem

@property (nonatomic, strong, readonly) TGBusinessWorkHours *workHours;
@property (nonatomic, copy) void (^layoutChanged)(void);

- (instancetype)initWithWorkHours:(TGBusinessWorkHours *)workHours;

@end
