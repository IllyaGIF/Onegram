#import "TGWalletAuthorizedOperation.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGStringUtils.h"

#import "TGCustomAlertView.h"
#import "TGPasswordPromptController.h"
#import "TGWalletBackup.h"

@interface TGWalletAuthorizedOperation ()
{
    __weak UIViewController *_controller;
    __weak TGPasswordPromptController *_passwordController;
    SSignal *(^_operation)(NSString *);
    void (^_next)(id, NSString *, UIViewController *);
    void (^_failed)(TGWalletOperationError *);
    SMetaDisposable *_disposable;
    NSString *_knownPassword;
    bool _running;
    bool _disposed;
    bool _retriedWithoutPassword;
}

@end

@implementation TGWalletAuthorizedOperation

- (instancetype)initWithController:(UIViewController *)controller password:(NSString *)password operation:(SSignal *(^)(NSString *password))operation
{
    self = [super init];
    if (self != nil)
    {
        _controller = controller;
        _knownPassword = password.length != 0 ? password : nil;
        _operation = [operation copy];
        _disposable = [[SMetaDisposable alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [_disposable dispose];
}

- (void)startWithNext:(void (^)(id value, NSString *password, UIViewController *passwordController))next failed:(void (^)(TGWalletOperationError *error))failed
{
    _next = [next copy];
    _failed = [failed copy];
    [self runWithPassword:_knownPassword];
}

- (void)dispose
{
    _disposed = true;
    _next = nil;
    _failed = nil;
    [_disposable dispose];
}

- (void)runWithPassword:(NSString *)password
{
    if (_disposed || _running)
        return;
    _running = true;

    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.1];

    __weak TGWalletAuthorizedOperation *weakSelf = self;
    [_disposable setDisposable:[[[_operation(password) deliverOn:[SQueue mainQueue]] onDispose:^
    {
        TGDispatchOnMainThread(^
        {
            [progressWindow dismiss:true];
        });
    }] startWithNext:^(id value)
    {
        __strong TGWalletAuthorizedOperation *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_disposed)
            return;
        strongSelf->_running = false;
        void (^next)(id, NSString *, UIViewController *) = strongSelf->_next;
        UIViewController *passwordController = strongSelf->_passwordController;
        [strongSelf dispose];
        if (next != nil)
            next(value, password, passwordController);
    } error:^(TGWalletOperationError *error)
    {
        __strong TGWalletAuthorizedOperation *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_disposed)
            return;
        strongSelf->_running = false;
        [strongSelf handleError:[error isKindOfClass:[TGWalletOperationError class]] ? error : [TGWalletOperationError errorWithType:TGWalletOperationErrorGeneric] password:password];
    } completed:nil]];
}

- (void)handleError:(TGWalletOperationError *)error password:(NSString *)password
{
    switch (error.type)
    {
        case TGWalletOperationErrorPasswordRequired:
            if (password == nil)
            {
                [self presentPasswordController];
                return;
            }
            break;
        case TGWalletOperationErrorInvalidPassword:
            _knownPassword = nil;
            if (_passwordController != nil)
                [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"TwoStepAuth.EnterPasswordInvalid") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
            else
                [self presentPasswordController];
            return;
        case TGWalletOperationErrorTwoStepMissing:
            if (password != nil && !_retriedWithoutPassword)
            {
                _retriedWithoutPassword = true;
                _knownPassword = nil;
                [self runWithPassword:nil];
                return;
            }
            break;
        default:
            break;
    }
    [self failWithError:error];
}

- (void)failWithError:(TGWalletOperationError *)error
{
    void (^failed)(TGWalletOperationError *) = _failed;
    UIViewController *controller = _controller;
    TGPasswordPromptController *passwordController = _passwordController;
    [self dispose];
    if (passwordController != nil && controller != nil && [controller.navigationController.viewControllers containsObject:controller])
        [controller.navigationController popToViewController:controller animated:true];
    if (failed != nil)
        failed(error);
}

