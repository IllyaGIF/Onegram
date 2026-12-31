#import "TGStarsSpending.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGCustomAlertView.h"
#import "TGPaidMessagesConfirmation.h"
#import "TGPaidMessagesSignals.h"

@implementation TGStarsSpending

+ (void)confirmStars:(int64_t)stars title:(NSString *)title text:(NSString *)text action:(NSString *)action controller:(UIViewController *)controller completion:(void (^)(bool confirmed))completion
{
    if (stars <= 0)
    {
        completion(true);
        return;
    }
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.1];
    __weak UIViewController *weakController = controller;
    [[[TGPaidMessagesSignals starsBalance] deliverOn:[SQueue mainQueue]] startWithNext:^(NSNumber *balance)
    {
        [progressWindow dismiss:true];
        __strong UIViewController *strongController = weakController;
        int64_t missingStars = stars - [balance longLongValue];
        if (missingStars > 0)
        {
            [TGPaidMessagesConfirmation presentTopUpFromController:strongController title:[[NSString alloc] initWithFormat:TGLocalized(@"StarsSpending.TopUpRequired"), [TGPaidMessagesSignals starsCountString:missingStars]] requiredStars:missingStars completion:^(bool toppedUp)
            {
                if (toppedUp)
                    [self confirmStars:stars title:title text:text action:action controller:strongController completion:completion];
                else
                    completion(false);
            }];
            return;
        }
        NSString *balanceText = [[NSString alloc] initWithFormat:TGLocalized(@"PaidMessages.Balance"), [TGPaidMessagesSignals starsString:[balance longLongValue]]];
        [TGCustomAlertView presentAlertWithTitle:title message:[[NSString alloc] initWithFormat:@"%@\n\n%@", text, balanceText] cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:action completionBlock:^(bool okButtonPressed)
        {
            completion(okButtonPressed);
        }];
    } error:^(__unused id error)
    {
        [progressWindow dismiss:true];
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
        completion(false);
    } completed:nil];
}

+ (bool)presentTopUpForError:(NSString *)errorType requiredStars:(int64_t)requiredStars controller:(UIViewController *)controller
{
    if (![errorType isEqualToString:@"BALANCE_TOO_LOW"])
        return false;
    [TGPaidMessagesConfirmation presentTopUpFromController:controller title:TGLocalized(@"PaidMessages.NotEnoughStars") requiredStars:requiredStars completion:nil];
    return true;
}

@end
