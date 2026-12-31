#import "TGReactionNotificationsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAlertSoundController.h"
#import "TGCustomActionSheet.h"
#import "TGCustomAlertView.h"
#import "TGExtendedNotificationSignals.h"
#import "TGHeaderCollectionItem.h"
#import "TGSwitchCollectionItem.h"
#import "TGVariantCollectionItem.h"

@interface TGReactionNotificationsController () <TGAlertSoundControllerDelegate>
{
    TGReactionNotificationSettings *_settings;
    TGCollectionMenuSection *_categoriesSection;
    TGCollectionMenuSection *_optionsSection;
    SMetaDisposable *_settingsDisposable;
    SMetaDisposable *_updateDisposable;
}

@end

@implementation TGReactionNotificationsController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _settingsDisposable = [[SMetaDisposable alloc] init];
        _updateDisposable = [[SMetaDisposable alloc] init];
        [self setTitleText:TGLocalized(@"Notifications.Reactions.Title")];
        
        _categoriesSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        UIEdgeInsets insets = _categoriesSection.insets;
        insets.top = 32.0f;
        _categoriesSection.insets = insets;
        _optionsSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        [self.menuSections addSection:_categoriesSection];
        [self.menuSections addSection:_optionsSection];
        [self rebuildSections];
        
        __weak TGReactionNotificationsController *weakSelf = self;
        [_settingsDisposable setDisposable:[[[TGExtendedNotificationSignals reactionSettings] deliverOn:[SQueue mainQueue]] startWithNext:^(TGReactionNotificationSettings *settings)
        {
            __strong TGReactionNotificationsController *strongSelf = weakSelf;
            if (strongSelf != nil)
            {
                strongSelf->_settings = settings;
                [strongSelf reloadSections];
            }
        }]];
    }
    return self;
}

- (void)dealloc
{
    [_settingsDisposable dispose];
}

- (void)reloadSections
{
    [self rebuildSections];
    [self.collectionView reloadData];
}

- (void)rebuildSections
{
    [_categoriesSection replaceItems:@[
        [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"Notifications.Reactions.SettingsHeader")],
        [self categoryItemForStories:false],
        [self categoryItemForStories:true]
    ]];
    
    if (_settings == nil || (_settings.messagesSource == TGReactionNotificationsNobody && _settings.storiesSource == TGReactionNotificationsNobody))
    {
        [_optionsSection replaceItems:@[]];
        return;
    }
    
    __weak TGReactionNotificationsController *weakSelf = self;
    TGSwitchCollectionItem *senderItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"Notifications.Stories.DisplayName") isOn:_settings.showSender];
    senderItem.toggled = ^(bool value, __unused TGSwitchCollectionItem *item)
    {
        __strong TGReactionNotificationsController *strongSelf = weakSelf;
        [strongSelf updateSettings:^(TGReactionNotificationSettings *settings)
        {
            settings.showSender = value;
        }];
    };
    int soundId = _settings.soundId == nil || _settings.soundId.intValue == 1 ? 100 : _settings.soundId.intValue;
    TGVariantCollectionItem *soundItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"Notifications.MessageNotificationsSound") variant:[TGAlertSoundController soundNameFromId:soundId] action:@selector(soundPressed)];
    soundItem.deselectAutomatically = TGIsPad();
    [_optionsSection replaceItems:@[
        [[TGHeaderCollectionItem alloc] initWithTitle:[TGLocalized(@"Notifications.Options") uppercaseString]],
        senderItem,
        soundItem
    ]];
}

