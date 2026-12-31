#import "TGNoticeToast.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAppDelegate.h"

static const NSTimeInterval TGNoticeToastDuration = 4.0;
static const CGFloat TGNoticeToastMaximumWidth = 400.0f;
static const CGFloat TGNoticeToastBottomInset = 60.0f;
static const CGFloat TGNoticeToastSideInset = 14.0f;
static const CGFloat TGNoticeToastVerticalInset = 12.0f;
static const CGFloat TGNoticeToastIconSide = 22.0f;
static const NSInteger TGNoticeToastViewTag = 0x4e54;

@implementation TGNoticeToast

+ (void)presentText:(NSString *)text controller:(UIViewController *)controller
{
    [self presentTitle:nil text:text icon:nil controller:controller];
}

+ (UIView *)containerForController:(UIViewController *)controller bottomInset:(CGFloat *)bottomInset
{
    UIViewController *target = controller;
    if (target == nil || ![target isViewLoaded] || target.view.window == nil)
    {
        target = TGAppDelegateInstance.rootController;
        while (target.presentedViewController != nil)
            target = target.presentedViewController;
    }
    *bottomInset = TGNoticeToastBottomInset;
    if ([target isKindOfClass:[TGViewController class]])
        *bottomInset += ((TGViewController *)target).controllerSafeAreaInset.bottom;
    return target.view;
}

+ (UILabel *)labelWithText:(NSString *)text font:(UIFont *)font
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.textColor = [UIColor whiteColor];
    label.font = font;
    label.numberOfLines = 0;
    label.lineBreakMode = NSLineBreakByWordWrapping;
    label.text = text;
    return label;
}

+ (void)presentTitle:(NSString *)title text:(NSString *)text icon:(UIImage *)icon controller:(UIViewController *)controller
{
    CGFloat bottomInset = 0.0f;
    UIView *container = [self containerForController:controller bottomInset:&bottomInset];
    if (container == nil || (title.length == 0 && text.length == 0))
        return;
    [[container viewWithTag:TGNoticeToastViewTag] removeFromSuperview];

    CGFloat width = MIN(container.bounds.size.width - 16.0f, TGNoticeToastMaximumWidth);
    CGFloat textX = icon != nil ? TGNoticeToastSideInset * 2.0f + TGNoticeToastIconSide : TGNoticeToastSideInset;
    CGFloat textWidth = width - textX - TGNoticeToastSideInset;

    UIView *toastView = [[UIView alloc] init];
    toastView.tag = TGNoticeToastViewTag;
    toastView.backgroundColor = UIColorRGBA(0x1c1c1e, 0.94f);
    toastView.layer.cornerRadius = 14.0f;
    toastView.userInteractionEnabled = false;
    toastView.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;

    CGFloat y = TGNoticeToastVerticalInset;
    if (title.length != 0)
    {
        UILabel *titleLabel = [self labelWithText:title font:TGSemiboldSystemFontOfSize(14.0f)];
        CGFloat height = CGCeil([titleLabel sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].height);
        titleLabel.frame = CGRectMake(textX, y, textWidth, height);
        [toastView addSubview:titleLabel];
        y += height + (text.length != 0 ? 2.0f : 0.0f);
    }
    if (text.length != 0)
    {
        UILabel *textLabel = [self labelWithText:text font:TGSystemFontOfSize(14.0f)];
        CGFloat height = CGCeil([textLabel sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].height);
        textLabel.frame = CGRectMake(textX, y, textWidth, height);
        [toastView addSubview:textLabel];
        y += height;
    }
    CGFloat height = MAX(y + TGNoticeToastVerticalInset, 46.0f);
    if (icon != nil)
    {
        UIImageView *iconView = [[UIImageView alloc] initWithImage:icon];
        iconView.contentMode = UIViewContentModeScaleAspectFit;
        iconView.frame = CGRectMake(TGNoticeToastSideInset, CGFloor((height - TGNoticeToastIconSide) / 2.0f), TGNoticeToastIconSide, TGNoticeToastIconSide);
        [toastView addSubview:iconView];
    }
    toastView.frame = CGRectMake(CGFloor((container.bounds.size.width - width) / 2.0f), container.bounds.size.height - bottomInset - height, width, height);
    toastView.alpha = 0.0f;
    [container addSubview:toastView];

    [UIView animateWithDuration:0.2 animations:^
    {
        toastView.alpha = 1.0f;
    }];
    TGDispatchAfter(TGNoticeToastDuration, dispatch_get_main_queue(), ^
    {
        [UIView animateWithDuration:0.2 animations:^
        {
            toastView.alpha = 0.0f;
        } completion:^(__unused BOOL finished)
        {
            [toastView removeFromSuperview];
        }];
    });
}

@end
