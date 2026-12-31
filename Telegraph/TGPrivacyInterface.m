#import "TGPrivacyInterface.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAppDelegate.h"
#import "TGCustomAlertView.h"
#import "TGPremiumController.h"
#import "TGRootController.h"

@implementation TGPrivacyInterface

+ (UIImage *)lockIconWithColor:(UIColor *)color
{
    CGSize size = CGSizeMake(12.0f, 15.0f);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, 1.6f);
    CGContextBeginPath(context);
    CGContextMoveToPoint(context, 3.0f, 8.0f);
    CGContextAddLineToPoint(context, 3.0f, 4.0f);
    CGContextAddArc(context, 6.0f, 4.0f, 3.0f, (CGFloat)M_PI, 0.0f, 0);
    CGContextAddLineToPoint(context, 9.0f, 8.0f);
    CGContextStrokePath(context);
    CGContextFillRect(context, CGRectMake(1.0f, 7.0f, 10.0f, 7.5f));
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

+ (NSString *)plainText:(NSString *)text
{
    return [text stringByReplacingOccurrencesOfString:@"**" withString:@""];
}

+ (void)presentPremiumRequiredWithText:(NSString *)text
{
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Privacy.Messages.PremiumToast.Title") message:[self plainText:text] cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

+ (void)openPremiumInformation
{
    [TGAppDelegateInstance.rootController pushContentController:[[TGPremiumController alloc] init]];
}

+ (void)presentSaveError
{
    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

+ (void)presentNotice:(NSString *)text
{
    [TGCustomAlertView presentAlertWithTitle:nil message:[self plainText:text] cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

+ (void)confirmWithTitle:(NSString *)title text:(NSString *)text action:(NSString *)action destructive:(bool)destructive completion:(void (^)(void))completion
{
    [TGCustomAlertView presentAlertWithTitle:title message:text cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:action destructive:destructive completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed && completion != nil)
            completion();
    } disableKeyboardWorkaround:false];
}

@end
