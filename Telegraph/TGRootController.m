#import "TGRootController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAppDelegate.h"
#import "TGCrashReportCenter.h"
#import "TGOnegramCoreTransfer.h"

#import "TGTabletMainView.h"

#import "TGDialogListController.h"
#import "TGTelegraphDialogListCompanion.h"
#import "TGContactsController.h"
#import "TGAccountSettingsController.h"
#import "TGRecentCallsController.h"
#import "TGTelegraphUserInfoController.h"
#import "TGOnegramSettings.h"
#import "TGUserSignal.h"
#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "TGMainTabsController.h"
#import "OGMusicBrowserController.h"
#import "TGModernConversationController.h"

#import "TGCallStatusBarView.h"
#import "TGVolumeBarView.h"
#import "TGProxyWindow.h"

#import "TGPresentation.h"
#if ONEGRAM_MATERIAL
#import "TGMaterialBundle.h"
#endif
#import "../OnegramPlatform/OGPlatformDispatch.h"
#import "../OnegramRuntime/OGRuntime.h"
#import "../OnegramRuntime/OGStartupDiagnostics.h"

@interface TGRootController ()
{
    TGTabletMainView *_mainView;
    
    TGNavigationController *_masterNavigationController;
    TGNavigationController *_detailNavigationController;

    TGContactsController *_contactsController;
    TGAccountSettingsController *_accountSettingsController;
    TGRecentCallsController *_callsController;
    TGTelegraphUserInfoController *_profileController;
    OGMusicBrowserController *_musicController;
    SMetaDisposable *_profileUserDisposable;
    int64_t _profileUserId;
    
    UIUserInterfaceSizeClass _currentSizeClass;
    
    SVariable *_sizeClassVariable;
    SMetaDisposable *_callDisposable;
    
    id<SDisposable> _presentationDisposable;
    bool _ios4ManualContainerAppeared;
}

@end

@implementation TGRootController

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)ensureSecondaryControllers
{
    if (_contactsController == nil)
    {
        _contactsController = [[TGContactsController alloc] initWithContactsMode:TGContactsModeMainContacts | TGContactsModeRegistered | TGContactsModePhonebook | TGContactsModeSortByLastSeen];
        _contactsController.presentation = _presentation;
    }

    if (_accountSettingsController == nil)
        _accountSettingsController = [[TGAccountSettingsController alloc] initWithUid:0];

    if (_callsController == nil)
    {
        _callsController = [[TGRecentCallsController alloc] init];
        _callsController.presentation = _presentation;
        __weak TGRootController *weakSelf = self;
        _callsController.missedCountChanged = ^(NSInteger count)
        {
            __strong TGRootController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf->_mainTabsController setMissedCallsCount:(int)count];
        };
    }
}

- (bool)modernTabsAvailable
{
    return TGOnegramModernInterfaceEnabled() && TGTelegraphInstance.clientUserId != 0;
}

- (TGTelegraphUserInfoController *)profileController
{
    int64_t uid = TGTelegraphInstance.clientUserId;
    if (uid == 0)
        return nil;
    if (_profileController == nil || _profileController.uid != uid)
    {
        _profileController = [[TGTelegraphUserInfoController alloc] initWithUid:uid];
        _profileController.presentation = _presentation;
        _profileController.ownProfileTab = true;
    }
    return _profileController;
}

- (NSArray *)mainTabControllers
{
    [self ensureSecondaryControllers];
    NSMutableArray *controllers = [[NSMutableArray alloc] initWithObjects:_contactsController, _callsController, _dialogListController, _accountSettingsController, nil];
    if ([self modernTabsAvailable])
    {
        TGTelegraphUserInfoController *profileController = [self profileController];
        if (profileController != nil)
            [controllers addObject:profileController];
    }
    NSInteger musicIndex = [TGMainTabsController musicTabIndex];
    if (musicIndex >= 0 && musicIndex < (NSInteger)controllers.count)
    {
        if (_musicController == nil)
            _musicController = [OGMusicBrowserController tabController];
        [controllers replaceObjectAtIndex:(NSUInteger)musicIndex withObject:_musicController];
    }
    else
        _musicController = nil;
    return controllers;
}

