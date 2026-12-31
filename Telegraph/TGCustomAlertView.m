#import "TGCustomAlertView.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGHacks.h"
#import "TGPresentation.h"

@implementation TGCustomAlertView

+ (instancetype)presentAlertWithTitle:(NSString *)title message:(NSString *)message cancelButtonTitle:(NSString *)cancelButtonTitle okButtonTitle:(NSString *)okButtonTitle completionBlock:(void (^)(bool))completionBlock
{
    return [self presentAlertWithTitle:title message:message cancelButtonTitle:cancelButtonTitle okButtonTitle:okButtonTitle destructive:false completionBlock:completionBlock disableKeyboardWorkaround:true];
}

+ (instancetype)presentAlertWithTitle:(NSString *)title message:(NSString *)message cancelButtonTitle:(NSString *)cancelButtonTitle okButtonTitle:(NSString *)okButtonTitle completionBlock:(void (^)(bool))completionBlock disableKeyboardWorkaround:(bool)disableKeyboardWorkaround
{
    return [self presentAlertWithTitle:title message:message cancelButtonTitle:cancelButtonTitle okButtonTitle:okButtonTitle destructive:false completionBlock:completionBlock disableKeyboardWorkaround:disableKeyboardWorkaround];
}

+ (instancetype)presentAlertWithTitle:(NSString *)title message:(NSString *)message cancelButtonTitle:(NSString *)cancelButtonTitle okButtonTitle:(NSString *)okButtonTitle destructive:(bool)destructive completionBlock:(void (^)(bool))completionBlock disableKeyboardWorkaround:(bool)disableKeyboardWorkaround
{
    return [self presentAlertWithTitle:title anyMessage:message customView:nil cancelButtonTitle:cancelButtonTitle okButtonTitle:okButtonTitle destructive:destructive completionBlock:completionBlock disableKeyboardWorkaround:disableKeyboardWorkaround];
}

+ (instancetype)presentAlertWithTitle:(NSString *)title attributedMessage:(NSAttributedString *)attributedMessage cancelButtonTitle:(NSString *)cancelButtonTitle okButtonTitle:(NSString *)okButtonTitle completionBlock:(void (^)(bool))completionBlock disableKeyboardWorkaround:(bool)disableKeyboardWorkaround
{
    return [self presentAlertWithTitle:title anyMessage:attributedMessage customView:nil cancelButtonTitle:cancelButtonTitle okButtonTitle:okButtonTitle destructive:false completionBlock:completionBlock disableKeyboardWorkaround:disableKeyboardWorkaround];
}

+ (instancetype)presentAlertWithTitle:(NSString *)title customView:(UIView *)customView cancelButtonTitle:(NSString *)cancelButtonTitle okButtonTitle:(NSString *)okButtonTitle completionBlock:(void (^)(bool))completionBlock disableKeyboardWorkaround:(bool)disableKeyboardWorkaround
{
    return [self presentAlertWithTitle:title anyMessage:nil customView:customView cancelButtonTitle:cancelButtonTitle okButtonTitle:okButtonTitle destructive:false completionBlock:completionBlock disableKeyboardWorkaround:disableKeyboardWorkaround];
}

+ (instancetype)presentSecureTextInputAlertWithTitle:(NSString *)title message:(NSString *)message placeholder:(NSString *)placeholder text:(NSString *)text cancelButtonTitle:(NSString *)cancelButtonTitle okButtonTitle:(NSString *)okButtonTitle completionBlock:(void (^)(NSString *))completionBlock
{
    return [self presentTextInputAlertWithTitle:title message:message placeholder:placeholder text:text keyboardType:UIKeyboardTypeDefault secure:true cancelButtonTitle:cancelButtonTitle okButtonTitle:okButtonTitle completionBlock:completionBlock];
}

+ (instancetype)presentTextInputAlertWithTitle:(NSString *)title message:(NSString *)message placeholder:(NSString *)placeholder text:(NSString *)text keyboardType:(UIKeyboardType)keyboardType cancelButtonTitle:(NSString *)cancelButtonTitle okButtonTitle:(NSString *)okButtonTitle completionBlock:(void (^)(NSString *))completionBlock
{
    return [self presentTextInputAlertWithTitle:title message:message placeholder:placeholder text:text keyboardType:keyboardType secure:false cancelButtonTitle:cancelButtonTitle okButtonTitle:okButtonTitle completionBlock:completionBlock];
}

