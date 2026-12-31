#import "TGStoryNotificationsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"

#import "TGAlertSoundController.h"
#import "TGButtonCollectionItem.h"
#import "TGCustomActionSheet.h"
#import "TGCustomAlertView.h"
#import "TGDatabase.h"
#import "TGExtendedNotificationSignals.h"
#import "TGForwardTargetController.h"
#import "TGHeaderCollectionItem.h"
#import "TGPresentation.h"
#import "TGSwitchCollectionItem.h"
#import "TGVariantCollectionItem.h"

@interface TGStoryNotificationsController () <TGAlertSoundControllerDelegate, ASWatcher>
{
    TGStoryNotificationSettings *_globalSettings;
    NSMutableArray *_exceptions;
    NSArray *_exceptionItems;
    int64_t _editedPeerId;
    
    TGCollectionMenuSection *_enabledSection;
    TGCollectionMenuSection *_optionsSection;
    TGCollectionMenuSection *_exceptionsSection;
    
    SMetaDisposable *_settingsDisposable;
    SMetaDisposable *_exceptionsDisposable;
    SDisposableSet *_updateDisposables;
}

@property (nonatomic, strong) ASHandle *actionHandle;

@end

@implementation TGStoryNotificationsController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _actionHandle = [[ASHandle alloc] initWithDelegate:self releaseOnMainThread:true];
        _settingsDisposable = [[SMetaDisposable alloc] init];
        _exceptionsDisposable = [[SMetaDisposable alloc] init];
        _updateDisposables = [[SDisposableSet alloc] init];
        _globalSettings = [[TGStoryNotificationSettings alloc] init];
        _exceptions = [[NSMutableArray alloc] init];
        
        [self setTitleText:TGLocalized(@"Notifications.StoriesTitle")];
        
        _enabledSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        UIEdgeInsets insets = _enabledSection.insets;
        insets.top = 32.0f;
        _enabledSection.insets = insets;
        _optionsSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        _exceptionsSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        [self.menuSections addSection:_enabledSection];
        [self.menuSections addSection:_optionsSection];
        [self.menuSections addSection:_exceptionsSection];
        [self rebuildSections];
        
        __weak TGStoryNotificationsController *weakSelf = self;
        [_settingsDisposable setDisposable:[[[TGExtendedNotificationSignals globalStorySettings] deliverOn:[SQueue mainQueue]] startWithNext:^(TGStoryNotificationSettings *settings)
        {
            __strong TGStoryNotificationsController *strongSelf = weakSelf;
            if (strongSelf != nil)
            {
                strongSelf->_globalSettings = settings;
                [strongSelf reloadSections];
            }
        }]];
        [self loadExceptions];
    }
    return self;
}

- (void)dealloc
{
    [_actionHandle reset];
    [ActionStageInstance() removeWatcher:self];
    [_settingsDisposable dispose];
    [_exceptionsDisposable dispose];
}

- (void)loadExceptions
{
    __weak TGStoryNotificationsController *weakSelf = self;
    [_exceptionsDisposable setDisposable:[[[TGExtendedNotificationSignals storyExceptions] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *exceptions)
    {
        __strong TGStoryNotificationsController *strongSelf = weakSelf;
        if (strongSelf != nil)
        {
            strongSelf->_exceptions = [exceptions mutableCopy];
            [strongSelf reloadSections];
        }
    }]];
}

- (void)reloadSections
{
    [self rebuildSections];
    [self.collectionView reloadData];
}

- (bool)notifiesAboutAllStories
{
    return _globalSettings.muted != nil && !_globalSettings.muted.boolValue;
}

- (bool)notifiesAboutImportantStories
{
    return _globalSettings.muted == nil || !_globalSettings.muted.boolValue;
}