- (void)updateMusicTab
{
    if (_mainTabsController.viewControllers.count > 1)
        [_mainTabsController setViewControllers:[self mainTabControllers] animated:false];
    [_mainTabsController reloadMusicTab];
}

- (void)updateProfileUserSubscription:(bool)enabled
{
    int64_t uid = enabled ? TGTelegraphInstance.clientUserId : 0;
    if (uid == _profileUserId)
        return;
    _profileUserId = uid;
    if (_profileUserDisposable == nil)
        _profileUserDisposable = [[SMetaDisposable alloc] init];
    if (uid == 0)
    {
        [_profileUserDisposable setDisposable:nil];
        [_mainTabsController setProfileUser:nil];
        return;
    }
    TGMainTabsController *mainTabsController = _mainTabsController;
    TGUser *cachedUser = [TGDatabaseInstance() loadUser:uid];
    if (cachedUser != nil)
        [mainTabsController setProfileUser:cachedUser];
    [_profileUserDisposable setDisposable:[[[TGUserSignal userWithUserId:uid] deliverOn:[SQueue mainQueue]] startWithNext:^(TGUser *user)
    {
        if ([user isKindOfClass:[TGUser class]])
            [mainTabsController setProfileUser:user];
    }]];
}

- (void)updateModernTabs
{
    bool modern = [self modernTabsAvailable];
    if (!modern)
    {
        [_mainTabsController setModernTabsEnabled:false animated:false];
        if (_mainTabsController.viewControllers.count > 4)
            [_mainTabsController setViewControllers:[self mainTabControllers] animated:false];
        _profileController = nil;
    }
    else
    {
        NSArray *controllers = [self mainTabControllers];
        if (_mainTabsController.viewControllers.count > 1 && ![_mainTabsController.viewControllers isEqualToArray:controllers])
            [_mainTabsController setViewControllers:controllers animated:false];
        [_mainTabsController setModernTabsEnabled:controllers.count > 4 animated:false];
    }
    [self updateProfileUserSubscription:modern];
}

- (void)onegramSettingsChanged:(NSNotification *)notification
{
    NSString *key = notification.userInfo[TGOnegramSettingsChangedKey];
    if ([key isEqual:TGOnegramSettingInterfaceModern])
        [self updateModernTabs];
    else if ([key isEqual:TGOnegramSettingInterfaceTabOrder])
        [_mainTabsController reloadTabOrder];
    else if ([key isEqual:TGOnegramSettingInterfaceTabChats])
        [_mainTabsController reloadTabChats];
    else if ([key isEqual:TGOnegramSettingInterfaceHideContactsTab])
        [_mainTabsController setContactsHidden:[TGOnegramSettings boolForKey:TGOnegramSettingInterfaceHideContactsTab] animated:true];
    else if ([key isEqual:TGOnegramSettingInterfaceMusicTab])
        [self updateMusicTab];
    else if ([key isEqual:TGOnegramSettingMaterialNavigationBar])
        [_mainTabsController reloadTabBarStyle];
}

- (UIViewController *)mainRootController
{
    return _mainTabsController;
}

- (TGContactsController *)contactsController
{
    [self ensureSecondaryControllers];
    return _contactsController;
}

- (TGRecentCallsController *)callsController
{
    [self ensureSecondaryControllers];
    return _callsController;
}

- (TGAccountSettingsController *)accountSettingsController
{
    [self ensureSecondaryControllers];
    return _accountSettingsController;
}

- (void)setAccountSettingsController:(TGAccountSettingsController *)accountSettingsController
{
    _accountSettingsController = accountSettingsController;
    __weak TGRootController *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        __strong TGRootController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf updateModernTabs];
    });
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        [self setNavigationBarHidden:true animated:false];
        self.automaticallyManageScrollViewInsets = false;
        
        __weak TGRootController *weakSelf = self;
        _presentationDisposable = [TGPresentation.signal startWithNext:^(TGPresentation *next)
        {
            __strong TGRootController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf setPresentation:next];
        }];
        
        OGStartupDiagnosticsMark("root.presentation");
        TGTelegraphDialogListCompanion *dialogListCompanion = [[TGTelegraphDialogListCompanion alloc] init];
        OGStartupDiagnosticsMark("root.dialogCompanion");
        _dialogListController = [[TGDialogListController alloc] initWithCompanion:dialogListCompanion];
        _dialogListController.presentation = _presentation;
        OGStartupDiagnosticsMark("root.dialogController");
        
        _mainTabsController = [[TGMainTabsController alloc] initWithPresentation:_presentation];
