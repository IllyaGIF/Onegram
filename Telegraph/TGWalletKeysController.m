#import "TGWalletKeysController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramUI/Core/OGSettingsAppearance.h"
#import "../OnegramUI/Core/OGTheme.h"

#import "TGButtonCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGCustomActionSheet.h"
#import "TGCustomAlertView.h"
#import "TGHeaderCollectionItem.h"
#import "TGPresentation.h"
#import "TGWalletAuthorizedOperation.h"
#import "TGWalletBackup.h"
#import "TGWalletContext.h"
#import "TGWalletController.h"
#import "TGWalletImportController.h"
#import "TGWalletModels.h"
#import "TGWalletWordsController.h"

@interface TGWalletKeysController ()
{
    TGWalletContext *_context;
    TGWalletState *_state;
    SMetaDisposable *_snapshotDisposable;
    TGWalletAuthorizedOperation *_operation;
    TGButtonCollectionItem *_showPhraseItem;
    TGButtonCollectionItem *_enableBackupItem;
    TGButtonCollectionItem *_disableBackupItem;
    TGButtonCollectionItem *_deleteWalletItem;
    NSString *_disablePassword;
}

@end

@implementation TGWalletKeysController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.title = TGLocalized(@"Wallet.KeysAndBackup");
        _context = [TGWalletContext currentContext];
        _snapshotDisposable = [[SMetaDisposable alloc] init];

        _showPhraseItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"Wallet.ShowSecretPhrase") action:@selector(showPhrasePressed)];
        _showPhraseItem.deselectAutomatically = true;
        _enableBackupItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"Wallet.Settings.EnableBackup") action:@selector(enableBackupPressed)];
        _enableBackupItem.deselectAutomatically = true;
        _disableBackupItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"Wallet.Settings.DisableBackup") action:@selector(disableBackupPressed)];
        _disableBackupItem.deselectAutomatically = true;
        _deleteWalletItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"Wallet.Settings.DeleteWallet") action:@selector(deleteWalletPressed)];
        _deleteWalletItem.deselectAutomatically = true;
        [self updateItemColors];

        __weak TGWalletKeysController *weakSelf = self;
        [_snapshotDisposable setDisposable:[[_context snapshotSignal] startWithNext:^(TGWalletSnapshot *snapshot)
        {
            __strong TGWalletKeysController *strongSelf = weakSelf;
            [strongSelf applyState:snapshot.state];
        }]];
    }
    return self;
}

- (void)dealloc
{
    [_snapshotDisposable dispose];
    [_operation dispose];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    [self updateItemColors];
}

- (void)updateItemColors
{
    TGPresentation *presentation = self.presentation;
    if (presentation == nil)
        return;
    UIColor *destructiveColor = [TGPresentation brandedIOS6Style] ? [OGTheme brandedTheme].settingsAppearance.destructiveColor : presentation.pallete.collectionMenuDestructiveColor;
    _disableBackupItem.titleColor = destructiveColor;
    _deleteWalletItem.titleColor = destructiveColor;
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    _disablePassword = nil;
    if (_operation != nil)
    {
        [_operation dispose];
        _operation = nil;
        [self updateItemsEnabled];
    }
}

- (void)applyState:(TGWalletState *)state
{
    if (TGObjectCompare(_state, state))
        return;
    _state = state;
    [self rebuildSections];
}

- (void)rebuildSections
{
    while (self.menuSections.sections.count != 0)
        [self.menuSections deleteSection:0];

    TGCollectionMenuSection *phraseSection = [[TGCollectionMenuSection alloc] initWithItems:@[
        [[TGHeaderCollectionItem alloc] initWithTitle:[TGLocalized(@"Wallet.SecretPhrase") uppercaseString]],
        _showPhraseItem,
        [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"Wallet.Settings.SecretPhraseInfo")]
    ]];
    UIEdgeInsets insets = phraseSection.insets;
    insets.top = 32.0f;
    phraseSection.insets = insets;
    [self.menuSections addSection:phraseSection];

    if (_state.kind == TGWalletStateKindReady)
    {
        NSMutableArray *backupItems = [[NSMutableArray alloc] init];
        [backupItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:[TGLocalized(@"Wallet.Settings.Backup") uppercaseString]]];
        if (_state.canEnableBackup)
            [backupItems addObject:_enableBackupItem];
        if (_state.backupEnabled)
            [backupItems addObject:_disableBackupItem];
        [backupItems addObject:[[TGCommentCollectionItem alloc] initWithText:TGLocalized(_state.backupEnabled ? @"Wallet.Settings.BackupEnabledInfo" : @"Wallet.Settings.BackupDisabledInfo")]];
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:backupItems]];

        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[_deleteWalletItem]]];
    }

    [self updateItemsEnabled];
    [self.collectionView reloadData];
}