+ (instancetype)presentTextInputAlertWithTitle:(NSString *)title message:(NSString *)message placeholder:(NSString *)placeholder text:(NSString *)text keyboardType:(UIKeyboardType)keyboardType secure:(bool)secure cancelButtonTitle:(NSString *)cancelButtonTitle okButtonTitle:(NSString *)okButtonTitle completionBlock:(void (^)(NSString *))completionBlock
{
    UITextField *textField = [[UITextField alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 230.0f, 36.0f)];
    textField.borderStyle = UITextBorderStyleRoundedRect;
    textField.secureTextEntry = secure;
    textField.keyboardType = keyboardType;
    textField.placeholder = placeholder;
    textField.text = text;

    TGCustomAlertView *alertView = [self presentAlertWithTitle:title anyMessage:message customView:textField cancelButtonTitle:cancelButtonTitle okButtonTitle:okButtonTitle destructive:false completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed && completionBlock != nil)
            completionBlock(textField.text);
    } disableKeyboardWorkaround:true];
    alertView.followsKeyboard = true;
    [textField becomeFirstResponder];
    return alertView;
}

+ (instancetype)presentAlertWithTitle:(NSString *)title anyMessage:(id)message customView:(UIView *)customView cancelButtonTitle:(NSString *)cancelButtonTitle okButtonTitle:(NSString *)okButtonTitle destructive:(bool)destructive completionBlock:(void (^)(bool))completionBlock disableKeyboardWorkaround:(bool)disableKeyboardWorkaround
{
    NSString *finalTitle = title;
    NSString *finalMessage = message;
    if (finalTitle.length == 0 && finalMessage.length > 0 && ![TGPresentation materialStyle])
    {
        finalTitle = [message isKindOfClass:[NSString class]] ? message : [message text];
        finalMessage = nil;
    }
    
    if (!disableKeyboardWorkaround)
        [self dismissAllAlertViews];
    
    TGCustomAlertView *alertView = (TGCustomAlertView *)[self _presentAlert:[TGCustomAlertView class] withTitle:finalTitle message:finalMessage customView:customView cancelButtonTitle:cancelButtonTitle doneButtonTitle:okButtonTitle keepKeyboard:!disableKeyboardWorkaround completionBlock:completionBlock];
    if (destructive)
        [alertView.doneButton setTitleColor:TGPresentation.current.pallete.menuDestructiveColor forState:UIControlStateNormal];
    
    if (!disableKeyboardWorkaround)
    {
        dispatch_async(dispatch_get_main_queue(), ^
        {
            UIWindow *keyboardWindow = [TGHacks applicationKeyboardWindow];
            if (keyboardWindow != nil && [self isKeyboardVisibleInWindow:keyboardWindow])
                [alertView moveToKeyboardWindow:keyboardWindow];
        });
    }
    
    return alertView;
}

+ (bool)isKeyboardVisibleInWindow:(UIWindow *)keyboardWindow
{
    if (iosMajorVersion() < 8)
        return [TGHacks isKeyboardVisible];
    CGFloat keyboardPosition = [TGHacks applicationKeyboardView].frame.origin.y;
    return fabs(keyboardWindow.frame.size.height - keyboardPosition) > FLT_EPSILON;
}

+ (void)dismissAllAlertViews
{
    for (UIWindow *window in [[UIApplication sharedApplication] windows])
    {
        if ([window isKindOfClass:[TGOverlayControllerWindow class]])
        {
            if ([window.rootViewController isKindOfClass:[TGCallAlertViewController class]])
            {
                TGCallAlertViewController *controller = (TGCallAlertViewController *)window.rootViewController;
                [controller->_alertView dismiss:false fromDim:true animated:false];
            }
        }
    }
}

- (bool)cancelIsBold
{
    return true;
}

@end