#if ONEGRAM_MATERIAL
        if ([TGPresentation materialStyle])
        {
            OGRuntimeDispatchAfterStartupPhase(OGRuntimePriorityUtility, ^
            {
                [TGMaterialBundle loadInBackground:nil];
            });
        }
#endif
        if (iosMajorVersion() <= 6)
        {
            [_mainTabsController setStartupViewController:_dialogListController logicalIndex:2 prepareControllers:^NSArray *
            {
                __strong TGRootController *strongSelf = weakSelf;
                if (strongSelf == nil)
                    return nil;
                return [strongSelf mainTabControllers];
            }];
            if (iosMajorVersion() >= 4)
            {
                OGRuntimeDispatchAfterStartupPhase(OGRuntimePriorityUtility, ^
                {
                    dispatch_async(dispatch_get_main_queue(), ^
                    {
                        __strong TGRootController *strongSelf = weakSelf;
                        if (strongSelf != nil)
                            [strongSelf ensureSecondaryControllers];
                    });
                });
            }
        }
        else
        {
            [_mainTabsController setViewControllers:[self mainTabControllers]];
            [_mainTabsController setSelectedIndex:TGMainTabsChatsLogicalIndex];
        }
        [_mainTabsController setCallsHidden:!TGAppDelegateInstance.showCallsTab animated:false];
        if ([TGOnegramSettings boolForKey:TGOnegramSettingInterfaceHideContactsTab])
            [_mainTabsController setContactsHidden:true animated:false];
        [self updateModernTabs];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onegramSettingsChanged:) name:TGOnegramSettingsDidChangeNotification object:nil];
        OGStartupDiagnosticsMark("root.tabs");
        _mainTabsController.onControllerInsetUpdated = ^(CGFloat inset)
        {
            __strong TGRootController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf->_mainView updateBottomInset:inset];
        };
        
        _masterNavigationController = [TGNavigationController navigationControllerWithControllers:@[]];
        _detailNavigationController = [TGNavigationController navigationControllerWithControllers:@[]];
        [_detailNavigationController setDisplayPlayer:true];
        OGStartupDiagnosticsMark("root.navigation");
        
        if (iosMajorVersion() >= 8)
        {
            _currentSizeClass = UIUserInterfaceSizeClassCompact;
        }
        else
        {
            switch ([UIDevice currentDevice].userInterfaceIdiom)
            {
                case UIUserInterfaceIdiomPad:
                    _currentSizeClass = UIUserInterfaceSizeClassRegular;
                    break;
                    
                default:
                    _currentSizeClass = UIUserInterfaceSizeClassCompact;
                    break;
            }
        }
        
        _sizeClassVariable = [[SVariable alloc] init];
        [_sizeClassVariable set:[SSignal single:@(_currentSizeClass)]];
    }
    return self;
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    
    if ([self adoptEnvironmentSizeClass])
        [self updateSizeClass];

    if (iosMajorVersion() < 5)
    {
        if (_masterNavigationController.view.superview != nil)
            [_masterNavigationController viewWillAppear:animated];
        if (_detailNavigationController.view.superview != nil)
            [_detailNavigationController viewWillAppear:animated];
    }
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];

    if (iosMajorVersion() < 5)
    {
        if (_masterNavigationController.view.superview != nil)
            [_masterNavigationController viewDidAppear:animated];
        if (_detailNavigationController.view.superview != nil)
            [_detailNavigationController viewDidAppear:animated];
        _ios4ManualContainerAppeared = true;
    }
    [TGCrashReportCenter mainInterfaceDidAppear];
    [TGOnegramCoreTransfer sendPendingReport];
}

- (void)viewWillDisappear:(BOOL)animated
{
    if (iosMajorVersion() < 5)
    {
        if (_masterNavigationController.view.superview != nil)
            [_masterNavigationController viewWillDisappear:animated];
        if (_detailNavigationController.view.superview != nil)
            [_detailNavigationController viewWillDisappear:animated];
    }

    [super viewWillDisappear:animated];
}