- (void)rebuildSections
{
    __weak TGStoryNotificationsController *weakSelf = self;
    
    NSMutableArray *enabledItems = [[NSMutableArray alloc] init];
    [enabledItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"Notifications.Stories.SettingsHeader")]];
    TGSwitchCollectionItem *allItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"Notifications.Stories.GlobalSetting") isOn:[self notifiesAboutAllStories]];
    allItem.toggled = ^(bool value, __unused TGSwitchCollectionItem *item)
    {
        __strong TGStoryNotificationsController *strongSelf = weakSelf;
        [strongSelf setGlobalMuted:@(!value)];
    };
    [enabledItems addObject:allItem];
    if (![self notifiesAboutAllStories])
    {
        TGSwitchCollectionItem *importantItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"Notifications.Stories.Important") isOn:[self notifiesAboutImportantStories]];
        importantItem.toggled = ^(bool value, __unused TGSwitchCollectionItem *item)
        {
            __strong TGStoryNotificationsController *strongSelf = weakSelf;
            [strongSelf setGlobalMuted:value ? nil : @true];
        };
        [enabledItems addObject:importantItem];
    }
    [_enabledSection replaceItems:enabledItems];
    
    NSMutableArray *optionItems = [[NSMutableArray alloc] init];
    if ([self notifiesAboutImportantStories] || _exceptions.count != 0)
    {
        [optionItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:[TGLocalized(@"Notifications.Options") uppercaseString]]];
        TGSwitchCollectionItem *senderItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"Notifications.Stories.DisplayName") isOn:!_globalSettings.hideSender.boolValue];
        senderItem.toggled = ^(bool value, __unused TGSwitchCollectionItem *item)
        {
            __strong TGStoryNotificationsController *strongSelf = weakSelf;
            [strongSelf updateGlobalSettings:^(TGStoryNotificationSettings *settings)
            {
                settings.hideSender = @(!value);
            }];
        };
        [optionItems addObject:senderItem];
        TGVariantCollectionItem *soundItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"Notifications.MessageNotificationsSound") variant:[TGAlertSoundController soundNameFromId:[self globalSoundId].intValue] action:@selector(globalSoundPressed)];
        soundItem.deselectAutomatically = TGIsPad();
        [optionItems addObject:soundItem];
    }
    [_optionsSection replaceItems:optionItems];
    
    NSMutableArray *exceptionItems = [[NSMutableArray alloc] init];
    [exceptionItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:[TGLocalized(@"Notifications.MessageNotificationsExceptions") uppercaseString]]];
    TGButtonCollectionItem *addItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"Notification.Exceptions.AddException") action:@selector(addExceptionPressed)];
    addItem.deselectAutomatically = true;
    [exceptionItems addObject:addItem];
    NSMutableArray *rows = [[NSMutableArray alloc] init];
    for (TGStoryNotificationException *exception in _exceptions)
    {
        TGUser *user = [TGDatabaseInstance() loadUser:exception.peerId];
        TGVariantCollectionItem *row = [[TGVariantCollectionItem alloc] initWithTitle:user.displayName variant:[self descriptionForException:exception] action:@selector(exceptionPressed:)];
        row.deselectAutomatically = true;
        [rows addObject:row];
    }
    _exceptionItems = rows;
    [exceptionItems addObjectsFromArray:rows];
    if (rows.count != 0)
    {
        TGButtonCollectionItem *removeItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"Notification.Exceptions.DeleteAll") action:@selector(removeAllPressed)];
        removeItem.titleColor = self.presentation.pallete.collectionMenuDestructiveColor ?: TGPresentation.current.pallete.collectionMenuDestructiveColor;
        removeItem.deselectAutomatically = true;
        [exceptionItems addObject:removeItem];
    }
    [_exceptionsSection replaceItems:exceptionItems];
}

- (NSString *)descriptionForException:(TGStoryNotificationException *)exception
{
    if (exception.settings.muted != nil)
        return exception.settings.muted.boolValue ? TGLocalized(@"Notification.Exceptions.AlwaysOff") : TGLocalized(@"Notification.Exceptions.AlwaysOn");
    if (exception.settings.soundId != nil)
        return [TGAlertSoundController soundNameFromId:exception.settings.soundId.intValue];
    return TGLocalized(@"Notifications.Stories.DisplayName");
}

