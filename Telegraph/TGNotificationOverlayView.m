#import "TGNotificationOverlayView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@interface TGNotificationOverlayView ()
{
    UIView *_dimmingView;
}

@end

@implementation TGNotificationOverlayView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self == nil)
        return nil;

    _dimmingView = [[UIView alloc] init];
    _dimmingView.userInteractionEnabled = false;
    _dimmingView.backgroundColor = UIColorRGBA(0x000000, 0.67f);
    _dimmingView.frame = self.bounds;
    _dimmingView.autoresizingMask = UIViewAutoresizingFlexibleHeight | UIViewAutoresizingFlexibleWidth;
    [self addSubview:_dimmingView];
    return self;
}

- (void)setIsTransparent:(bool)isTransparent
{
    _isTransparent = isTransparent;
    _dimmingView.hidden = isTransparent;
}

@end