- (void)viewDidDisappear:(BOOL)animated
{
    if (iosMajorVersion() < 5)
    {
        if (_masterNavigationController.view.superview != nil)
            [_masterNavigationController viewDidDisappear:animated];
        if (_detailNavigationController.view.superview != nil)
            [_detailNavigationController viewDidDisappear:animated];
        _ios4ManualContainerAppeared = false;
    }

    [super viewDidDisappear:animated];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    
    if (self.isViewLoaded)
        self.view.backgroundColor = presentation.pallete.collectionMenuBackgroundColor;
    
    _mainView.presentation = presentation;
    
    [_masterNavigationController setNavigationBarPallete:presentation.navigationBarPallete];
    [_detailNavigationController setNavigationBarPallete:presentation.navigationBarPallete];
    [_mainTabsController setPresentation:presentation];
    [_contactsController setPresentation:presentation];
    [_callsController setPresentation:presentation];
    [_dialogListController setPresentation:presentation];
    [_profileController setPresentation:presentation];
    [_musicController setPresentation:presentation];
    
    if ([self.presentedViewController isKindOfClass:[TGNavigationController class]])
    {
        TGNavigationController *navController = (TGNavigationController *)self.presentedViewController;
        [navController setNavigationBarPallete:presentation.navigationBarPallete];
    
        for (UIViewController *controller in navController.viewControllers)
        {
            if ([controller respondsToSelector:@selector(setPresentation:)])
                [controller performSelector:@selector(setPresentation:) withObject:presentation];
        }
        
        if ([navController respondsToSelector:@selector(setPresentation:)])
            [navController performSelector:@selector(setPresentation:) withObject:presentation];
    }
    
    for (UIViewController *controller in _detailNavigationController.viewControllers)
    {
        if ([controller respondsToSelector:@selector(setPresentation:)])
            [controller performSelector:@selector(setPresentation:) withObject:presentation];
    }
    
    if (_contactsController.presentedViewController != nil)
    {
        if ([_contactsController.presentedViewController respondsToSelector:@selector(setPresentation:)])
            [_contactsController.presentedViewController performSelector:@selector(setPresentation:) withObject:presentation];
    }
    
    [TGProgressWindow setDarkStyle:presentation.pallete.isDark];
    [TGProxyWindow setDarkStyle:presentation.pallete.isDark];
    
    _volumeBarView.presentation = presentation;
}

- (UIViewController *)autorotationController {
    if (self.associatedWindowStack.count > 0)
        return [self.associatedWindowStack.lastObject rootViewController];
    return (UIViewController *)[self viewControllers].lastObject;
}

- (bool)shouldAutorotate {
    UIViewController *controller = [self autorotationController];
    if (controller == nil)
        return true;
    if ([controller respondsToSelector:@selector(shouldAutorotate)])
        return [controller shouldAutorotate];
    return [controller shouldAutorotateToInterfaceOrientation:[UIApplication sharedApplication].statusBarOrientation];
}

- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)interfaceOrientation {
    if (!TGIsPad() && iosMajorVersion() < 6)
        return interfaceOrientation == UIInterfaceOrientationPortrait;
    UIViewController *controller = [self autorotationController];
    if (controller == nil || controller == self)
        return [super shouldAutorotateToInterfaceOrientation:interfaceOrientation];
    return [controller shouldAutorotateToInterfaceOrientation:interfaceOrientation];
}

