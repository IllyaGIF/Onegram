#import "TGCallSettingsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"

#import "TGAppDelegate.h"

#import "TGPrivacyInterface.h"
#import "TGPrivacyRuleController.h"
#import "TGPrivacySignals.h"

#import "TGDisclosureActionCollectionItem.h"
#import "TGSwitchCollectionItem.h"
#import "TGVariantCollectionItem.h"
#import "TGCommentCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGRecentCallsController.h"
#import "TGCallDataSettingsController.h"

@interface TGCallSettingsController ()
{
    TGDisclosureActionCollectionItem *_recentCallsItem;
    TGSwitchCollectionItem *_tabIconItem;
    
    TGVariantCollectionItem *_useLessDataItem;
    
    TGProgressWindow *_progressWindow;
    SMetaDisposable *_privacyRuleDisposable;
}
@end

@implementation TGCallSettingsController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _actionHandle = [[ASHandle alloc] initWithDelegate:self releaseOnMainThread:true];
        
        [self setTitleText:TGLocalized(@"CallSettings.Title")];
        
        _recentCallsItem = [[TGDisclosureActionCollectionItem alloc] initWithTitle:TGLocalized(@"CallSettings.RecentCalls") action:@selector(recentCallsPressed)];
        
        _tabIconItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"CallSettings.TabIcon") isOn:TGAppDelegateInstance.showCallsTab];
        _tabIconItem.interfaceHandle = _actionHandle;
        
        TGCollectionMenuSection *mainSection = [[TGCollectionMenuSection alloc] initWithItems:@
        [
            _recentCallsItem,
            _tabIconItem,
            [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"CallSettings.TabIconDescription")]
        ]];
        
        UIEdgeInsets topSectionInsets = mainSection.insets;
        topSectionInsets.top = 32.0f;
        mainSection.insets = topSectionInsets;
        
        [self.menuSections addSection:mainSection];
        
        _useLessDataItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"CallSettings.UseLessData") action:@selector(useLessDataPressed)];
        _useLessDataItem.variant = [self labelForDataMode:TGAppDelegateInstance.callsDataUsageMode];
        
        __weak TGCallSettingsController *weakSelf = self;
        TGCommentCollectionItem *hintItem = [[TGCommentCollectionItem alloc] init];
        hintItem.action = ^
        {
            __strong TGCallSettingsController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf privacySettingsPressed];
        };
        [hintItem setFormattedText:TGLocalized(@"CallSettings.PrivacyDescription")];
        
        TGCollectionMenuSection *dataSection = [[TGCollectionMenuSection alloc] initWithItems:@
        [
            _useLessDataItem,
            hintItem
        ]];
        
        [self.menuSections addSection:dataSection];

        self.navigationItem.backBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Back") style:UIBarButtonItemStylePlain target:self action:@selector(backPressed)];
        _privacyRuleDisposable = [[SMetaDisposable alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [_actionHandle reset];
    [_privacyRuleDisposable dispose];
    [_progressWindow dismiss:false];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [_tabIconItem setIsOn:TGAppDelegateInstance.showCallsTab animated:false];
}

#pragma mark -

- (void)backPressed
{
    [self.navigationController popViewControllerAnimated:true];
}

- (void)privacySettingsPressed
{
    TGPrivacyRule *cachedRule = [TGPrivacySignals cachedRuleForKey:TGPrivacyRuleKeyCalls];
    if (cachedRule != nil)
    {
        [self openPrivacyRule:cachedRule];
        return;
    }
    if (_progressWindow != nil)
        return;
    _progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [_progressWindow show:true];
    __weak TGCallSettingsController *weakSelf = self;
    [_privacyRuleDisposable setDisposable:[[[TGPrivacySignals ruleForKey:TGPrivacyRuleKeyCalls] deliverOn:[SQueue mainQueue]] startWithNext:^(TGPrivacyRule *rule)
    {
        __strong TGCallSettingsController *strongSelf = weakSelf;
        [strongSelf hideProgress];
        [strongSelf openPrivacyRule:rule];
    } error:^(__unused id error)
    {
        [weakSelf hideProgress];
        [TGPrivacyInterface presentSaveError];
    } completed:nil]];
}

- (void)hideProgress
{
    [_progressWindow dismiss:true];
    _progressWindow = nil;
}

- (void)openPrivacyRule:(TGPrivacyRule *)rule
{
    [self.navigationController pushViewController:[[TGPrivacyRuleController alloc] initWithKey:TGPrivacyRuleKeyCalls rule:rule] animated:true];
}

- (void)recentCallsPressed
{
    [self.navigationController pushViewController:[[TGRecentCallsController alloc] initWithController:TGAppDelegateInstance.rootController.callsController] animated:true];
}

- (void)useLessDataPressed
{
    __weak TGCallSettingsController *weakSelf = self;
    TGCallDataSettingsController *controller = [[TGCallDataSettingsController alloc] init];
    controller.onModeChanged = ^(int mode)
    {
        __strong TGCallSettingsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            strongSelf->_useLessDataItem.variant = [strongSelf labelForDataMode:mode];
    };
    [self.navigationController pushViewController:controller animated:true];
}

- (void)actionStageActionRequested:(NSString *)action options:(id)options
{
    if ([action isEqualToString:@"switchItemChanged"])
    {
        TGSwitchCollectionItem *switchItem = options[@"item"];
        
        if (switchItem == _tabIconItem)
        {
            TGAppDelegateInstance.showCallsTab = switchItem.isOn;
            [TGAppDelegateInstance saveSettings];
        }
    }
}

- (NSString *)labelForDataMode:(int)dataMode
{
    switch (dataMode)
    {
        case 1:
            return TGLocalized(@"CallSettings.OnMobile");
            
        case 2:
            return TGLocalized(@"CallSettings.Always");
            
        default:
            return TGLocalized(@"CallSettings.Never");
    }
}

@end
