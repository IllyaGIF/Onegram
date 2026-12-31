#import "TGBusinessHoursController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGBusinessDayController.h"
#import "TGBusinessDayDraft.h"
#import "TGBusinessInfo.h"
#import "TGBusinessTimezoneController.h"
#import "TGBusinessTimezones.h"
#import "TGCommentCollectionItem.h"
#import "TGCustomAlertView.h"
#import "TGDialogFilterSignals.h"
#import "TGHeaderCollectionItem.h"
#import "TGProfileSignals.h"
#import "TGSwitchCollectionItem.h"
#import "TGVariantCollectionItem.h"

static const NSTimeInterval TGBusinessHoursSwitchAnimationDuration = 0.3;

@interface TGBusinessHoursController ()
{
    TGBusinessWorkHours *_initialWorkHours;
    bool _showsHours;
    NSArray *_week;
    NSString *_timezoneId;
    TGCollectionMenuSection *_mainSection;
    TGCollectionMenuSection *_daysSection;
    TGCollectionMenuSection *_timezoneSection;
    SMetaDisposable *_saveDisposable;
    id<SDisposable> _timezonesDisposable;
}

@end

@implementation TGBusinessHoursController

- (instancetype)initWithWorkHours:(TGBusinessWorkHours *)workHours
{
    self = [super init];
    if (self != nil)
    {
        _initialWorkHours = workHours;
        _showsHours = workHours != nil;
        _saveDisposable = [[SMetaDisposable alloc] init];
        [self resetDays];
        
        [self setTitleText:TGLocalized(@"BusinessHoursSetup.Title")];
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)]];
        
        _mainSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        UIEdgeInsets insets = _mainSection.insets;
        insets.top = 32.0f;
        _mainSection.insets = insets;
        _daysSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        _timezoneSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        [self.menuSections addSection:_mainSection];
        [self.menuSections addSection:_daysSection];
        [self.menuSections addSection:_timezoneSection];
        [self rebuildSections];
        
        __weak TGBusinessHoursController *weakSelf = self;
        _timezonesDisposable = [[[TGBusinessTimezones updates] deliverOn:[SQueue mainQueue]] startWithNext:^(__unused id next)
        {
            __strong TGBusinessHoursController *strongSelf = weakSelf;
            [strongSelf reloadSections];
        }];
        [TGBusinessTimezones refreshIfNeeded];
    }
    return self;
}

- (void)dealloc
{
    [_timezonesDisposable dispose];
}

- (void)resetDays
{
    _week = _initialWorkHours == nil ? [TGBusinessDayDraft alwaysOpenWeek] : [TGBusinessDayDraft weekWithWorkHours:_initialWorkHours];
    _timezoneId = _initialWorkHours.timezoneId.length == 0 ? [[NSTimeZone localTimeZone] name] : _initialWorkHours.timezoneId;
}

- (void)reloadSections
{
    [self rebuildSections];
    [self.collectionView reloadData];
}

- (void)reloadSectionsAfterSwitchAnimation
{
    __weak TGBusinessHoursController *weakSelf = self;
    TGDispatchAfter(TGBusinessHoursSwitchAnimationDuration, dispatch_get_main_queue(), ^
    {
        __strong TGBusinessHoursController *strongSelf = weakSelf;
        [strongSelf reloadSections];
    });
}

- (void)rebuildSections
{
    __weak TGBusinessHoursController *weakSelf = self;
    TGSwitchCollectionItem *mainItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"BusinessHoursSetup.MainToggle") isOn:_showsHours];
    mainItem.toggled = ^(bool value, __unused TGSwitchCollectionItem *item)
    {
        __strong TGBusinessHoursController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_showsHours = value;
        [strongSelf reloadSectionsAfterSwitchAnimation];
    };
    [_mainSection replaceItems:@[mainItem, [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"BusinessHoursSetup.Text")]]];
    
    if (!_showsHours)
    {
        [_daysSection replaceItems:@[]];
        [_timezoneSection replaceItems:@[]];
        return;
    }
    
    NSMutableArray *dayItems = [[NSMutableArray alloc] init];
    [dayItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"BusinessHoursSetup.DaysSectionTitle")]];
    NSArray *weekdayTitles = [TGBusinessDayDraft weekdayTitles];
    for (NSUInteger day = 0; day < _week.count; day++)
        [dayItems addObject:[self itemForDay:day title:weekdayTitles[day]]];
    [_daysSection replaceItems:dayItems];
    
    NSString *timezoneTitle = [[NSString alloc] initWithFormat:@"%@, %@", [TGBusinessTimezones titleForTimezoneId:_timezoneId], [TGBusinessTimezones offsetTitleForTimezoneId:_timezoneId]];
    [_timezoneSection replaceItems:@[[[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"BusinessHoursSetup.TimeZone") variant:timezoneTitle action:@selector(timezonePressed)]]];
}

