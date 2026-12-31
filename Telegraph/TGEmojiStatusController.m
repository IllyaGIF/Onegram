#import "TGEmojiStatusController.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGCustomActionSheet.h"
#import "TGCustomAlertView.h"
#import "TGCustomEmojiKeyboardView.h"
#import "TGDatabase.h"
#import "TGEmojiStatusSignals.h"
#import "TGNoticeToast.h"
#import "TGPresentation.h"
#import "TGPrivacyInterface.h"
#import "TGScheduleMessagePickerView.h"
#import "TGTelegramNetworking.h"
#import "TGTelegraph.h"

static const int32_t TGEmojiStatusHour = 60 * 60;
static const int32_t TGEmojiStatusDay = 24 * 60 * 60;

@interface TGEmojiStatusController ()
{
    TGCustomEmojiKeyboardView *_keyboardView;
    SMetaDisposable *_suggestedDisposable;
    SMetaDisposable *_collectiblesDisposable;
    SMetaDisposable *_applyDisposable;
    bool _applying;
}

@end

@implementation TGEmojiStatusController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.title = TGLocalized(@"PeerInfo.Permissions.EmojiStatus");
        _suggestedDisposable = [[SMetaDisposable alloc] init];
        _collectiblesDisposable = [[SMetaDisposable alloc] init];
        _applyDisposable = [[SMetaDisposable alloc] init];
        if ([self currentUser].emojiStatusId != 0)
            [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"PeerAppearance.EmojiRemove") style:UIBarButtonItemStylePlain target:self action:@selector(removePressed)]];
    }
    return self;
}

- (void)dealloc
{
    [_suggestedDisposable dispose];
    [_collectiblesDisposable dispose];
    [_applyDisposable dispose];
}

- (TGUser *)currentUser
{
    return [TGDatabaseInstance() loadUser:TGTelegraphInstance.clientUserId];
}

- (void)loadView
{
    [super loadView];

    TGPresentation *presentation = TGPresentation.current;
    self.view.backgroundColor = presentation.pallete.backgroundColor;

    _keyboardView = [[TGCustomEmojiKeyboardView alloc] initWithFrame:self.view.bounds];
    _keyboardView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _keyboardView.groupsKind = TGEmojiGroupsKindStatus;
    _keyboardView.hidesHint = true;
    _keyboardView.hintText = [self hintText];
    _keyboardView.featuredTitle = TGLocalized(@"PeerAppearance.DefaultStatuses");
    _keyboardView.collectibleTitle = TGLocalized(@"EmojiInput.SectionTitleCollectibles");
    _keyboardView.presentation = presentation;
    __weak TGEmojiStatusController *weakSelf = self;
    _keyboardView.itemSelected = ^(TGCustomEmojiItem *item, __unused UIImage *image)
    {
        __strong TGEmojiStatusController *strongSelf = weakSelf;
        [strongSelf itemSelected:item];
    };
    _keyboardView.itemLongPressed = ^(TGCustomEmojiItem *item)
    {
        __strong TGEmojiStatusController *strongSelf = weakSelf;
        [strongSelf presentTimeoutsForItem:item];
    };
    [self.view addSubview:_keyboardView];
    [self controllerInsetUpdated:UIEdgeInsetsZero];
    [_keyboardView loadIfNeeded];

    [_suggestedDisposable setDisposable:[[[TGEmojiStatusSignals suggestedStatusItems] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *items)
    {
        __strong TGEmojiStatusController *strongSelf = weakSelf;
        if (strongSelf != nil)
            strongSelf->_keyboardView.featuredItems = items;
    }]];
    [_collectiblesDisposable setDisposable:[[[TGEmojiStatusSignals collectibleStatusItems] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *items)
    {
        __strong TGEmojiStatusController *strongSelf = weakSelf;
        if (strongSelf != nil)
            strongSelf->_keyboardView.collectibleItems = items;
    }]];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    _keyboardView.contentInset = self.controllerInset;
}

- (int32_t)currentTime
{
    return (int32_t)[[TGTelegramNetworking instance] approximateRemoteTime];
}

- (NSString *)hintText
{
    TGUser *user = [self currentUser];
    if (user.emojiStatusId == 0 || user.emojiStatusUntil == 0)
        return TGLocalized(@"PeerStatusSetup.NoTimerTitle");
    int32_t remainingMinutes = MAX(1, (user.emojiStatusUntil - [self currentTime] + 59) / 60);
    if (remainingMinutes < 60)
        return [effectiveLocalization() getPluralized:@"PeerStatusExpiration.Minutes" count:remainingMinutes];
    if (remainingMinutes < 24 * 60)
        return [effectiveLocalization() getPluralized:@"PeerStatusExpiration.Hours" count:(remainingMinutes + 30) / 60];
    NSString *date = [[NSString alloc] initWithFormat:@"%@, %@", [TGScheduleMessagePickerView dayTitleForDate:user.emojiStatusUntil], [TGDateUtils stringForShortTime:user.emojiStatusUntil]];
    return [[NSString alloc] initWithFormat:TGLocalized(@"PeerStatusExpiration.AtDate"), date];
}