- (void)presentPasswordController
{
    UIViewController *controller = _controller;
    UINavigationController *navigationController = controller.navigationController;
    if (navigationController == nil)
    {
        [self failWithError:[TGWalletOperationError errorWithType:TGWalletOperationErrorPasswordRequired]];
        return;
    }
    TGPasswordPromptController *passwordController = [[TGPasswordPromptController alloc] initWithTitle:TGLocalized(@"Wallet.Authorization.PasswordTitle") info:TGLocalized(@"Wallet.Authorization.PasswordText")];
    __weak TGWalletAuthorizedOperation *weakSelf = self;
    passwordController.completion = ^(NSString *password)
    {
        __strong TGWalletAuthorizedOperation *strongSelf = weakSelf;
        if (strongSelf != nil && password.length != 0)
            [strongSelf runWithPassword:password];
    };
    _passwordController = passwordController;
    [navigationController pushViewController:passwordController animated:true];
}

+ (bool)getAlertTitle:(NSString **)title text:(NSString **)text forError:(TGWalletOperationError *)error
{
    NSString *resultTitle = nil;
    NSString *resultText = nil;
    switch ([error isKindOfClass:[TGWalletOperationError class]] ? error.type : TGWalletOperationErrorGeneric)
    {
        case TGWalletOperationErrorInvalidPassword:
            resultText = TGLocalized(@"TwoStepAuth.EnterPasswordInvalid");
            break;
        case TGWalletOperationErrorTwoStepMissing:
            resultTitle = TGLocalized(@"Wallet.Authorization.TwoStepRequiredTitle");
            resultText = TGLocalized(@"Wallet.Authorization.TwoStepRequiredText");
            break;
        case TGWalletOperationErrorPasswordTooFresh:
            resultTitle = TGLocalized(@"Wallet.Authorization.PasswordTooNewTitle");
            resultText = [[NSString alloc] initWithFormat:TGLocalized(@"Wallet.Authorization.PasswordRetryAfter"), [TGStringUtils stringForMessageTimerSeconds:(NSUInteger)MAX(1, error.retryAfter)]];
            break;
        case TGWalletOperationErrorSessionTooFresh:
            resultTitle = TGLocalized(@"Wallet.Authorization.SessionTooNewTitle");
            resultText = [[NSString alloc] initWithFormat:TGLocalized(@"Wallet.Authorization.SessionRetryAfter"), [TGStringUtils stringForMessageTimerSeconds:(NSUInteger)MAX(1, error.retryAfter)]];
            break;
        case TGWalletOperationErrorBackupDisabled:
            resultTitle = TGLocalized(@"Wallet.Authorization.BackupDisabledTitle");
            resultText = TGLocalized(@"Wallet.Authorization.BackupDisabledText");
            break;
        case TGWalletOperationErrorBackupNotAvailable:
            resultTitle = TGLocalized(@"Wallet.Authorization.BackupUnavailableTitle");
            resultText = TGLocalized(@"Wallet.Authorization.BackupUnavailableText");
            break;
        case TGWalletOperationErrorProofInvalid:
            resultTitle = TGLocalized(@"Wallet.Authorization.VerifyWalletErrorTitle");
            resultText = TGLocalized(@"Wallet.Authorization.VerifyWalletErrorText");
            break;
        case TGWalletOperationErrorProofExpired:
            resultTitle = TGLocalized(@"Wallet.Authorization.VerificationExpiredTitle");
            resultText = TGLocalized(@"Wallet.Authorization.VerificationExpiredText");
            break;
        default:
            return false;
    }
    if (title != NULL)
        *title = resultTitle;
    if (text != NULL)
        *text = resultText;
    return true;
}

+ (void)presentAlertForError:(TGWalletOperationError *)error defaultTitle:(NSString *)defaultTitle defaultText:(NSString *)defaultText
{
    NSString *title = defaultTitle;
    NSString *text = defaultText;
    [self getAlertTitle:&title text:&text forError:error];
    [TGCustomAlertView presentAlertWithTitle:title message:text cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

@end
