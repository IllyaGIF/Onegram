#import "TGGlobalAutoDeleteController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGLocalization.h"
#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "TGPrivacySignals.h"
#import "TGPrivacyInterface.h"
#import "TGPrivacyPeersPickerController.h"
#import "TGPeerAutoDeleteController.h"
#import "TGPeerSettingsSignals.h"
#import "TGPickerSheet.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGCheckCollectionItem.h"
#import "TGButtonCollectionItem.h"

static const int32_t TGGlobalAutoDeleteDay = 24 * 60 * 60;

static NSArray *TGGlobalAutoDeleteStandardPeriods(void)
{
    return @[@0, @(TGGlobalAutoDeleteDay), @(TGGlobalAutoDeleteDay * 7), @(TGGlobalAutoDeleteDay * 31)];
}

static NSArray *TGGlobalAutoDeleteCustomPeriods(void)
{
    NSMutableArray *periods = [[NSMutableArray alloc] init];
    for (int32_t days = 1; days <= 6; days++)
        [periods addObject:@(TGGlobalAutoDeleteDay * days)];
    for (int32_t weeks = 1; weeks <= 3; weeks++)
        [periods addObject:@(TGGlobalAutoDeleteDay * 7 * weeks)];
    for (int32_t months = 1; months <= 6; months++)
        [periods addObject:@(TGGlobalAutoDeleteDay * 31 * months)];
    [periods addObject:@(TGGlobalAutoDeleteDay * 365)];
    return periods;
}

@interface TGGlobalAutoDeleteController ()
{
    int32_t _period;
    int32_t _customPeriod;
    NSArray *_displayedPeriods;
    TGButtonCollectionItem *_customItem;
    TGPickerSheet *_pickerSheet;
    SMetaDisposable *_saveDisposable;
    SMetaDisposable *_applyDisposable;
}

@end

@implementation TGGlobalAutoDeleteController

+ (NSString *)summaryForPeriod:(int32_t)period
{
    return period <= 0 ? TGLocalized(@"Autoremove.OptionOff") : [TGPeerAutoDeleteController stringForPeriod:period];
}

+ (NSString *)delayStringForPeriod:(int32_t)period
{
    if (period == TGGlobalAutoDeleteDay * 7)
        return TGLocalized(@"GlobalAutodeleteSettings.DelayOneWeek");
    return [TGPeerAutoDeleteController stringForPeriod:period];
}

- (instancetype)initWithPeriod:(int32_t)period
{
    self = [super init];
    if (self != nil)
    {
        _period = period;
        _customPeriod = [TGGlobalAutoDeleteStandardPeriods() containsObject:@(period)] ? 0 : period;
        _saveDisposable = [[SMetaDisposable alloc] init];
        _applyDisposable = [[SMetaDisposable alloc] init];
        self.title = TGLocalized(@"GlobalAutodeleteSettings.Title");
        [self rebuild];
    }
    return self;
}

- (void)dealloc
{
    [_applyDisposable dispose];
}

- (void)rebuild
{
    while (self.menuSections.sections.count != 0)
        [self.menuSections deleteSection:0];

    NSMutableArray *periods = [[NSMutableArray alloc] initWithArray:TGGlobalAutoDeleteStandardPeriods()];
    if (_customPeriod != 0)
    {
        [periods addObject:@(_customPeriod)];
        [periods sortUsingSelector:@selector(compare:)];
    }
    _displayedPeriods = periods;

    NSMutableArray *items = [[NSMutableArray alloc] init];
    [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"GlobalAutodeleteSettings.OptionsHeader")]];
    for (NSNumber *period in periods)
    {
        NSString *title = period.intValue == 0 ? TGLocalized(@"Autoremove.OptionOff") : [[NSString alloc] initWithFormat:TGLocalized(@"GlobalAutodeleteSettings.OptionTitle"), [TGGlobalAutoDeleteController delayStringForPeriod:period.intValue]];
        TGCheckCollectionItem *item = [[TGCheckCollectionItem alloc] initWithTitle:title action:@selector(periodPressed:)];
        item.alignToRight = true;
        item.deselectAutomatically = true;
        item.isChecked = period.intValue == _period;
        [items addObject:item];
    }
    _customItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"GlobalAutodeleteSettings.SetCustomTime") action:@selector(customPressed)];
    _customItem.deselectAutomatically = true;
    [items addObject:_customItem];
    [items addObject:[self infoItem]];

    TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
    section.insets = UIEdgeInsetsMake(32.0f, 0.0f, 32.0f, 0.0f);
    [self.menuSections addSection:section];
    [self.collectionView reloadData];
}