- (void)itemSelected:(TGCustomEmojiItem *)item
{
    TGUser *user = [self currentUser];
    int64_t collectibleId = [item isKindOfClass:[TGCollectibleEmojiItem class]] ? ((TGCollectibleEmojiItem *)item).collectibleId : 0;
    if (user.emojiStatusId == item.documentId && user.emojiStatusCollectibleId == collectibleId)
        [self removePressed];
    else
        [self applyItem:item until:0];
}

- (void)removePressed
{
    [self applyDocumentId:0 collectibleId:0 until:0];
}

- (void)presentTimeoutsForItem:(TGCustomEmojiItem *)item
{
    if (_applying)
        return;
    [self.view endEditing:true];
    NSArray *timeouts = @[@(TGEmojiStatusHour), @(2 * TGEmojiStatusHour), @(8 * TGEmojiStatusHour), @(2 * TGEmojiStatusDay)];
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    for (NSNumber *timeout in timeouts)
    {
        int32_t value = [timeout intValue];
        NSString *title = value < TGEmojiStatusDay ? [effectiveLocalization() getPluralized:@"SetTimeoutFor.Hours" count:value / TGEmojiStatusHour] : [effectiveLocalization() getPluralized:@"SetTimeoutFor.Days" count:value / TGEmojiStatusDay];
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:title action:[timeout stringValue]]];
    }
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"EmojiStatusSetup.TimerOther") action:@"other"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(TGEmojiStatusController *controller, NSString *action)
    {
        if ([action isEqualToString:@"other"])
            [controller presentDeadlinePickerForItem:item];
        else if ([action intValue] > 0)
            [controller applyItem:item until:[controller currentTime] + [action intValue]];
    } target:self] showInView:self.view];
}

- (void)presentDeadlinePickerForItem:(TGCustomEmojiItem *)item
{
    UIView *containerView = self.navigationController.view ?: self.view;
    __weak TGEmojiStatusController *weakSelf = self;
    [TGScheduleMessagePickerView presentDeadlineInView:containerView title:TGLocalized(@"EmojiStatusSetup.SetUntil") completion:^(int32_t date)
    {
        __strong TGEmojiStatusController *strongSelf = weakSelf;
        if (date > [strongSelf currentTime])
            [strongSelf applyItem:item until:date];
    }];
}

- (void)applyItem:(TGCustomEmojiItem *)item until:(int32_t)until
{
    if (![item isKindOfClass:[TGCollectibleEmojiItem class]])
    {
        [self applyDocumentId:item.documentId collectibleId:0 until:until];
        return;
    }
    TGCollectibleEmojiItem *collectible = (TGCollectibleEmojiItem *)item;
    __weak TGEmojiStatusController *weakSelf = self;
    NSString *title = [[NSString alloc] initWithFormat:TGLocalized(@"Gift.Wear.Wear"), collectible.title ?: @""];
    [TGPrivacyInterface confirmWithTitle:title text:TGLocalized(@"Gift.Wear.Badge.Text") action:TGLocalized(@"Gift.Wear.Start") destructive:false completion:^
    {
        __strong TGEmojiStatusController *strongSelf = weakSelf;
        [strongSelf applyDocumentId:collectible.documentId collectibleId:collectible.collectibleId until:until];
    }];
}

- (void)applyDocumentId:(int64_t)documentId collectibleId:(int64_t)collectibleId until:(int32_t)until
{
    if (_applying)
        return;
    _applying = true;
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.1];
    __weak TGEmojiStatusController *weakSelf = self;
    [_applyDisposable setDisposable:[[[[TGEmojiStatusSignals setStatusWithDocumentId:documentId collectibleId:collectibleId until:until peerId:TGTelegraphInstance.clientUserId] deliverOn:[SQueue mainQueue]] onDispose:^
    {
        TGDispatchOnMainThread(^
        {
            [progressWindow dismiss:true];
        });
    }] startWithNext:nil error:^(id error)
    {
        __strong TGEmojiStatusController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_applying = false;
        NSString *errorType = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
        if ([errorType hasPrefix:@"PREMIUM"])
            [TGPrivacyInterface openPremiumInformation];
        else
            [TGPrivacyInterface presentSaveError];
    } completed:^
    {
        __strong TGEmojiStatusController *strongSelf = weakSelf;
        [strongSelf finishApplying];
    }]];
}

- (void)finishApplying
{
    _applying = false;
    UINavigationController *navigationController = self.navigationController;
    [navigationController popViewControllerAnimated:true];
    [TGNoticeToast presentText:TGLocalized(@"EmojiStatus.AppliedText") controller:navigationController.topViewController];
}

@end