- (bool)canStartOperation
{
    return _state.kind == TGWalletStateKindReady && _operation == nil;
}

- (void)updateItemsEnabled
{
    bool enabled = [self canStartOperation];
    _showPhraseItem.enabled = enabled;
    _enableBackupItem.enabled = enabled;
    _disableBackupItem.enabled = enabled;
    _deleteWalletItem.enabled = enabled;
}

- (bool)presentExportUnavailableIfNeeded:(TGWalletState *)state
{
    if (state.canExportPhrase)
        return false;
    if (!state.backupEnabled)
        [self presentAlertWithTitle:TGLocalized(@"Wallet.Authorization.BackupDisabledTitle") text:TGLocalized(@"Wallet.Authorization.BackupDisabledText")];
    else
        [self presentAlertWithTitle:TGLocalized(@"Wallet.Authorization.BackupUnavailableTitle") text:TGLocalized(@"Wallet.Authorization.BackupUnavailableText")];
    return true;
}

- (void)runOperationWithController:(UIViewController *)controller password:(NSString *)password signal:(SSignal *(^)(NSString *password))signal next:(void (^)(id value, NSString *password, UIViewController *passwordController))next failed:(void (^)(TGWalletOperationError *error))failed
{
    TGWalletAuthorizedOperation *operation = [[TGWalletAuthorizedOperation alloc] initWithController:controller password:password operation:signal];
    _operation = operation;
    [self updateItemsEnabled];
    __weak TGWalletKeysController *weakSelf = self;
    [operation startWithNext:^(id value, NSString *usedPassword, UIViewController *passwordController)
    {
        __strong TGWalletKeysController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_operation = nil;
        [strongSelf updateItemsEnabled];
        next(value, usedPassword, passwordController);
    } failed:^(TGWalletOperationError *error)
    {
        __strong TGWalletKeysController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_operation = nil;
        [strongSelf updateItemsEnabled];
        failed(error);
    }];
}

- (void)exportPhraseWithNext:(void (^)(NSArray *words, NSString *password, UIViewController *passwordController))next
{
    NSData *expectedPublicKey = _state.publicKey;
    if (expectedPublicKey.length == 0)
        return;
    [self runOperationWithController:self password:nil signal:^SSignal *(NSString *password)
    {
        return [TGWalletBackup exportSecretPhraseWithPassword:password expectedPublicKey:expectedPublicKey];
    } next:^(NSArray *words, NSString *password, UIViewController *passwordController)
    {
        next(words, password, passwordController);
    } failed:^(TGWalletOperationError *error)
    {
        [TGWalletAuthorizedOperation presentAlertForError:error defaultTitle:TGLocalized(@"Wallet.Settings.ShowPhraseErrorTitle") defaultText:TGLocalized(@"Wallet.NetworkError")];
    }];
}

- (void)pushController:(UIViewController *)controller replacingController:(UIViewController *)replacedController
{
    NSMutableArray *viewControllers = [[NSMutableArray alloc] initWithArray:self.navigationController.viewControllers];
    if (replacedController != nil)
        [viewControllers removeObject:replacedController];
    [viewControllers addObject:controller];
    [self.navigationController setViewControllers:viewControllers animated:true];
}

- (void)popToSelf
{
    if ([self.navigationController.viewControllers containsObject:self])
        [self.navigationController popToViewController:self animated:true];
}

- (void)popToWalletController
{
    for (UIViewController *controller in self.navigationController.viewControllers)
    {
        if ([controller isKindOfClass:[TGWalletController class]])
        {
            [self.navigationController popToViewController:controller animated:true];
            return;
        }
    }
    [self popToSelf];
}