- (TGCommentCollectionItem *)infoItem
{
    if (_period == 0)
        return [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"GlobalAutodeleteSettings.InfoDisabled")];
    TGCommentCollectionItem *item = [[TGCommentCollectionItem alloc] initWithFormattedText:[[NSString alloc] initWithFormat:TGLocalized(@"GlobalAutodeleteSettings.InfoEnabled"), [TGGlobalAutoDeleteController delayStringForPeriod:_period]]];
    __weak TGGlobalAutoDeleteController *weakSelf = self;
    item.action = ^
    {
        __strong TGGlobalAutoDeleteController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf applyToExistingChatsPressed];
    };
    return item;
}

- (void)periodPressed:(TGCheckCollectionItem *)item
{
    NSUInteger index = [((TGCollectionMenuSection *)self.menuSections.sections[0]).items indexOfObject:item];
    if (index == NSNotFound || index == 0 || index > _displayedPeriods.count)
        return;
    [self requestPeriod:[_displayedPeriods[index - 1] intValue]];
}

- (void)customPressed
{
    NSArray *periods = TGGlobalAutoDeleteCustomPeriods();
    NSUInteger selectedIndex = [periods indexOfObject:@(_period)];
    __weak TGGlobalAutoDeleteController *weakSelf = self;
    _pickerSheet = [[TGPickerSheet alloc] initWithItems:periods selectedIndex:selectedIndex == NSNotFound ? 0 : selectedIndex action:^(NSNumber *period)
    {
        __strong TGGlobalAutoDeleteController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf requestPeriod:period.intValue];
    }];
    if (TGIsPad() && _customItem.boundView != nil)
        [_pickerSheet showFromRect:_customItem.boundView.bounds inView:_customItem.boundView];
    else
        [_pickerSheet show];
}

- (void)requestPeriod:(int32_t)period
{
    if (period == _period)
        return;
    if (period == 0 || _period != 0)
    {
        [self applyPeriod:period];
        return;
    }
    __weak TGGlobalAutoDeleteController *weakSelf = self;
    NSString *text = [[NSString alloc] initWithFormat:TGLocalized(@"GlobalAutodeleteSettings.SetConfirmText"), [TGGlobalAutoDeleteController delayStringForPeriod:period]];
    [TGPrivacyInterface confirmWithTitle:TGLocalized(@"GlobalAutodeleteSettings.SetConfirmTitle") text:text action:TGLocalized(@"GlobalAutodeleteSettings.SetConfirmAction") destructive:false completion:^
    {
        __strong TGGlobalAutoDeleteController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf applyPeriod:period];
    }];
}

- (void)displayPeriod:(int32_t)period
{
    _period = period;
    if (![TGGlobalAutoDeleteStandardPeriods() containsObject:@(period)])
        _customPeriod = period;
    [self rebuild];
    if (_periodChanged != nil)
        _periodChanged(period);
}

- (void)applyPeriod:(int32_t)period
{
    int32_t previousPeriod = _period;
    [self displayPeriod:period];
    __weak TGGlobalAutoDeleteController *weakSelf = self;
    [_saveDisposable setDisposable:[[[TGPrivacySignals setDefaultAutoDeletePeriod:period] deliverOn:[SQueue mainQueue]] startWithNext:^(__unused id next)
    {
        if (weakSelf == nil)
            return;
        NSString *notice = period == 0 ? TGLocalized(@"GlobalAutodeleteSettings.SetConfirmToastDisabled") : [[NSString alloc] initWithFormat:TGLocalized(@"GlobalAutodeleteSettings.SetConfirmToastEnabled"), [TGGlobalAutoDeleteController delayStringForPeriod:period]];
        [TGPrivacyInterface presentNotice:notice];
    } error:^(__unused id error)
    {
        __strong TGGlobalAutoDeleteController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf displayPeriod:previousPeriod];
        [TGPrivacyInterface presentSaveError];
    } completed:nil]];
}

