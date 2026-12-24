#import "TGOverlayController.h"

#import "TGOverlayControllerWindow.h"
#import "TGHacks.h"

@interface TGOverlayController ()

@end

@implementation TGOverlayController

- (id)init
{
    self = [super init];
    if (self != nil)
    {
    }
    return self;
}

- (void)dismiss
{
    TGOverlayControllerWindow *overlayWindow = _overlayWindow;
    [overlayWindow dismiss];
    
    if (_customDismissBlock) {
        _customDismissBlock();
    }
}

- (BOOL)prefersStatusBarHidden
{
    return [TGHacks isControllerBasedStatusBarHidden] || [super prefersStatusBarHidden];
}

- (void)viewWillLayoutSubviews
{
    if (iosMajorVersion() >= 5)
        [super viewWillLayoutSubviews];
}

@end