- (void)loadView
{
    [super loadView];
    
    self.view.backgroundColor = self.presentation.pallete.collectionMenuBackgroundColor;
    
    _mainView = [[TGTabletMainView alloc] initWithFrame:self.view.bounds];
    _mainView.presentation = self.presentation;
    _mainView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:_mainView];
    
    [self adoptEnvironmentSizeClass];
    [self updateSizeClass];
    
    if (_masterNavigationController.viewControllers.count != 0) {
        [self addMasterController];
    }
    
    if (_detailNavigationController.viewControllers.count != 0) {
        [self addDetailController];
    }
    
    __weak TGRootController *weakSelf = self;
    _callStatusBarView = [[TGCallStatusBarView alloc] initWithFrame:CGRectMake(0, 0, self.view.frame.size.width, 40)];
    _callStatusBarView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _callStatusBarView.hidden = true;
    _callStatusBarView.visiblilityChanged = ^(bool hidden)
    {
        __strong TGRootController *strongSelf = weakSelf;
        if (strongSelf != nil)
        {
            [strongSelf->_masterNavigationController setShowCallStatusBar:!hidden];
            [strongSelf->_detailNavigationController setShowCallStatusBar:!hidden];
        }
    };
    
    if (!TGIsPad())
    {
        TGDispatchAfter(3.0, dispatch_get_main_queue(), ^
        {
            CGFloat inset = self.controllerSafeAreaInset.top > FLT_EPSILON ? self.controllerSafeAreaInset.top - 13.0f : 0.0f;
            _volumeBarView = [[TGVolumeBarView alloc] initWithFrame:CGRectMake(0, 0, self.view.frame.size.width, 16.0f + inset)];
            _volumeBarView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            _volumeBarView.safeAreaInset = self.controllerSafeAreaInset;
            _volumeBarView.presentation = self.presentation;
        });
    }
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    if ([self isViewLoaded])
    {
        CGFloat inset = self.controllerSafeAreaInset.top > FLT_EPSILON ? self.controllerSafeAreaInset.top - 13.0f : 0.0f;
        _volumeBarView.safeAreaInset = self.controllerSafeAreaInset;
        _volumeBarView.frame = CGRectMake(0, 0, self.view.frame.size.width, 16.0f + inset);
        
        if (TGIsPad())
            [_mainTabsController controllerInsetUpdated:self.controllerInset];
    }
}

- (void)pushContentController:(UIViewController *)contentController {
    if (_detailNavigationController.viewControllers.count == 0) {
        [_detailNavigationController setViewControllers:@[contentController] animated:false];
        
        [self addDetailController];
    } else {
        [_detailNavigationController pushViewController:contentController animated:true];
    }
}

- (void)replaceContentController:(UIViewController *)contentController {
    if (_currentSizeClass == UIUserInterfaceSizeClassCompact) {
        bool addDetail = _detailNavigationController.viewControllers.count == 0;
        UIViewController *mainRootController = [self mainRootController];
        if (iosMajorVersion() >= 11 && _detailNavigationController.viewControllers.count == 1)
        {
            if (_detailNavigationController.viewControllers.firstObject != mainRootController)
                [_detailNavigationController setViewControllers:@[mainRootController]];
            [_detailNavigationController pushViewController:contentController animated:true];
        }
        else
        {
            [_detailNavigationController setViewControllers:@[mainRootController, contentController] animated:true];
        }
        if (addDetail) {
            [self addDetailController];
        }
    } else {
        bool addDetail = _detailNavigationController.viewControllers.count == 0;
        [_detailNavigationController setViewControllers:@[contentController] animated:false];
        if (addDetail) {
            [self addDetailController];
        }
    }
}

- (void)popToContentController:(UIViewController *)contentController {
    [_detailNavigationController popToViewController:contentController animated:true];
}

- (void)clearContentControllers {
    if (_currentSizeClass == UIUserInterfaceSizeClassCompact) {
        [_detailNavigationController popToRootViewControllerAnimated:true];
    } else if (_detailNavigationController.viewControllers.count != 0) {
        [_detailNavigationController setViewControllers:@[] animated:false];
        [self removeDetailController];
    }
}

- (NSArray *)viewControllers {
    return [_masterNavigationController.viewControllers arrayByAddingObjectsFromArray:_detailNavigationController.viewControllers];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    
    if ([self adoptEnvironmentSizeClass])
        [self updateSizeClass];
}

- (bool)adoptEnvironmentSizeClass {
    if (!TGIsPad() || iosMajorVersion() < 8)
        return false;
    
    UIUserInterfaceSizeClass sizeClass = self.traitCollection.horizontalSizeClass;
    if (sizeClass == UIUserInterfaceSizeClassUnspecified || sizeClass == _currentSizeClass)
        return false;
    
    _currentSizeClass = sizeClass;
    [_sizeClassVariable set:[SSignal single:@(_currentSizeClass)]];
    return true;
}

