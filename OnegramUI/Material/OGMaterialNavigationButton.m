#import "OGMaterialNavigationButton.h"
#import <QuartzCore/QuartzCore.h>

const CGFloat OGMaterialNavigationButtonSide = 44.0f;

@implementation OGMaterialNavigationButton

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:CGRectMake(frame.origin.x, frame.origin.y, OGMaterialNavigationButtonSide, OGMaterialNavigationButtonSide)];
    if (self != nil)
    {
        self.adjustsImageWhenHighlighted = NO;
        self.exclusiveTouch = YES;
        self.imageView.layer.zPosition = 1.0f;
        _containerRadius = OGMaterialNavigationButtonSide * 0.5f;
    }
    return self;
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.7f : 1.0f;
}

@end
