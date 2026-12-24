#import "TGStarsPaymentPresenter.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGAppDelegate.h"
#import "TGCustomAlertView.h"
#import "TGPaidMessagesSignals.h"
#import "TGPaymentCheckoutController.h"
#import "TGStarsPaymentSignals.h"
#import "TGTelegramNetworking.h"
#import "TGWalletUI.h"

static const NSTimeInterval TGStarsPaymentToastDuration = 4.0;
static const CGFloat TGStarsPaymentToastBottomInset = 60.0f;

@implementation TGStarsPaymentPresenter

+ (UIViewController *)topController
{
    UIViewController *controller = TGAppDelegateInstance.rootController;
    while (controller.presentedViewController != nil)
        controller = controller.presentedViewController;
    return controller;
}

+ (void)presentErrorMessage:(NSString *)message
{
    [TGCustomAlertView presentAlertWithTitle:nil message:message cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

+ (void)presentFormError:(id)error
{
    NSString *errorType = error != nil ? [[TGTelegramNetworking instance] extractNetworkErrorType:error] : nil;
    NSString *key = @"OnegramStars.ErrorInvoiceLoad";
    if ([errorType isEqualToString:@"INVOICE_ALREADY_PAID"])
        key = @"Checkout.ErrorInvoiceAlreadyPaid";
    else if ([errorType isEqualToString:@"SUBSCRIPTION_ALREADY_ACTIVE"])
        key = @"OnegramStars.ErrorSubscriptionActive";
    else if ([errorType isEqualToString:@"SLUG_INVALID"] || [errorType isEqualToString:@"MESSAGE_ID_INVALID"])
        key = @"OnegramStars.ErrorInvoiceNotFound";
    [self presentErrorMessage:TGLocalized(key)];
}

+ (void)presentToastForForm:(TGStarsPaymentForm *)form controller:(UIViewController *)controller
{
    UIViewController *target = controller ?: [self topController];
    UIView *container = target.view;
    CGFloat bottomInset = TGStarsPaymentToastBottomInset;
    if ([target isKindOfClass:[TGViewController class]])
        bottomInset += ((TGViewController *)target).controllerSafeAreaInset.bottom;

    CGFloat width = MIN(container.bounds.size.width - 16.0f, 400.0f);
    UIView *toastView = [[UIView alloc] init];
    toastView.backgroundColor = UIColorRGBA(0x1c1c1e, 0.94f);
    toastView.layer.cornerRadius = 14.0f;
    toastView.userInteractionEnabled = false;
    toastView.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;

    UIImageView *starView = [[UIImageView alloc] initWithImage:TGImageNamed(@"PaidMessageStar")];
    [toastView addSubview:starView];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.backgroundColor = [UIColor clearColor];
    titleLabel.textColor = [UIColor whiteColor];
    titleLabel.font = TGSemiboldSystemFontOfSize(14.0f);
    titleLabel.text = TGLocalized(@"OnegramStars.SuccessTitle");
    [toastView addSubview:titleLabel];

    UILabel *textLabel = [[UILabel alloc] init];
    textLabel.backgroundColor = [UIColor clearColor];
    textLabel.textColor = [UIColor whiteColor];
    textLabel.font = TGSystemFontOfSize(14.0f);
    textLabel.numberOfLines = 0;
    textLabel.lineBreakMode = NSLineBreakByWordWrapping;
    textLabel.text = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramStars.SuccessText"), form.title, TGWalletPeerDisplayName(form.botId) ?: @"", [TGPaidMessagesSignals starsCountString:form.stars]];
    [toastView addSubview:textLabel];

    CGFloat textX = 50.0f;
    CGFloat textWidth = width - textX - 12.0f;
    CGFloat titleHeight = CGCeil([titleLabel sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].height);
    CGFloat textHeight = CGCeil([textLabel sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].height);
    CGFloat height = 10.0f + titleHeight + 2.0f + textHeight + 10.0f;
    starView.frame = CGRectMake(14.0f, CGFloor((height - 22.0f) / 2.0f), 22.0f, 22.0f);
    titleLabel.frame = CGRectMake(textX, 10.0f, textWidth, titleHeight);
    textLabel.frame = CGRectMake(textX, 10.0f + titleHeight + 2.0f, textWidth, textHeight);
    toastView.frame = CGRectMake(CGFloor((container.bounds.size.width - width) / 2.0f), container.bounds.size.height - bottomInset - height, width, height);
    toastView.alpha = 0.0f;
    [container addSubview:toastView];

    [UIView animateWithDuration:0.2 animations:^
    {
        toastView.alpha = 1.0f;
    }];
    TGDispatchAfter(TGStarsPaymentToastDuration, dispatch_get_main_queue(), ^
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

+ (void)presentForm:(TGStarsPaymentForm *)form controller:(UIViewController *)controller completion:(void (^)(TGStarsPaymentStatus status))completion
{
    UIViewController *presenter = controller ?: [self topController];
    [presenter.view endEditing:true];
    __weak UIViewController *weakPresenter = presenter;
    TGStarsPaymentSheetView *sheet = [[TGStarsPaymentSheetView alloc] initWithForm:form];
    sheet.finished = ^(TGStarsPaymentStatus status)
    {
        if (status == TGStarsPaymentStatusPaid)
            [self presentToastForForm:form controller:weakPresenter];
        if (completion != nil)
            completion(status);
    };
    [sheet presentFromController:presenter];
}

+ (void)requestFormForInvoice:(TGTLDynamicObject *)invoice controller:(UIViewController *)controller currencyPayment:(void (^)(void))currencyPayment completion:(void (^)(TGStarsPaymentStatus status))completion
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.1];
    __weak UIViewController *weakController = controller;
    [[[TGStarsPaymentSignals starsFormForInvoice:invoice] deliverOn:[SQueue mainQueue]] startWithNext:^(TGStarsPaymentForm *form)
    {
        [progressWindow dismiss:true];
        if (form == nil)
        {
            currencyPayment();
            return;
        }
        __strong UIViewController *strongController = weakController;
        [self presentForm:form controller:strongController completion:completion];
    } error:^(id error)
    {
        [progressWindow dismiss:true];
        [self presentFormError:error];
        if (completion != nil)
            completion(TGStarsPaymentStatusFailed);
    } completed:nil];
}

+ (void)presentPaymentForMessage:(TGMessage *)message controller:(UIViewController *)controller currencyPayment:(void (^)(void))currencyPayment
{
    [self requestFormForInvoice:[TGStarsPaymentSignals inputInvoiceForPeerId:message.cid messageId:message.mid] controller:controller currencyPayment:currencyPayment completion:nil];
}

+ (void)presentCheckoutForInvoice:(TGTLDynamicObject *)invoice controller:(UIViewController *)controller completion:(void (^)(TGStarsPaymentStatus status))completion
{
    UIViewController *presenter = controller ?: [self topController];
    [presenter.view endEditing:true];
    TGPaymentCheckoutController *checkoutController = [[TGPaymentCheckoutController alloc] initWithInputInvoice:invoice];
    checkoutController.finished = completion;
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithRootController:checkoutController];
    if (TGIsPad())
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleDefault;
        navigationController.modalPresentationStyle = UIModalPresentationFullScreen;
    }
    [presenter presentViewController:navigationController animated:true completion:nil];
}

