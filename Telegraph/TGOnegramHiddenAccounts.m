#import "TGOnegramHiddenAccounts.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAccountManager.h"
#import "TGAppDelegate.h"
#import "TGOnegramLockedChats.h"

NSString *const TGOnegramHiddenAccountsDidChangeNotification = @"TGOnegramHiddenAccountsDidChangeNotification";

static NSString *const TGOnegramHiddenAccountsKey = @"Onegram.HiddenAccounts";
static bool TGOnegramHiddenAccountsRevealed = false;
static id TGOnegramHiddenAccountsBackgroundObserver = nil;

@implementation TGOnegramHiddenAccounts

+ (void)ensureObserver
{
    if (TGOnegramHiddenAccountsBackgroundObserver != nil)
        return;
    TGOnegramHiddenAccountsBackgroundObserver = [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(__unused NSNotification *notification)
    {
        if (!TGOnegramHiddenAccountsRevealed)
            return;
        TGOnegramHiddenAccountsRevealed = false;
        [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramHiddenAccountsDidChangeNotification object:nil];
    }];
}

+ (NSArray *)hiddenIds
{
    return [[NSUserDefaults standardUserDefaults] arrayForKey:TGOnegramHiddenAccountsKey] ?: @[];
}

+ (bool)isHiddenAccount:(TGAccountRecord *)account
{
    return account.accountId.length != 0 && [[self hiddenIds] containsObject:account.accountId];
}

+ (bool)shouldDisplayAccount:(TGAccountRecord *)account
{
    if (![self isHiddenAccount:account])
        return true;
    if ([account.accountId isEqualToString:[[TGAccountManager instance] activeAccount].accountId])
        return true;
    return TGOnegramHiddenAccountsRevealed || ![TGOnegramLockedChats passcodeAvailable];
}

+ (bool)hasHiddenAccounts
{
    for (TGAccountRecord *account in [[TGAccountManager instance] authorizedAccounts])
    {
        if ([self isHiddenAccount:account])
            return true;
    }
    return false;
}

+ (bool)revealed
{
    return TGOnegramHiddenAccountsRevealed;
}

+ (void)setHidden:(bool)hidden account:(TGAccountRecord *)account
{
    if (account.accountId.length == 0)
        return;
    [self ensureObserver];
    NSMutableArray *ids = [[NSMutableArray alloc] initWithArray:[self hiddenIds]];
    [ids removeObject:account.accountId];
    if (hidden)
        [ids addObject:account.accountId];
    [[NSUserDefaults standardUserDefaults] setObject:ids forKey:TGOnegramHiddenAccountsKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramHiddenAccountsDidChangeNotification object:nil];
}

+ (void)revealFromController:(UIViewController *)controller
{
    if (TGOnegramHiddenAccountsRevealed)
        return;
    [self ensureObserver];
    [TGOnegramLockedChats verifyPasscodeFromController:controller completion:^(bool success)
    {
        if (!success)
            return;
        TGOnegramHiddenAccountsRevealed = true;
        [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramHiddenAccountsDidChangeNotification object:nil];
    }];
}

+ (UIViewController *)topPresenter
{
    UIViewController *presenter = TGAppDelegateInstance.rootController;
    while (presenter.presentedViewController != nil)
        presenter = presenter.presentedViewController;
    return presenter;
}

@end
