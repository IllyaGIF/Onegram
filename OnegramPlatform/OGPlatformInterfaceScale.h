#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

FOUNDATION_EXPORT CGFloat OGInterfaceScale(void);
FOUNDATION_EXPORT NSInteger OGInterfaceScalePercent(void);
FOUNDATION_EXPORT NSInteger OGInterfaceScaleStoredPercent(void);
FOUNDATION_EXPORT void OGInterfaceScaleSetStoredPercent(NSInteger percent);
FOUNDATION_EXPORT NSInteger OGInterfaceScaleMinimumPercent(void);
FOUNDATION_EXPORT NSInteger OGInterfaceScaleMaximumPercent(void);
FOUNDATION_EXPORT CGFloat OGInterfaceMetric(CGFloat points);
FOUNDATION_EXPORT CGFloat OGInterfaceFontSize(CGFloat size);
FOUNDATION_EXPORT CGSize OGInterfaceScaledSize(CGSize size);
FOUNDATION_EXPORT UIEdgeInsets OGInterfaceScaledInsets(UIEdgeInsets insets);
