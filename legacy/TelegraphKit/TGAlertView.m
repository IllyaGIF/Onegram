#import "TGAlertView.h"
#import "../../OnegramPlatform/OGPlatformInterfaceScale.h"

#import "TGAppDelegate.h"
#import "TGCustomAlertView.h"
#import "TGPresentation.h"

@interface TGAlertView () <UIAlertViewDelegate>

@property (nonatomic, copy) void (^completionBlock)(bool okButtonPressed);

@end

@implementation TGAlertView

- (id)initWithTitle:(NSString *)title message:(NSString *)message cancelButtonTitle:(NSString *)cancelButtonTitle okButtonTitle:(NSString *)okButtonTitle completionBlock:(void (^)(bool okButtonPressed))completionBlock
{
    return [self initWithTitle:title message:(title == nil && iosMajorVersion() < 9 && iosMajorVersion() >= 8 && iosMinorVersion() < 1) ? [@"\n" stringByAppendingString:message] : message cancelButtonTitle:cancelButtonTitle otherButtonTitles:okButtonTitle == nil ? nil : @[okButtonTitle] completionBlock:completionBlock];
}

- (id)initWithTitle:(NSString *)title message:(NSString *)message cancelButtonTitle:(NSString *)cancelButtonTitle otherButtonTitles:(NSArray *)otherButtonTitles completionBlock:(void (^)(bool okButtonPressed))completionBlock
{
    self = [super initWithTitle:title message:(title == nil && iosMajorVersion() < 9 && iosMajorVersion() >= 8 && iosMinorVersion() < 1) ? [@"\n" stringByAppendingString:message] : message delegate:self cancelButtonTitle:cancelButtonTitle otherButtonTitles:nil];
    if (self != nil)
    {
        for (NSString *otherButtonTitle in otherButtonTitles)
            [self addButtonWithTitle:otherButtonTitle];
        
        _completionBlock = completionBlock;
    }
    return self;
}

- (id)initWithTitle:(NSString *)title message:(NSString *)message delegate:(id)delegate cancelButtonTitle:(NSString *)cancelButtonTitle otherButtonTitles:(NSString *)otherButtonTitles, ...
{
    return [super initWithTitle:title message:(title == nil && iosMajorVersion() < 9 && iosMajorVersion() >= 8 && iosMinorVersion() < 1) ? [@"\n" stringByAppendingString:message] : message delegate:delegate cancelButtonTitle:cancelButtonTitle otherButtonTitles:otherButtonTitles, nil];
}