+ (bool)canManageAutoDeleteForPeerId:(int64_t)peerId
{
    if (TGPeerIdIsUser(peerId))
    {
        TGUser *user = [TGDatabaseInstance() loadUser:peerId];
        return user != nil && peerId != TGTelegraphInstance.clientUserId && user.kind != TGUserKindBot && user.kind != TGUserKindSmartBot;
    }
    TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:peerId];
    if (conversation == nil || conversation.leftChat || conversation.kickedFromChat || conversation.isDeactivated)
        return false;
    if (TGPeerIdIsChannel(peerId))
        return conversation.channelRole == TGChannelRoleCreator || conversation.channelAdminRights.canChangeInfo;
    return conversation.chatIsAdmin || conversation.isCreator || conversation.isAdmin;
}

- (void)applyToExistingChatsPressed
{
    int32_t period = _period;
    if (period == 0)
        return;
    NSString *periodString = [TGPeerAutoDeleteController stringForPeriod:period];
    TGPrivacyPeersPickerController *picker = [[TGPrivacyPeersPickerController alloc] initWithTitle:TGLocalized(@"GlobalAutodeleteSettings.ApplyChatsTitle") placeholder:[[NSString alloc] initWithFormat:TGLocalized(@"GlobalAutodeleteSettings.ApplyChatsPlaceholder"), periodString] peerIds:nil categories:TGPrivacyPeersCategoryNone selectedCategories:TGPrivacyPeersCategoryNone];
    picker.requiresSelection = true;
    picker.peerFilter = ^bool(int64_t peerId)
    {
        return [TGGlobalAutoDeleteController canManageAutoDeleteForPeerId:peerId];
    };
    __weak TGGlobalAutoDeleteController *weakSelf = self;
    picker.completion = ^(NSArray *peerIds, __unused int32_t selectedCategories)
    {
        __strong TGGlobalAutoDeleteController *strongSelf = weakSelf;
        if (strongSelf != nil && peerIds.count != 0)
            [strongSelf applyPeriod:period toPeerIds:peerIds];
    };
    [self.navigationController pushViewController:picker animated:true];
}

+ (int64_t)accessHashForPeerId:(int64_t)peerId
{
    if (TGPeerIdIsUser(peerId))
        return [TGDatabaseInstance() loadUser:peerId].phoneNumberHash;
    return [TGDatabaseInstance() loadConversationWithId:peerId].accessHash;
}

- (void)applyPeriod:(int32_t)period toPeerIds:(NSArray *)peerIds
{
    __block bool failed = false;
    SSignal *signal = [SSignal complete];
    for (NSNumber *peerId in peerIds)
    {
        SSignal *request = [[TGPeerSettingsSignals updateHistoryTtl:period peerId:peerId.longLongValue accessHash:[TGGlobalAutoDeleteController accessHashForPeerId:peerId.longLongValue]] catch:^SSignal *(__unused id error)
        {
            failed = true;
            return [SSignal complete];
        }];
        signal = [signal then:request];
    }
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow show:true];
    NSString *subject = [effectiveLocalization() getPluralized:@"GlobalAutodeleteSettings.ApplyChatsSubject" count:(int32_t)peerIds.count];
    NSString *notice = [[NSString alloc] initWithFormat:TGLocalized(@"GlobalAutodeleteSettings.ApplyChatsToast"), [TGPeerAutoDeleteController stringForPeriod:period], subject];
    [_applyDisposable setDisposable:[[[signal deliverOn:[SQueue mainQueue]] onDispose:^
    {
        TGDispatchOnMainThread(^
        {
            [progressWindow dismiss:true];
        });
    }] startWithNext:nil error:nil completed:^
    {
        if (failed)
            [TGPrivacyInterface presentSaveError];
        else
            [TGPrivacyInterface presentNotice:notice];
    }]];
}

@end
