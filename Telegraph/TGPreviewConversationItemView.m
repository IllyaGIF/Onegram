#import "TGPreviewConversationItemView.h"
#import <QuartzCore/QuartzCore.h>
#import "TGPresentation.h"

static const CGFloat TGPreviewConversationMaterialCornerRadius = 20.0f;

@interface TGPreviewConversationItemView ()
{
    UIViewController *_controller;
}
@end

@implementation TGPreviewConversationItemView

- (instancetype)initWithConversationController:(UIViewController *)controller
{
    self = [self init];
    if (self != nil)
    {
        _controller = controller;
        _controller.view.userInteractionEnabled = false;
        [self addSubview:_controller.view];
        if ([TGPresentation materialStyle])
        {
            self.clipsToBounds = true;
            self.layer.cornerRadius = TGPreviewConversationMaterialCornerRadius;
        }
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(viewTapped:)]];
    }
    return self;
}

- (void)viewTapped:(UITapGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateRecognized && self.pressed != nil)
        self.pressed();
}

- (CGFloat)preferredHeightForWidth:(CGFloat)__unused width screenHeight:(CGFloat)screenHeight
{
    return screenHeight - 120;
}

- (void)layoutSubviews
{
    _controller.view.frame = self.bounds;
}

@end