- (void)showPhrasePressed
{
    if (![self canStartOperation] || [self presentExportUnavailableIfNeeded:_state])
        return;
    __weak TGWalletKeysController *weakSelf = self;
    [self exportPhraseWithNext:^(NSArray *words, __unused NSString *password, UIViewController *passwordController)
    {
        __strong TGWalletKeysController *strongSelf = weakSelf;
        [strongSelf pushController:[[TGWalletWordsController alloc] initWithWords:words] replacingController:passwordController];
    }];
}

- (void)enableBackupPressed
{
    TGWalletState *state = _state;
    if (![self canStartOperation] || !state.canEnableBackup || state.address.length == 0)
        return;
    TGWalletImportController *controller = [[TGWalletImportController alloc] initForEnablingBackupWithExpectedAddress:state.address];
    __weak TGWalletKeysController *weakSelf = self;
    controller.completion = ^(__unused TGWalletImportController *importController, __unused TGWalletState *updatedState)
    {
        __strong TGWalletKeysController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf popToSelf];
        [strongSelf presentAlertWithTitle:TGLocalized(@"Wallet.Backup.EnabledTitle") text:TGLocalized(@"Wallet.Backup.EnabledText")];
    };
    [self.navigationController pushViewController:controller animated:true];
}

- (void)disableBackupPressed
{
    if (![self canStartOperation] || !_state.backupEnabled)
        return;
    __weak TGWalletKeysController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Wallet.Backup.DisableTitle") message:TGLocalized(@"Wallet.Backup.DisableText") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Wallet.Backup.Disable") destructive:true completionBlock:^(bool okButtonPressed)
    {
        __strong TGWalletKeysController *strongSelf = weakSelf;
        if (strongSelf != nil && okButtonPressed)
            [strongSelf beginDisableBackup];
    } disableKeyboardWorkaround:true];
}

- (void)beginDisableBackup
{
    TGWalletState *state = _state;
    if (![self canStartOperation] || !state.backupEnabled || state.address.length == 0 || [self presentExportUnavailableIfNeeded:state])
        return;
    NSString *expectedAddress = state.address;
    __weak TGWalletKeysController *weakSelf = self;
    [self exportPhraseWithNext:^(NSArray *words, NSString *password, UIViewController *passwordController)
    {
        __strong TGWalletKeysController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        TGWalletWordsController *wordsController = [[TGWalletWordsController alloc] initForDisablingBackupWithWords:words];
        wordsController.verificationCompleted = ^(__unused TGWalletWordsController *controller, UIViewController *verificationController)
        {
            __strong TGWalletKeysController *keysController = weakSelf;
            [keysController confirmDisableBackupWithWords:words expectedAddress:expectedAddress controller:verificationController];
        };
        wordsController.cancelled = ^(__unused TGWalletWordsController *controller)
        {
            __strong TGWalletKeysController *keysController = weakSelf;
            [keysController popToSelf];
        };
        [strongSelf pushController:wordsController replacingController:passwordController];
        strongSelf->_disablePassword = password;
    }];
}

- (void)confirmDisableBackupWithWords:(NSArray *)words expectedAddress:(NSString *)expectedAddress controller:(UIViewController *)controller
{
    __weak TGWalletKeysController *weakSelf = self;
    __weak UIViewController *weakController = controller;
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Wallet.Backup.DisableTitle") message:TGLocalized(@"Wallet.Backup.DisableConfirmationText") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Wallet.Backup.Disable") destructive:true completionBlock:^(bool okButtonPressed)
    {
        __strong TGWalletKeysController *strongSelf = weakSelf;
        __strong UIViewController *strongController = weakController;
        if (strongSelf != nil && strongController != nil && okButtonPressed)
            [strongSelf disableBackupWithWords:words expectedAddress:expectedAddress controller:strongController];
    } disableKeyboardWorkaround:true];
}

