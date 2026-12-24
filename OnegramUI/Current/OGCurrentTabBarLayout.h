#import <UIKit/UIKit.h>

FOUNDATION_EXPORT const CGFloat OGCurrentTabBarInnerInset;
FOUNDATION_EXPORT const CGFloat OGCurrentTabBarItemLength;
FOUNDATION_EXPORT const CGFloat OGCurrentTabBarCompactItemThickness;
FOUNDATION_EXPORT const CGFloat OGCurrentTabBarCompactBarThickness;
FOUNDATION_EXPORT const CGFloat OGCurrentTabBarSystemBarThickness;
FOUNDATION_EXPORT const CGFloat OGCurrentTabBarSystemItemThickness;

FOUNDATION_EXPORT CGSize OGCurrentTabBarItemsLayout(BOOL compact, NSArray *unboundItemWidths, CGFloat availableLength, NSMutableArray *itemFrames);
FOUNDATION_EXPORT CGSize OGCurrentTabBarSystemItemsLayout(NSArray *fittedItemWidths, CGFloat availableLength, BOOL hasAccessory, CGFloat scale, NSMutableArray *itemFrames);
FOUNDATION_EXPORT CGRect OGCurrentTabBarLensSelectionFrame(CGSize barSize, BOOL hasSelectedItem, CGRect selectedItemFrame, BOOL dragging, CGFloat dragOrigin, CGFloat dragItemLength);
FOUNDATION_EXPORT NSInteger OGCurrentTabBarItemIndexAtPoint(CGPoint point, NSArray *itemFrames);
FOUNDATION_EXPORT CGFloat OGCurrentTabBarFloatingBottomInset(CGFloat bottomInset);
