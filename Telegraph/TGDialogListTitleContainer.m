#import "TGDialogListTitleContainer.h"
#import "../OnegramPlatform/OGPlatformUIKit.h"

@implementation TGDialogListTitleContainer

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapGesture:)]];   
    }
    return self;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)__unused event
{
    CGRect area = CGRectInset(self.bounds, -70.0f, -44.0f);
    if (_materialArea.size.width > 0.0f)
        area = _materialArea;
    if (CGRectContainsPoint(area, point))
        return self;
    return nil;
}

- (void)layoutMaterialTitleWithLeading:(CGFloat)leading trailing:(CGFloat)trailing
{
    if (_materialLayoutChanged != nil)
        _materialLayoutChanged(leading, trailing);
}

- (CGSize)intrinsicContentSize
{
    return CGSizeMake(1, 1);
}

- (bool)translatesAutoresizingMaskIntoConstraints
{
    if (iosMajorVersion() >= 11)
        return false;
    
    return OGPlatformSuperclassViewTranslatesAutoresizingMaskIntoConstraints(self, [TGDialogListTitleContainer class]);
}

- (void)tapGesture:(UITapGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateEnded)
    {
        if (_tappped)
            _tappped();
    }
}

@end