- (TGSwitchCollectionItem *)itemForDay:(NSUInteger)day title:(NSString *)title
{
    TGBusinessDayDraft *draft = _week[day];
    TGSwitchCollectionItem *item = [[TGSwitchCollectionItem alloc] initWithTitle:title isOn:draft.isOpen];
    item.descriptionText = [draft summary];
    __weak TGBusinessHoursController *weakSelf = self;
    item.toggled = ^(bool value, __unused TGSwitchCollectionItem *switchItem)
    {
        __strong TGBusinessHoursController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        TGBusinessDayDraft *updatedDraft = [[TGBusinessDayDraft alloc] init];
        updatedDraft.isOpen = value;
        [strongSelf setDraft:updatedDraft forDay:day];
        [strongSelf reloadSectionsAfterSwitchAnimation];
    };
    item.selected = ^(__unused TGSwitchCollectionItem *switchItem)
    {
        __strong TGBusinessHoursController *strongSelf = weakSelf;
        [strongSelf openDay:day title:title];
    };
    return item;
}

- (void)setDraft:(TGBusinessDayDraft *)draft forDay:(NSUInteger)day
{
    NSMutableArray *week = [[NSMutableArray alloc] initWithArray:_week];
    [week replaceObjectAtIndex:day withObject:draft];
    _week = week;
}

- (void)openDay:(NSUInteger)day title:(NSString *)title
{
    TGBusinessDayController *controller = [[TGBusinessDayController alloc] initWithTitle:title draft:_week[day]];
    __weak TGBusinessHoursController *weakSelf = self;
    controller.draftChanged = ^(TGBusinessDayDraft *draft)
    {
        __strong TGBusinessHoursController *strongSelf = weakSelf;
        [strongSelf setDraft:draft forDay:day];
        [strongSelf reloadSections];
    };
    [self.navigationController pushViewController:controller animated:true];
}

- (void)timezonePressed
{
    TGBusinessTimezoneController *controller = [[TGBusinessTimezoneController alloc] initWithTimezoneId:_timezoneId];
    __weak TGBusinessHoursController *weakSelf = self;
    controller.timezoneSelected = ^(NSString *timezoneId)
    {
        __strong TGBusinessHoursController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_timezoneId = timezoneId;
        [strongSelf reloadSections];
    };
    [self.navigationController pushViewController:controller animated:true];
}

- (void)donePressed
{
    if (_showsHours && [TGBusinessDayDraft overlappingDaysInWeek:_week].count != 0)
    {
        __weak TGBusinessHoursController *weakSelf = self;
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"BusinessHoursSetup.ErrorIntersectingDays.Text") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"BusinessHoursSetup.ErrorIntersectingDays.ResetAction") completionBlock:^(bool okButtonPressed)
        {
            __strong TGBusinessHoursController *strongSelf = weakSelf;
            if (!okButtonPressed || strongSelf == nil)
                return;
            [strongSelf resetDays];
            [strongSelf reloadSections];
        }];
        return;
    }
    
    TGBusinessWorkHours *workHours = _showsHours ? [TGBusinessDayDraft workHoursWithWeek:_week timezoneId:_timezoneId] : nil;
    if (workHours == _initialWorkHours || [workHours isEqual:_initialWorkHours])
    {
        [self.navigationController popViewControllerAnimated:true];
        return;
    }
    if (workHours != nil && ![TGDialogFilterSignals hasPremium])
    {
        [self presentPremiumRequirement];
        return;
    }
    [self saveWorkHours:workHours];
}

- (void)presentPremiumRequirement
{
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"BusinessHoursSetup.Title") message:TGLocalized(@"CopyProtection.PremiumRequired") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

- (void)saveWorkHours:(TGBusinessWorkHours *)workHours
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.2];
    __weak TGBusinessHoursController *weakSelf = self;
    [_saveDisposable setDisposable:[[[TGProfileSignals updateWorkHours:workHours] deliverOn:[SQueue mainQueue]] startWithNext:^(__unused id next)
    {
        [progressWindow dismiss:true];
        __strong TGBusinessHoursController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if (strongSelf->_workHoursChanged != nil)
            strongSelf->_workHoursChanged(workHours);
        [strongSelf.navigationController popViewControllerAnimated:true];
    } error:^(__unused id error)
    {
        [progressWindow dismiss:true];
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

@end
