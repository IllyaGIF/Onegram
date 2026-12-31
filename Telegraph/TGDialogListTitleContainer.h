#import <UIKit/UIKit.h>

#import "TGMaterialNavigationBarDecorator.h"

@interface TGDialogListTitleContainer : UIView <TGMaterialNavigationTitleLayout>

@property (nonatomic, copy) void (^materialLayoutChanged)(CGFloat leading, CGFloat trailing);
@property (nonatomic, copy) void (^tappped)();
@property (nonatomic) CGRect materialArea;

@end