- (void)updateSizeClass {
    UIViewController *mainRootController = [self mainRootController];
    if (_currentSizeClass == UIUserInterfaceSizeClassCompact) {
        [self removeMasterController];
        
        NSMutableArray *viewControllers = [[NSMutableArray alloc] init];
        if (_masterNavigationController.viewControllers.count != 0) {
            [viewControllers addObject:_masterNavigationController.viewControllers[0]];
        } else {
            [viewControllers addObject:mainRootController];
        }
        for (UIViewController *controller in _detailNavigationController.viewControllers) {
            if (![viewControllers containsObject:controller]) {
                [viewControllers addObject:controller];
            }
        }
        if (_masterNavigationController.viewControllers.count > 1) {
            for (NSUInteger i = 1; i < _masterNavigationController.viewControllers.count - 1; i++) {
                [viewControllers addObject:_masterNavigationController.viewControllers[i]];
            }
        }
        [_masterNavigationController setViewControllers:@[] animated:false];
        
        for (UIViewController *controller in [[NSArray alloc] initWithArray:_masterNavigationController.viewControllers]) {
            if (iosMajorVersion() >= 5)
                [controller willMoveToParentViewController:nil];
            [controller.view removeFromSuperview];
            if (iosMajorVersion() >= 5) {
                [controller removeFromParentViewController];
                [controller didMoveToParentViewController:nil];
            }
        }
        bool addDetail = _detailNavigationController.viewControllers.count == 0;
        [_detailNavigationController setViewControllers:viewControllers animated:false];
        if (addDetail) {
            [self addDetailController];
        }
        
        [_mainView setFullScreenDetail:true];
    } else {
        if (iosMajorVersion() >= 5)
            [mainRootController willMoveToParentViewController:nil];
        [mainRootController.view removeFromSuperview];
        if (iosMajorVersion() >= 5) {
            [mainRootController removeFromParentViewController];
            [mainRootController didMoveToParentViewController:nil];
        }
        
        NSMutableArray *viewControllers = [[NSMutableArray alloc] initWithArray:_detailNavigationController.viewControllers];
        [viewControllers removeObject:mainRootController];
        [_detailNavigationController setViewControllers:viewControllers animated:false];
        [_masterNavigationController setViewControllers:@[mainRootController] animated:false];
        
        if (_masterNavigationController.viewControllers.count != 0) {
            [self addMasterController];
        }
        
        if (_detailNavigationController.viewControllers.count == 0) {
            [self removeDetailController];
        } else {
            [self addDetailController];
        }
        
        [_mainView setFullScreenDetail:false];
    }
}

- (void)localizationUpdated {
    [_mainTabsController localizationUpdated];
}

- (void)removeDetailController {
    if (iosMajorVersion() >= 5) {
        if (_detailNavigationController.parentViewController != nil) {
            [_detailNavigationController willMoveToParentViewController:nil];
            [_detailNavigationController removeFromParentViewController];
            [_mainView setDetailView:nil];
            [_detailNavigationController didMoveToParentViewController:nil];
        }
    } else if ([_detailNavigationController isViewLoaded] && _detailNavigationController.view.superview != nil) {
        if (_ios4ManualContainerAppeared)
            [_detailNavigationController viewWillDisappear:false];
        [_mainView setDetailView:nil];
        if (_ios4ManualContainerAppeared)
            [_detailNavigationController viewDidDisappear:false];
    }
}

- (void)addDetailController {
    if (iosMajorVersion() >= 5) {
        if (_detailNavigationController.parentViewController != self) {
            [_detailNavigationController willMoveToParentViewController:self];
            [self addChildViewController:_detailNavigationController];
            [_mainView setDetailView:_detailNavigationController.view];
            [_detailNavigationController didMoveToParentViewController:self];
        }
    } else if (![_detailNavigationController isViewLoaded] || _detailNavigationController.view.superview == nil) {
        if (_ios4ManualContainerAppeared)
            [_detailNavigationController viewWillAppear:false];
        [_mainView setDetailView:_detailNavigationController.view];
        if (_ios4ManualContainerAppeared)
            [_detailNavigationController viewDidAppear:false];
    }
}

