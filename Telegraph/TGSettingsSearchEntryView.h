#import <UIKit/UIKit.h>

@class TGPresentation;

@interface TGSettingsSearchEntryView : UIControl

+ (CGFloat)height;

@property (nonatomic, strong) TGPresentation *presentation;
@property (nonatomic) UIEdgeInsets safeAreaInset;

@end
