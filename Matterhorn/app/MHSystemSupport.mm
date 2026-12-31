#import "MHSystemSupport.h"

#import <QuartzCore/QuartzCore.h>

#if __IPHONE_OS_VERSION_MIN_REQUIRED < 30000
@interface UITextField (MHMarkedText)
- (BOOL)hasMarkedText;
@end
#endif

BOOL layersRoundCorners()
{
    static const BOOL supported = [CALayer instancesRespondToSelector:@selector(setCornerRadius:)];
    return supported;
}

BOOL layersHaveMasks()
{
    static const BOOL supported = [CALayer instancesRespondToSelector:@selector(setMask:)];
    return supported;
}

BOOL clipboardAvailable()
{
    return [UIPasteboard class] != Nil;
}

BOOL composesText(UIView* field)
{
    if ([field respondsToSelector:@selector(markedTextRange)])
        return static_cast<UIView<UITextInput>*>(field).markedTextRange != nil;
#if __IPHONE_OS_VERSION_MIN_REQUIRED < 30000
    if ([field respondsToSelector:@selector(hasMarkedText)])
        return [static_cast<UITextField*>(field) hasMarkedText];
#endif
    return NO;
}

void roundCorners(CALayer* layer, CGFloat radius)
{
    if (layersRoundCorners())
        layer.cornerRadius = radius;
}

void outlineLayer(CALayer* layer, CGFloat width, UIColor* color)
{
    if (![layer respondsToSelector:@selector(setBorderWidth:)])
        return;
    layer.borderColor = color.CGColor;
    layer.borderWidth = width;
}

CGRect keyboardFrame(NSNotification* notification)
{
    NSDictionary* details = [notification userInfo];
#if __IPHONE_OS_VERSION_MIN_REQUIRED < 30200
    if (&UIKeyboardFrameEndUserInfoKey == NULL) {
        const CGRect bounds = [[details objectForKey:UIKeyboardBoundsUserInfoKey] CGRectValue];
        const CGPoint center = [[details objectForKey:UIKeyboardCenterEndUserInfoKey] CGPointValue];
        return CGRectMake(center.x - bounds.size.width / 2, center.y - bounds.size.height / 2, bounds.size.width, bounds.size.height);
    }
#endif
    return [[details objectForKey:UIKeyboardFrameEndUserInfoKey] CGRectValue];
}
