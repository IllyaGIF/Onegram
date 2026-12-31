#import "MHPageView.h"
#import "MHSystemSupport.h"

@implementation MHPageView

@synthesize delegate = _delegate;

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self) {
        self.multipleTouchEnabled = YES;
        _touchIdentifiers = [[NSMutableDictionary alloc] init];
    }
    return self;
}

- (BOOL)canBecomeFirstResponder
{
    return YES;
}

- (void)moveLeft:(id)sender { [_delegate pageView:self selectionKey:@"ArrowLeft"]; }
- (void)moveRight:(id)sender { [_delegate pageView:self selectionKey:@"ArrowRight"]; }
- (void)moveUp:(id)sender { [_delegate pageView:self selectionKey:@"ArrowUp"]; }
- (void)moveDown:(id)sender { [_delegate pageView:self selectionKey:@"ArrowDown"]; }
- (void)moveLeftAndModifySelection:(id)sender { [_delegate pageView:self selectionKey:@"Shift+ArrowLeft"]; }
- (void)moveRightAndModifySelection:(id)sender { [_delegate pageView:self selectionKey:@"Shift+ArrowRight"]; }
- (void)moveUpAndModifySelection:(id)sender { [_delegate pageView:self selectionKey:@"Shift+ArrowUp"]; }
- (void)moveDownAndModifySelection:(id)sender { [_delegate pageView:self selectionKey:@"Shift+ArrowDown"]; }
- (void)moveToBeginningOfLine:(id)sender { [_delegate pageView:self selectionKey:@"Home"]; }
- (void)moveToEndOfLine:(id)sender { [_delegate pageView:self selectionKey:@"End"]; }
- (void)selectAll:(id)sender { [_delegate pageView:self selectionKey:@"Meta+a"]; }

- (BOOL)canPerformAction:(SEL)action withSender:(id)sender
{
    if (action == @selector(copy:))
        return _offeredText != nil;
    if ([sender isKindOfClass:[UIMenuController class]])
        return NO;
    return [super canPerformAction:action withSender:sender];
}

- (void)copy:(id)sender
{
    if (_offeredText)
        [UIPasteboard generalPasteboard].string = _offeredText;
}

- (void)offerCopyingText:(NSString*)text
{
    [_offeredText release];
    _offeredText = clipboardAvailable() ? [text copy] : nil;
    if (!_offeredText)
        return;
    if (![self isFirstResponder] && ![self becomeFirstResponder])
        return;
    UIMenuController* menu = [UIMenuController sharedMenuController];
    [menu setTargetRect:CGRectMake(_lastTouchPoint.x - 1, _lastTouchPoint.y - 20, 2, 40) inView:self];
    [menu setMenuVisible:YES animated:YES];
}

- (void)dealloc
{
    [_offeredText release];
    [_touchIdentifiers release];
    [super dealloc];
}

- (UIView*)screenView
{
    UIView* view = self;
    while (view.superview && ![view.superview isKindOfClass:[UIWindow class]])
        view = view.superview;
    return view;
}

- (void)deliverTouches:(NSSet*)touches phase:(MHPageTouchPhase)phase
{
    UIView* screen = [self screenView];
    MHPageTouch contacts[32];
    NSUInteger count = 0;
    for (UITouch* touch in touches) {
        NSValue* key = [NSValue valueWithPointer:touch];
        NSNumber* identifier = [_touchIdentifiers objectForKey:key];
        if (phase == MHPageTouchStart && !identifier) {
            if (_touchIdentifiers.count >= 32)
                continue;
            identifier = [NSNumber numberWithUnsignedInt:_nextTouchIdentifier];
            _nextTouchIdentifier = (_nextTouchIdentifier + 1) & 0x3fffffff;
            [_touchIdentifiers setObject:identifier forKey:key];
        }
        if (!identifier)
            continue;
        _lastTouchPoint = [touch locationInView:self];
        contacts[count++] = { [identifier unsignedIntValue], [touch locationInView:self], [touch locationInView:screen], touch.timestamp };
        if (phase == MHPageTouchEnd || phase == MHPageTouchCancel)
            [_touchIdentifiers removeObjectForKey:key];
    }
    if (count)
        [_delegate pageView:self touches:contacts count:count phase:phase];
}

- (void)touchesBegan:(NSSet*)touches withEvent:(UIEvent*)event
{
    if (![self isFirstResponder])
        [self becomeFirstResponder];
    [self deliverTouches:touches phase:MHPageTouchStart];
}

- (void)touchesMoved:(NSSet*)touches withEvent:(UIEvent*)event
{
    [self deliverTouches:touches phase:MHPageTouchMove];
}

- (void)touchesEnded:(NSSet*)touches withEvent:(UIEvent*)event
{
    [self deliverTouches:touches phase:MHPageTouchEnd];
}

- (void)touchesCancelled:(NSSet*)touches withEvent:(UIEvent*)event
{
    [self deliverTouches:touches phase:MHPageTouchCancel];
}

@end