- (void)disableBackupWithWords:(NSArray *)words expectedAddress:(NSString *)expectedAddress controller:(UIViewController *)controller
{
    NSData *expectedPublicKey = [TGWalletBackup signingPublicKeyForWords:words];
    if (expectedPublicKey.length == 0)
        return;
    [_operation dispose];
    __weak TGWalletKeysController *weakSelf = self;
    [self runOperationWithController:controller password:_disablePassword signal:^SSignal *(NSString *password)
    {
        return [TGWalletBackup disableBackupWithPassword:password expectedAddress:expectedAddress expectedPublicKey:expectedPublicKey];
    } next:^(__unused id value, __unused NSString *password, __unused UIViewController *passwordController)
    {
        __strong TGWalletKeysController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_disablePassword = nil;
        [strongSelf popToSelf];
        [strongSelf presentAlertWithTitle:TGLocalized(@"Wallet.Backup.DisabledTitle") text:TGLocalized(@"Wallet.Backup.DisabledText")];
    } failed:^(TGWalletOperationError *error)
    {
        __strong TGWalletKeysController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if (error.type == TGWalletOperationErrorWalletChanged)
        {
            strongSelf->_disablePassword = nil;
            [strongSelf popToSelf];
            [strongSelf presentAlertWithTitle:TGLocalized(@"Wallet.Backup.WalletChangedTitle") text:TGLocalized(@"Wallet.Backup.DisableWalletChangedText")];
            return;
        }
        if (error.type == TGWalletOperationErrorInvalidPassword)
            strongSelf->_disablePassword = nil;
        [TGWalletAuthorizedOperation presentAlertForError:error defaultTitle:TGLocalized(@"Wallet.Backup.DisableErrorTitle") defaultText:TGLocalized(@"Wallet.Backup.DisableErrorText")];
    }];
}

- (void)deleteWalletPressed
{
    if (![self canStartOperation])
        return;
    __weak TGWalletKeysController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Wallet.Settings.DeleteWalletTitle") message:TGLocalized(@"Wallet.Settings.DeleteWalletText") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Wallet.Settings.DeleteAnyway") destructive:true completionBlock:^(bool okButtonPressed)
    {
        __strong TGWalletKeysController *strongSelf = weakSelf;
        if (strongSelf != nil && okButtonPressed)
            [strongSelf presentReplacementOptions];
    } disableKeyboardWorkaround:true];
}

- (void)presentReplacementOptions
{
    if (![self canStartOperation])
        return;
    __weak TGWalletKeysController *weakSelf = self;
    [[[TGCustomActionSheet alloc] initWithTitle:TGLocalized(@"Wallet.Settings.ReplaceWalletTitle") actions:@[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Wallet.Settings.CreateWallet") action:@"create"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Wallet.Settings.ImportWallet") action:@"import"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
    ] actionBlock:^(__unused id target, NSString *action)
    {
        __strong TGWalletKeysController *strongSelf = weakSelf;
        if ([action isEqualToString:@"create"])
            [strongSelf createReplacementWallet];
        else if ([action isEqualToString:@"import"])
            [strongSelf importReplacementWallet];
    } target:self] showInView:self.view];
}

- (void)createReplacementWallet
{
    if (![self canStartOperation])
        return;
    __weak TGWalletKeysController *weakSelf = self;
    [self runOperationWithController:self password:nil signal:^SSignal *(NSString *password)
    {
        return [TGWalletBackup createWalletWithPassword:password];
    } next:^(__unused id value, __unused NSString *password, __unused UIViewController *passwordController)
    {
        __strong TGWalletKeysController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf popToWalletController];
        [strongSelf presentAlertWithTitle:TGLocalized(@"Wallet.Settings.WalletCreatedTitle") text:TGLocalized(@"Wallet.Settings.WalletCreatedText")];
    } failed:^(TGWalletOperationError *error)
    {
        [TGWalletAuthorizedOperation presentAlertForError:error defaultTitle:TGLocalized(@"Wallet.Settings.ReplaceWalletErrorTitle") defaultText:TGLocalized(@"Wallet.NetworkError")];
    }];
}

- (void)importReplacementWallet
{
    if (![self canStartOperation])
        return;
    TGWalletImportController *controller = [[TGWalletImportController alloc] initForImport];
    __weak TGWalletKeysController *weakSelf = self;
    controller.completion = ^(__unused TGWalletImportController *importController, __unused TGWalletState *state)
    {
        __strong TGWalletKeysController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf popToWalletController];
        [strongSelf presentAlertWithTitle:TGLocalized(@"Wallet.Settings.WalletImportedTitle") text:TGLocalized(@"Wallet.Settings.WalletImportedText")];
    };
    [self.navigationController pushViewController:controller animated:true];
}

- (void)presentAlertWithTitle:(NSString *)title text:(NSString *)text
{
    [TGCustomAlertView presentAlertWithTitle:title message:text cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

@end