- (NSNumber *)globalSoundId
{
    NSNumber *soundId = _globalSettings.soundId;
    return soundId == nil || soundId.intValue == 1 ? @100 : soundId;
}

#pragma mark -

- (void)startUpdate:(SSignal *)signal
{
    __weak TGStoryNotificationsController *weakSelf = self;
    [_updateDisposables add:[[signal deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        __strong TGStoryNotificationsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:^
    {
        __strong TGStoryNotificationsController *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf.summaryChanged != nil)
            strongSelf.summaryChanged();
    }]];
}

- (void)updateGlobalSettings:(void (^)(TGStoryNotificationSettings *))change
{
    [_settingsDisposable setDisposable:nil];
    _globalSettings = [_globalSettings copy];
    change(_globalSettings);
    [self startUpdate:[TGExtendedNotificationSignals updateGlobalStorySettings:[_globalSettings copy]]];
}

- (void)setGlobalMuted:(NSNumber *)muted
{
    [self updateGlobalSettings:^(TGStoryNotificationSettings *settings)
    {
        settings.muted = muted;
    }];
    __weak TGStoryNotificationsController *weakSelf = self;
    TGDispatchAfter(0.3, dispatch_get_main_queue(), ^
    {
        __strong TGStoryNotificationsController *strongSelf = weakSelf;
        [strongSelf reloadSections];
    });
}

- (TGStoryNotificationSettings *)settingsForPeerId:(int64_t)peerId
{
    for (TGStoryNotificationException *exception in _exceptions)
    {
        if (exception.peerId == peerId)
            return [exception.settings copy];
    }
    return [[TGStoryNotificationSettings alloc] init];
}

- (void)setSettings:(TGStoryNotificationSettings *)settings forPeerId:(int64_t)peerId
{
    [_exceptionsDisposable setDisposable:nil];
    NSUInteger index = 0;
    NSUInteger existingIndex = NSNotFound;
    for (TGStoryNotificationException *exception in _exceptions)
    {
        if (exception.peerId == peerId)
            existingIndex = index;
        index++;
    }
    bool isException = settings.muted != nil || settings.hideSender != nil || settings.soundId != nil;
    TGStoryNotificationException *updatedException = [[TGStoryNotificationException alloc] initWithPeerId:peerId settings:settings];
    if (existingIndex == NSNotFound)
    {
        if (isException)
            [_exceptions insertObject:updatedException atIndex:0];
    }
    else if (isException)
        [_exceptions replaceObjectAtIndex:existingIndex withObject:updatedException];
    else
        [_exceptions removeObjectAtIndex:existingIndex];
    
    [self reloadSections];
    [self startUpdate:[TGExtendedNotificationSignals updateStorySettings:settings forPeerId:peerId]];
}

#pragma mark -

- (void)presentModalController:(UIViewController *)controller
{
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[controller]];
    if (TGIsPad())
    {
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    [self presentViewController:navigationController animated:true completion:nil];
}

- (void)presentSoundPickerForPeerId:(int64_t)peerId currentSoundId:(NSNumber *)currentSoundId defaultSoundId:(NSNumber *)defaultSoundId
{
    _editedPeerId = peerId;
    TGAlertSoundController *controller = [[TGAlertSoundController alloc] initWithTitle:TGLocalized(@"Notifications.TextTone") soundInfoList:[TGAlertSoundController soundInfoListWithSelectedSoundId:currentSoundId] defaultId:defaultSoundId];
    controller.currentSoundId = currentSoundId;
    controller.delegate = self;
    [self presentModalController:controller];
}

- (void)globalSoundPressed
{
    [self presentSoundPickerForPeerId:0 currentSoundId:_globalSettings.soundId == nil ? @1 : _globalSettings.soundId defaultSoundId:nil];
}

- (void)alertSoundController:(TGAlertSoundController *)__unused alertSoundController didFinishPickingWithSoundInfo:(NSDictionary *)soundInfo
{
    NSNumber *soundId = soundInfo[@"soundId"];
    if (_editedPeerId != 0)
    {
        TGStoryNotificationSettings *settings = [self settingsForPeerId:_editedPeerId];
        settings.soundId = soundId;
        [self setSettings:settings forPeerId:_editedPeerId];
    }
    else if (soundId != nil)
    {
        [self updateGlobalSettings:^(TGStoryNotificationSettings *settings)
        {
            settings.soundId = soundId;
        }];
        [self reloadSections];
    }
}