- (void)removeMasterController {
    if (iosMajorVersion() >= 5) {
        if (_masterNavigationController.parentViewController != nil) {
            [_masterNavigationController willMoveToParentViewController:nil];
            [_masterNavigationController removeFromParentViewController];
            [_mainView setMasterView:nil];
            [_masterNavigationController didMoveToParentViewController:nil];
        }
    } else if ([_masterNavigationController isViewLoaded] && _masterNavigationController.view.superview != nil) {
        if (_ios4ManualContainerAppeared)
            [_masterNavigationController viewWillDisappear:false];
        [_mainView setMasterView:nil];
        if (_ios4ManualContainerAppeared)
            [_masterNavigationController viewDidDisappear:false];
    }
}

- (void)addMasterController {
    if (iosMajorVersion() >= 5) {
        if (_masterNavigationController.parentViewController != self) {
            [_masterNavigationController willMoveToParentViewController:self];
            [self addChildViewController:_masterNavigationController];
            [_mainView setMasterView:_masterNavigationController.view];
            [_masterNavigationController didMoveToParentViewController:self];
        }
    } else if (![_masterNavigationController isViewLoaded] || _masterNavigationController.view.superview == nil) {
        if (_ios4ManualContainerAppeared)
            [_masterNavigationController viewWillAppear:false];
        [_mainView setMasterView:_masterNavigationController.view];
        if (_ios4ManualContainerAppeared)
            [_masterNavigationController viewDidAppear:false];
    }
}

- (void)resetControllers
{
    if (_masterNavigationController.viewControllers.count > 1)
        [_masterNavigationController popToRootViewControllerAnimated:false];
    [self clearContentControllers];
}

- (UIStatusBarStyle)preferredStatusBarStyle
{
    if (_mainTabsController.presentedViewController != nil)
        return [_mainTabsController.presentedViewController preferredStatusBarStyle];
    
    if (_detailNavigationController.topViewController != nil) {
        return [_detailNavigationController.topViewController preferredStatusBarStyle];
    } else if (_masterNavigationController.topViewController != nil) {
        return [_masterNavigationController.topViewController preferredStatusBarStyle];
    } else {
        return [super preferredStatusBarStyle];
    }
}

- (BOOL)prefersStatusBarHidden
{
    if (!TGIsPad() && iosMajorVersion() >= 11 && UIInterfaceOrientationIsLandscape([UIApplication sharedApplication].statusBarOrientation))
        return true;
    
    return [TGHacks isControllerBasedStatusBarHidden] || [super prefersStatusBarHidden];
}

- (SSignal *)sizeClass {
    return [_sizeClassVariable signal];
}

- (bool)isSplitView {
    if (iosMajorVersion() < 9 || !TGIsPad())
        return false;
    
    if (self.traitCollection.horizontalSizeClass == UIUserInterfaceSizeClassCompact)
        return true;
    
    if (fabs(self.view.frame.size.width - [UIScreen mainScreen].bounds.size.width) > FLT_EPSILON)
        return true;
    
    return false;
}

- (bool)isSlideOver {
    if (![self isSplitView])
        return false;
    
    if (fabs(self.view.frame.size.height - [UIScreen mainScreen].bounds.size.height) > FLT_EPSILON)
        return true;
    
    return false;
}

- (CGRect)applicationBounds {
    CGSize screenSize = TGScreenSize();
    CGFloat min = MIN(screenSize.width, screenSize.height);
    CGFloat max = MAX(screenSize.width, screenSize.height);
    
    CGSize size = CGSizeZero;
    CGSize (^sizeByDeviceOrientation)(void) = ^CGSize {
        if (UIInterfaceOrientationIsPortrait([UIApplication sharedApplication].statusBarOrientation))
            return CGSizeMake(min, max);
        else
            return CGSizeMake(max, min);
    };
    
    if (![self isSplitView])
        size = sizeByDeviceOrientation();
    else
        size = self.view.frame.size;
    
    return (CGRect){ CGPointZero, size };
}

- (UIUserInterfaceSizeClass)currentSizeClass {
    return _currentSizeClass;
}

- (bool)isRTL {
    static bool value = false;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        if (iosMajorVersion() >= 9) {
            value = [UIView userInterfaceLayoutDirectionForSemanticContentAttribute:[self.view semanticContentAttribute]] == UIUserInterfaceLayoutDirectionRightToLeft;
        }
    });
    return value;
}

- (bool)callStatusBarHidden
{
    if (_callStatusBarView != nil)
        return _callStatusBarView.realHidden;
    return true;
}

@end
