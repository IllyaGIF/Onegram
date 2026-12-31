#import "OGMaterialFloatingButton.h"

#import <QuartzCore/QuartzCore.h>

#import "../../OnegramPlatform/OGPlatformGraphics.h"
#import "OGMaterialGlyphs.h"
#import "OGMaterialRipple.h"

const CGFloat OGMaterialFloatingButtonSide = 56.0f;
const CGFloat OGMaterialFloatingButtonMargin = 16.0f;

static const CGFloat OGMaterialFloatingButtonCornerRadius = 16.0f;
static const CGFloat OGMaterialFloatingButtonCollapsedScale = 0.4f;
static const NSTimeInterval OGMaterialFloatingButtonAnimationDuration = 0.2;

@implementation OGMaterialFloatingButton

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:CGRectMake(frame.origin.x, frame.origin.y, OGMaterialFloatingButtonSide, OGMaterialFloatingButtonSide)];
    if (self != nil)
    {
        self.adjustsImageWhenHighlighted = NO;
        self.exclusiveTouch = YES;
        self.layer.cornerRadius = OGMaterialFloatingButtonCornerRadius;
        OGMaterialRippleView *rippleView = [OGMaterialRippleView attachToControl:self];
        rippleView.layer.cornerRadius = OGMaterialFloatingButtonCornerRadius;
        rippleView.rippleColor = [UIColor colorWithWhite:1.0f alpha:0.2f];
        OGPlatformApplyRoundedViewShadow(self, [UIColor blackColor], 0.3f, 4.0f, CGSizeMake(0.0f, 2.0f), OGMaterialFloatingButtonCornerRadius);
    }
    return self;
}

- (void)setContainerColor:(UIColor *)containerColor contentColor:(UIColor *)contentColor
{
    self.backgroundColor = containerColor;
    [self setImage:OGMaterialEditImage(contentColor) forState:UIControlStateNormal];
}

- (void)setCollapsed:(BOOL)collapsed animated:(BOOL)animated
{
    if (_collapsed == collapsed)
        return;
    _collapsed = collapsed;
    self.userInteractionEnabled = !collapsed;
    if (animated)
    {
        [UIView beginAnimations:nil context:NULL];
        [UIView setAnimationDuration:OGMaterialFloatingButtonAnimationDuration];
        [UIView setAnimationBeginsFromCurrentState:YES];
    }
    self.alpha = collapsed ? 0.0f : 1.0f;
    self.transform = collapsed ? CGAffineTransformMakeScale(OGMaterialFloatingButtonCollapsedScale, OGMaterialFloatingButtonCollapsedScale) : CGAffineTransformIdentity;
    if (animated)
        [UIView commitAnimations];
}

@end
