#import <UIKit/UIKit.h>

@class TGModernButton;
@class TGPresentationPallete;

typedef enum {
    TGInterfacePreviewFocusScreen = 0,
    TGInterfacePreviewFocusTop,
    TGInterfacePreviewFocusCenter,
    TGInterfacePreviewFocusBottom
} TGInterfacePreviewFocus;

FOUNDATION_EXPORT const CGFloat TGInterfacePreviewHeaderHeight;
FOUNDATION_EXPORT const CGFloat TGInterfacePreviewButtonHeight;
FOUNDATION_EXPORT const CGFloat TGInterfacePreviewContentMaximumWidth;

FOUNDATION_EXPORT UIColor *TGInterfacePreviewBlend(UIColor *base, UIColor *overlay, CGFloat amount);
FOUNDATION_EXPORT UIColor *TGInterfacePreviewContrastColor(UIColor *color);
FOUNDATION_EXPORT UIImage *TGInterfacePreviewGlyph(bool checked, CGFloat side, UIColor *color);
FOUNDATION_EXPORT UILabel *TGInterfacePreviewLabel(UIFont *font);

@interface TGInterfacePreviewController : UIViewController
{
    UIView *_panelView;
    TGModernButton *_leadingButton;
    TGModernButton *_trailingButton;
    UILabel *_titleLabel;
    UIButton *_nextButton;
    bool _presented;
    bool _finished;
}

- (instancetype)initWithPreviewWindow:(UIWindow *)previewWindow completion:(dispatch_block_t)completion;
- (void)restorePreviewWindow;
- (void)dismissPreview;
- (void)completePreview;
- (void)continuePreviewFromController:(TGInterfacePreviewController *)controller;

- (TGPresentationPallete *)pallete;
- (UIColor *)panelColor;
- (TGInterfacePreviewFocus)previewFocus;
- (CGFloat)layoutPanelContentsForWidth:(CGFloat)width;

- (void)applyColors;
- (void)reloadProgressWithStepCount:(NSUInteger)stepCount stepIndex:(NSUInteger)stepIndex;
- (void)addSwipeWithDirection:(UISwipeGestureRecognizerDirection)direction action:(SEL)action;
- (void)updateLayoutAnimated;

- (bool)compactLayout;
- (bool)sideBySideLayout;
- (UIEdgeInsets)screenInsets;

@end