+ (void)presentPaymentForSlug:(NSString *)slug controller:(UIViewController *)controller completion:(void (^)(TGStarsPaymentStatus status))completion
{
    TGTLDynamicObject *invoice = [TGStarsPaymentSignals inputInvoiceForSlug:slug];
    __weak UIViewController *weakController = controller;
    [self requestFormForInvoice:invoice controller:controller currencyPayment:^
    {
        __strong UIViewController *strongController = weakController;
        [self presentCheckoutForInvoice:invoice controller:strongController completion:completion];
    } completion:completion];
}

+ (void)presentReceiptForMessage:(TGMessage *)message receiptMessageId:(int32_t)receiptMessageId controller:(UIViewController *)controller currencyReceipt:(void (^)(void))currencyReceipt
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.1];
    __weak UIViewController *weakController = controller;
    [[[TGStarsPaymentSignals starsReceiptForPeerId:message.cid messageId:receiptMessageId] deliverOn:[SQueue mainQueue]] startWithNext:^(TGStarsPaymentReceipt *receipt)
    {
        [progressWindow dismiss:true];
        if (receipt == nil)
        {
            currencyReceipt();
            return;
        }
        __strong UIViewController *strongController = weakController;
        [[[TGStarsPaymentReceiptSheetView alloc] initWithReceipt:receipt] presentFromController:strongController ?: [self topController]];
    } error:^(__unused id error)
    {
        [progressWindow dismiss:true];
        [self presentErrorMessage:TGLocalized(@"OnegramStars.ErrorReceiptLoad")];
    } completed:nil];
}

@end