- (void)show
{
    NSInteger buttonCount = self.numberOfButtons;
    bool plainStyle = ![self respondsToSelector:NSSelectorFromString(@"alertViewStyle")] || [[self valueForKey:@"alertViewStyle"] integerValue] == 0;
    if (![TGPresentation materialStyle] || buttonCount < 1 || buttonCount > 2 || !plainStyle)
    {
        [super show];
        return;
    }

    NSInteger cancelIndex = self.cancelButtonIndex >= 0 && self.cancelButtonIndex < buttonCount ? self.cancelButtonIndex : (buttonCount == 1 ? 0 : -1);
    NSInteger otherIndex = -1;
    for (NSInteger index = 0; index < buttonCount; index++)
    {
        if (index != cancelIndex)
        {
            otherIndex = index;
            break;
        }
    }
    if (cancelIndex < 0)
    {
        cancelIndex = otherIndex;
        otherIndex = -1;
    }

    NSString *cancelTitle = [self buttonTitleAtIndex:cancelIndex];
    NSString *otherTitle = otherIndex >= 0 ? [self buttonTitleAtIndex:otherIndex] : nil;
    [TGCustomAlertView presentAlertWithTitle:self.title message:self.message cancelButtonTitle:cancelTitle okButtonTitle:otherTitle completionBlock:^(bool okButtonPressed)
    {
        NSInteger buttonIndex = okButtonPressed && otherIndex >= 0 ? otherIndex : cancelIndex;
        id<UIAlertViewDelegate> delegate = self.delegate;
        if ([delegate respondsToSelector:@selector(alertView:clickedButtonAtIndex:)])
            [delegate alertView:self clickedButtonAtIndex:buttonIndex];
        if ([delegate respondsToSelector:@selector(alertView:willDismissWithButtonIndex:)])
            [delegate alertView:self willDismissWithButtonIndex:buttonIndex];
        if ([delegate respondsToSelector:@selector(alertView:didDismissWithButtonIndex:)])
            [delegate alertView:self didDismissWithButtonIndex:buttonIndex];
    }];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex
{
    if (_completionBlock != nil)
        _completionBlock(buttonIndex != alertView.cancelButtonIndex);
}

+ (void)presentAlertWithTitle:(NSString *)title message:(NSString *)message cancelButtonTitle:(NSString *)cancelButtonTitle okButtonTitle:(NSString *)okButtonTitle completionBlock:(void (^)(bool okButtonPressed))completionBlock {
    [self presentAlertWithTitle:title message:message cancelButtonTitle:cancelButtonTitle okButtonTitle:okButtonTitle completionBlock:completionBlock disableKeyboardWorkaround:false];
}

+ (void)presentAlertWithTitle:(NSString *)title message:(NSString *)message cancelButtonTitle:(NSString *)cancelButtonTitle okButtonTitle:(NSString *)okButtonTitle completionBlock:(void (^)(bool okButtonPressed))completionBlock disableKeyboardWorkaround:(bool)disableKeyboardWorkaround {
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 80000
    if ([TGPresentation materialStyle]) {
        [TGCustomAlertView presentAlertWithTitle:title message:message cancelButtonTitle:cancelButtonTitle okButtonTitle:okButtonTitle completionBlock:completionBlock];
        return;
    }
    if (iosMajorVersion() >= 8 && !disableKeyboardWorkaround) {
        UIAlertController *alertController = [UIAlertController alertControllerWithTitle:title.length == 0 ? nil : title message:message preferredStyle:UIAlertControllerStyleAlert];
        
        if (title != nil && message.length != 0) {
            NSMutableParagraphStyle *paragraphStyle = [[NSMutableParagraphStyle alloc] init];
            paragraphStyle.alignment = NSTextAlignmentNatural;
            paragraphStyle.lineSpacing = 2.0f;
            NSAttributedString *attributedString = [[NSAttributedString alloc] initWithString:message attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:OGInterfaceFontSize(14.0)], NSParagraphStyleAttributeName: paragraphStyle}];
            [alertController setValue:attributedString forKey:@"attributedMessage"];
        }
        
        UIAlertAction *(^actionWithResult)(NSString *, UIAlertActionStyle, bool) = ^UIAlertAction *(NSString *actionTitle, UIAlertActionStyle style, bool result) {
            return [UIAlertAction actionWithTitle:actionTitle style:style handler:^(__unused UIAlertAction *action) {
                if (completionBlock) {
                    completionBlock(result);
                }
            }];
        };
        
        if (okButtonTitle != nil) {
            [alertController addAction:actionWithResult(okButtonTitle, UIAlertActionStyleDefault, true)];
        }
        
        if (cancelButtonTitle != nil) {
            [alertController addAction:actionWithResult(cancelButtonTitle, UIAlertActionStyleCancel, false)];
        }
        
        UIWindow *targetWindow = TGAppDelegateInstance.window;
        if (!disableKeyboardWorkaround) {
            for (UIWindow *window in [UIApplication sharedApplication].windows.reverseObjectEnumerator) {
                if (window.rootViewController != nil && ([NSStringFromClass([window class]) hasPrefix:@"UITextEffec"] || [NSStringFromClass([window class]) hasPrefix:@"UIRemoteKe"])) {
                    targetWindow = window;
                    break;
                }
            }
        }
        UIViewController *controller = targetWindow.rootViewController;
        if (controller.view.window == nil && controller.presentedViewController != nil && !disableKeyboardWorkaround) {
            controller = controller.presentedViewController;
        }
        [controller presentViewController:alertController animated:true completion:nil];
    } else
#endif
    {
        [[[TGAlertView alloc] initWithTitle:title message:message cancelButtonTitle:cancelButtonTitle okButtonTitle:okButtonTitle completionBlock:completionBlock] show];
    }
}

@end