- (TGSwitchCollectionItem *)categoryItemForStories:(bool)stories
{
    TGReactionNotificationsSource source = stories ? _settings.storiesSource : _settings.messagesSource;
    TGSwitchCollectionItem *item = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(stories ? @"Notifications.Reactions.ItemStories" : @"Notifications.Reactions.ItemMessages") isOn:source != TGReactionNotificationsNobody];
    item.isEnabled = _settings != nil;
    if (source != TGReactionNotificationsNobody)
        item.descriptionText = TGLocalized(source == TGReactionNotificationsEveryone ? @"Notifications.Reactions.SubtitleEveryone" : @"Notifications.Reactions.SubtitleContacts");
    
    __weak TGReactionNotificationsController *weakSelf = self;
    item.toggled = ^(bool value, __unused TGSwitchCollectionItem *switchItem)
    {
        __strong TGReactionNotificationsController *strongSelf = weakSelf;
        [strongSelf setSource:value ? TGReactionNotificationsContacts : TGReactionNotificationsNobody forStories:stories];
    };
    item.selected = ^(__unused TGSwitchCollectionItem *switchItem)
    {
        __strong TGReactionNotificationsController *strongSelf = weakSelf;
        [strongSelf presentSourcesForStories:stories];
    };
    return item;
}

- (void)setSource:(TGReactionNotificationsSource)source forStories:(bool)stories
{
    [self updateSettings:^(TGReactionNotificationSettings *settings)
    {
        if (stories)
            settings.storiesSource = source;
        else
            settings.messagesSource = source;
    }];
    __weak TGReactionNotificationsController *weakSelf = self;
    TGDispatchAfter(0.3, dispatch_get_main_queue(), ^
    {
        __strong TGReactionNotificationsController *strongSelf = weakSelf;
        [strongSelf reloadSections];
    });
}

- (void)updateSettings:(void (^)(TGReactionNotificationSettings *))change
{
    if (_settings == nil)
        return;
    [_settingsDisposable setDisposable:nil];
    TGReactionNotificationSettings *settings = [_settings copy];
    change(settings);
    _settings = settings;
    __weak TGReactionNotificationsController *weakSelf = self;
    [_updateDisposable setDisposable:[[[TGExtendedNotificationSignals updateReactionSettings:settings] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:^
    {
        __strong TGReactionNotificationsController *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf.summaryChanged != nil)
            strongSelf.summaryChanged();
    }]];
}

- (void)presentSourcesForStories:(bool)stories
{
    if (_settings == nil)
        return;
    NSArray *actions = @[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Notifications.Reactions.SheetValueEveryone") action:@"everyone"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Notifications.Reactions.SheetValueContacts") action:@"contacts"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
    ];
    NSString *title = TGLocalized(stories ? @"Notifications.Reactions.SheetTitleStories" : @"Notifications.Reactions.SheetTitleMessages");
    [[[TGCustomActionSheet alloc] initWithTitle:title actions:actions actionBlock:^(TGReactionNotificationsController *controller, NSString *action)
    {
        if ([action isEqualToString:@"everyone"])
            [controller setSource:TGReactionNotificationsEveryone forStories:stories];
        else if ([action isEqualToString:@"contacts"])
            [controller setSource:TGReactionNotificationsContacts forStories:stories];
    } target:self] showInView:self.view];
}

- (void)soundPressed
{
    NSNumber *soundId = _settings.soundId == nil ? @1 : _settings.soundId;
    TGAlertSoundController *controller = [[TGAlertSoundController alloc] initWithTitle:TGLocalized(@"Notifications.TextTone") soundInfoList:[TGAlertSoundController soundInfoListWithSelectedSoundId:soundId] defaultId:nil];
    controller.currentSoundId = soundId;
    controller.delegate = self;
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[controller]];
    if (TGIsPad())
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    [self presentViewController:navigationController animated:true completion:nil];
}

- (void)alertSoundController:(TGAlertSoundController *)__unused alertSoundController didFinishPickingWithSoundInfo:(NSDictionary *)soundInfo
{
    NSNumber *soundId = soundInfo[@"soundId"];
    if (soundId == nil)
        return;
    [self updateSettings:^(TGReactionNotificationSettings *settings)
    {
        settings.soundId = soundId;
    }];
    [self reloadSections];
}

@end