- (void)addExceptionPressed
{
    NSMutableSet *excludedIds = [[NSMutableSet alloc] init];
    for (TGStoryNotificationException *exception in _exceptions)
        [excludedIds addObject:@(exception.peerId)];
    TGForwardTargetController *controller = [[TGForwardTargetController alloc] initWithSelectPrivate:excludedIds];
    controller.watcherHandle = _actionHandle;
    [self presentModalController:controller];
}

- (void)exceptionPressed:(TGVariantCollectionItem *)item
{
    NSUInteger index = [_exceptionItems indexOfObject:item];
    if (index != NSNotFound && index < _exceptions.count)
        [self presentActionsForPeerId:((TGStoryNotificationException *)_exceptions[index]).peerId];
}

- (void)presentActionsForPeerId:(int64_t)peerId
{
    TGStoryNotificationSettings *currentSettings = [self settingsForPeerId:peerId];
    bool isException = currentSettings.muted != nil || currentSettings.hideSender != nil || currentSettings.soundId != nil;
    NSString *soundName = currentSettings.soundId != nil ? [TGAlertSoundController soundNameFromId:currentSettings.soundId.intValue] : TGLocalized(@"Notifications.ExceptionsDefaultSound");
    
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Notification.Exceptions.AlwaysOn") action:@"enable"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Notification.Exceptions.AlwaysOff") action:@"disable"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:[NSString stringWithFormat:TGLocalized(@"Notifications.ExceptionsChangeSound"), soundName] action:@"sound"]];
    if (isException)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Notification.Exceptions.RemoveFromExceptions") action:@"remove" type:TGActionSheetActionTypeDestructive]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    
    NSNumber *defaultSoundId = [self globalSoundId];
    UIView *parentView = self.presentedViewController != nil ? self.presentedViewController.view : self.view;
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(TGStoryNotificationsController *controller, NSString *action)
    {
        if (controller.presentedViewController != nil)
            [controller dismissViewControllerAnimated:true completion:nil];
        
        if ([action isEqualToString:@"enable"] || [action isEqualToString:@"disable"])
        {
            currentSettings.muted = @([action isEqualToString:@"disable"]);
            [controller setSettings:currentSettings forPeerId:peerId];
        }
        else if ([action isEqualToString:@"remove"])
            [controller setSettings:[[TGStoryNotificationSettings alloc] init] forPeerId:peerId];
        else if ([action isEqualToString:@"sound"])
        {
            TGDispatchAfter(0.5, dispatch_get_main_queue(), ^
            {
                [controller presentSoundPickerForPeerId:peerId currentSoundId:currentSettings.soundId defaultSoundId:defaultSoundId];
            });
        }
    } target:self] showInView:parentView];
}

- (void)removeAllPressed
{
    __weak TGStoryNotificationsController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Notification.Exceptions.DeleteAllConfirmation") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Notification.Exceptions.DeleteAll") destructive:true completionBlock:^(bool okButtonPressed)
    {
        __strong TGStoryNotificationsController *strongSelf = weakSelf;
        if (strongSelf == nil || !okButtonPressed)
            return;
        for (TGStoryNotificationException *exception in [strongSelf->_exceptions copy])
            [strongSelf setSettings:[[TGStoryNotificationSettings alloc] init] forPeerId:exception.peerId];
    } disableKeyboardWorkaround:false];
}

- (void)actionStageActionRequested:(NSString *)action options:(id)options
{
    int64_t peerId = 0;
    if ([action isEqualToString:@"userSelected"])
        peerId = ((TGUser *)options).uid;
    else if ([action isEqualToString:@"conversationSelected"])
        peerId = ((TGConversation *)options).conversationId;
    if (TGPeerIdIsUser(peerId))
        [self presentActionsForPeerId:peerId];
}

@end
