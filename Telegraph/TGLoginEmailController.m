#import "TGLoginEmailController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGTLDynamic.h"
#import "TGTelegramNetworking.h"
#import "TGPrivacySignals.h"
#import "TGPrivacyInterface.h"

#import "TGUsernameCollectionItem.h"
#import "TGCommentCollectionItem.h"

static const NSUInteger TGLoginEmailMinimumLength = 5;

@interface TGLoginEmailController ()
{
    NSString *_sentEmail;
    NSInteger _codeLength;
    bool _requesting;
    void (^_completion)(void);
    TGUsernameCollectionItem *_inputItem;
    SMetaDisposable *_disposable;
}

@end

@implementation TGLoginEmailController

- (instancetype)initWithCompletion:(void (^)(void))completion
{
    self = [super init];
    if (self != nil)
    {
        _completion = [completion copy];
        self.title = TGLocalized(@"PrivacySettings.LoginEmail");
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Next") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)]];
        [self setupWithTitle:@"" placeholder:TGLocalized(@"Passport.Email.EmailPlaceholder") keyboardType:UIKeyboardTypeEmailAddress comment:TGLocalized(@"PrivacySettings.LoginEmailAlertText")];
    }
    return self;
}

- (instancetype)initWithSentEmail:(NSString *)email pattern:(NSString *)pattern codeLength:(NSInteger)codeLength completion:(void (^)(void))completion
{
    self = [super init];
    if (self != nil)
    {
        _completion = [completion copy];
        _sentEmail = email;
        _codeLength = codeLength;
        self.title = TGLocalized(@"TwoStepAuth.RecoveryTitle");
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)]];
        [self setupWithTitle:TGLocalized(@"TwoStepAuth.RecoveryCode") placeholder:TGLocalized(@"TwoStepAuth.RecoveryCode") keyboardType:UIKeyboardTypeNumberPad comment:[[NSString alloc] initWithFormat:TGLocalized(@"Passport.Email.CodeHelp"), pattern.length == 0 ? email : pattern]];
    }
    return self;
}

- (void)dealloc
{
    [_disposable dispose];
}

- (void)setupWithTitle:(NSString *)title placeholder:(NSString *)placeholder keyboardType:(UIKeyboardType)keyboardType comment:(NSString *)comment
{
    _disposable = [[SMetaDisposable alloc] init];
    self.navigationItem.rightBarButtonItem.enabled = false;

    __weak TGLoginEmailController *weakSelf = self;
    _inputItem = [[TGUsernameCollectionItem alloc] init];
    _inputItem.secureEntry = false;
    _inputItem.title = title;
    _inputItem.keyboardType = keyboardType;
    _inputItem.username = @"";
    _inputItem.placeholder = placeholder;
    _inputItem.usernameValid = true;
    _inputItem.usernameChanged = ^(NSString *text)
    {
        __strong TGLoginEmailController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf inputChanged:text];
    };
    _inputItem.returnPressed = ^(__unused id item)
    {
        __strong TGLoginEmailController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf donePressed];
    };
    TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:@[_inputItem, [[TGCommentCollectionItem alloc] initWithText:comment]]];
    section.insets = UIEdgeInsetsMake(32.0f, 0.0f, 0.0f, 0.0f);
    [self.menuSections addSection:section];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [_inputItem becomeFirstResponder];
}

- (bool)inputIsValid:(NSString *)text
{
    if (_sentEmail != nil)
        return text.length != 0;
    return text.length >= TGLoginEmailMinimumLength && [text rangeOfString:@"@"].location != NSNotFound;
}

- (void)inputChanged:(NSString *)text
{
    self.navigationItem.rightBarButtonItem.enabled = [self inputIsValid:text];
    if (_sentEmail != nil && _codeLength > 0 && (NSInteger)text.length == _codeLength)
        [self donePressed];
}

- (void)donePressed
{
    NSString *text = [_inputItem.username stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (_requesting || ![self inputIsValid:text])
        return;
    _requesting = true;
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.3];
    SSignal *signal = _sentEmail == nil ? [TGPrivacySignals sendLoginEmailCode:text] : [TGPrivacySignals verifyLoginEmailWithCode:text];
    __weak TGLoginEmailController *weakSelf = self;
    [_disposable setDisposable:[[signal deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *result)
    {
        [progressWindow dismiss:true];
        __strong TGLoginEmailController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_requesting = false;
        if (strongSelf->_sentEmail == nil)
            [strongSelf openCodeForEmail:text result:result];
        else
            [strongSelf finish];
    } error:^(id error)
    {
        [progressWindow dismiss:true];
        __strong TGLoginEmailController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_requesting = false;
        [TGPrivacyInterface presentNotice:[TGLoginEmailController messageForError:error]];
    } completed:nil]];
}

- (void)openCodeForEmail:(NSString *)email result:(TGTLDynamicObject *)result
{
    TGLoginEmailController *controller = [[TGLoginEmailController alloc] initWithSentEmail:email pattern:[result stringField:@"email_pattern"] codeLength:[result int32Field:@"length"] completion:_completion];
    [self.navigationController pushViewController:controller animated:true];
}

- (void)finish
{
    [self.view endEditing:true];
    UIViewController *previousController = nil;
    for (UIViewController *controller in self.navigationController.viewControllers)
    {
        if ([controller isKindOfClass:[TGLoginEmailController class]])
            break;
        previousController = controller;
    }
    if (_completion != nil)
        _completion();
    if (previousController != nil)
        [self.navigationController popToViewController:previousController animated:true];
    [TGPrivacyInterface presentNotice:TGLocalized(@"LoginEmail.Success.Text")];
}

+ (NSString *)messageForError:(id)error
{
    NSString *type = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
    if ([type hasPrefix:@"FLOOD_WAIT"] || [type isEqualToString:@"PHONE_PASSWORD_FLOOD"])
        return TGLocalized(@"Login.CodeFloodError");
    if ([type isEqualToString:@"EMAIL_INVALID"])
        return TGLocalized(@"TwoStepAuth.EmailInvalid");
    if ([type isEqualToString:@"EMAIL_NOT_ALLOWED"])
        return TGLocalized(@"Login.EmailNotAllowedError");
    if ([type isEqualToString:@"CODE_INVALID"] || [type isEqualToString:@"EMAIL_CODE_INVALID"])
        return TGLocalized(@"TwoStepAuth.RecoveryCodeInvalid");
    if ([type isEqualToString:@"EMAIL_VERIFY_EXPIRED"])
        return TGLocalized(@"Login.CodeExpiredError");
    return TGLocalized(@"Login.UnknownError");
}

@end
