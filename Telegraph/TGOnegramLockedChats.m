#import "TGOnegramLockedChats.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGPasscodeEntryController.h"

#import "TGTelegraph.h"
#import "TGDatabase.h"
#import "TGLegacyComponentsContext.h"
#import "TGPasscodeSettingsController.h"

NSString *const TGOnegramLockedChatsDidChangeNotification = @"TGOnegramLockedChatsDidChangeNotification";

static NSMutableSet *TGOnegramUnlockedPeerIds = nil;
static NSSet *TGOnegramLockedPeerIds = nil;
static int64_t TGOnegramLockedPeerIdsUserId = 0;
static id TGOnegramLockedChatsBackgroundObserver = nil;

@implementation TGOnegramLockedChats

+ (NSString *)storageKeyForUserId:(int64_t)userId
{
    return [[NSString alloc] initWithFormat:@"Onegram.LockedChats.%lld", (long long)userId];
}

+ (NSMutableSet *)unlockedPeerIds
{
    if (TGOnegramUnlockedPeerIds == nil)
    {
        TGOnegramUnlockedPeerIds = [[NSMutableSet alloc] init];
        TGOnegramLockedChatsBackgroundObserver = [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(__unused NSNotification *notification)
        {
            if (TGOnegramUnlockedPeerIds.count == 0)
                return;
            [TGOnegramUnlockedPeerIds removeAllObjects];
            [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramLockedChatsDidChangeNotification object:nil];
        }];
    }
    return TGOnegramUnlockedPeerIds;
}

+ (bool)passcodeAvailable
{
    bool isStrong = false;
    return [TGDatabaseInstance() isPasswordSet:&isStrong];
}

+ (bool)isLockedPeerId:(int64_t)peerId
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    if (peerId == 0 || userId == 0)
        return false;
    @synchronized (self)
    {
        if (TGOnegramLockedPeerIds == nil || TGOnegramLockedPeerIdsUserId != userId)
        {
            TGOnegramLockedPeerIds = [[NSSet alloc] initWithArray:[[NSUserDefaults standardUserDefaults] arrayForKey:[self storageKeyForUserId:userId]] ?: @[]];
            TGOnegramLockedPeerIdsUserId = userId;
        }
        return TGOnegramLockedPeerIds.count != 0 && [TGOnegramLockedPeerIds containsObject:@(peerId)];
    }
}

+ (void)setLocked:(bool)locked peerId:(int64_t)peerId
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    if (peerId == 0 || userId == 0)
        return;
    NSString *storageKey = [self storageKeyForUserId:userId];
    NSMutableArray *list = [[NSMutableArray alloc] initWithArray:[[NSUserDefaults standardUserDefaults] arrayForKey:storageKey] ?: @[]];
    [list removeObject:@(peerId)];
    if (locked)
        [list addObject:@(peerId)];
    @synchronized (self)
    {
        [[NSUserDefaults standardUserDefaults] setObject:list forKey:storageKey];
        TGOnegramLockedPeerIds = nil;
    }
    [[NSUserDefaults standardUserDefaults] synchronize];
    if (locked)
        [[self unlockedPeerIds] addObject:@(peerId)];
    [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramLockedChatsDidChangeNotification object:nil];
}

+ (bool)requiresUnlockForPeerId:(int64_t)peerId
{
    return [self isLockedPeerId:peerId] && [self passcodeAvailable] && ![[self unlockedPeerIds] containsObject:@(peerId)];
}

+ (void)verifyPasscodeFromController:(UIViewController *)controller completion:(void (^)(bool success))completion
{
    bool isStrong = false;
    if (controller == nil || ![TGDatabaseInstance() isPasswordSet:&isStrong])
    {
        if (completion)
            completion(false);
        return;
    }
    NSInteger invalidAttempts = [[[NSUserDefaults standardUserDefaults] objectForKey:@"Passcode_invalidAttempts"] integerValue];
    NSTimeInterval invalidAttemptDate = [[[NSUserDefaults standardUserDefaults] objectForKey:@"Passcode_invalidAttemptDate"] doubleValue];
    __block __weak UIViewController *weakNavigation = nil;
    __block bool finished = false;
    void (^finish)(bool) = ^(bool success)
    {
        if (finished)
            return;
        finished = true;
        UIViewController *navigation = weakNavigation;
        [navigation.presentingViewController dismissViewControllerAnimated:true completion:^
        {
            if (completion)
                completion(success);
        }];
    };
    TGPasscodeEntryController *entry = [[TGPasscodeEntryController alloc] initWithContext:[TGLegacyComponentsContext shared] style:TGPasscodeEntryControllerStyleDefault mode:isStrong ? TGPasscodeEntryControllerModeVerifyComplex : TGPasscodeEntryControllerModeVerifySimple cancelEnabled:true allowTouchId:[TGPasscodeSettingsController enableTouchId] attemptData:[[TGPasscodeEntryAttemptData alloc] initWithNumberOfInvalidAttempts:invalidAttempts dateOfLastInvalidAttempt:invalidAttemptDate] completion:^(NSString *passcode)
    {
        TGDispatchOnMainThread(^
        {
            finish(passcode != nil);
        });
    }];
    entry.checkCurrentPasscodeAsync = ^(NSString *passcode, void (^result)(bool))
    {
        [TGDatabaseInstance() verifyPassword:passcode completion:result];
    };
    entry.updateAttemptData = ^(TGPasscodeEntryAttemptData *attemptData)
    {
        [[NSUserDefaults standardUserDefaults] setObject:@(attemptData.numberOfInvalidAttempts) forKey:@"Passcode_invalidAttempts"];
        [[NSUserDefaults standardUserDefaults] setObject:@(attemptData.dateOfLastInvalidAttempt) forKey:@"Passcode_invalidAttemptDate"];
    };
    entry.touchIdCompletion = ^
    {
        TGDispatchOnMainThread(^
        {
            finish(true);
        });
    };
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[entry]];
    if ([[UIDevice currentDevice] userInterfaceIdiom] != UIUserInterfaceIdiomPad)
        navigationController.restrictLandscape = true;
    weakNavigation = navigationController;
    [controller presentViewController:navigationController animated:true completion:nil];
}

+ (void)unlockPeerId:(int64_t)peerId fromController:(UIViewController *)controller completion:(void (^)(void))completion
{
    if (![self requiresUnlockForPeerId:peerId])
    {
        if (completion)
            completion();
        return;
    }
    [self verifyPasscodeFromController:controller completion:^(bool success)
    {
        if (!success)
            return;
        [[self unlockedPeerIds] addObject:@(peerId)];
        [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramLockedChatsDidChangeNotification object:nil];
        if (completion)
            completion();
    }];
}

@end
