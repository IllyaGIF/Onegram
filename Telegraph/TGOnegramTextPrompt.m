#import "TGOnegramTextPrompt.h"

#import <objc/message.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@interface TGOnegramTextPrompt () <UIAlertViewDelegate>
{
    void (^_completion)(NSString *);
    void (^_loginCompletion)(NSString *, NSString *);
    UIAlertView *_alertView;
}

@end

static NSMutableSet *TGOnegramActiveTextPrompts = nil;

@implementation TGOnegramTextPrompt

+ (UITextField *)textFieldOfAlertView:(UIAlertView *)alertView
{
    return [self textFieldOfAlertView:alertView index:0];
}

+ (UITextField *)textFieldOfAlertView:(UIAlertView *)alertView index:(NSInteger)index
{
    SEL selector = NSSelectorFromString(@"textFieldAtIndex:");
    if (![alertView respondsToSelector:selector])
        return nil;
    return ((UITextField *(*)(id, SEL, NSInteger))objc_msgSend)(alertView, selector, index);
}

+ (void)presentLoginWithTitle:(NSString *)title login:(NSString *)login completion:(void (^)(NSString *login, NSString *password))completion
{
    if (![self available])
    {
        if (completion)
            completion(nil, nil);
        return;
    }
    TGOnegramTextPrompt *prompt = [[TGOnegramTextPrompt alloc] init];
    prompt->_loginCompletion = [completion copy];
    UIAlertView *alertView = [[UIAlertView alloc] initWithTitle:title message:nil delegate:prompt cancelButtonTitle:TGLocalized(@"Common.Cancel") otherButtonTitles:TGLocalized(@"Common.OK"), nil];
    [alertView setValue:@3 forKey:@"alertViewStyle"];
    UITextField *loginField = [TGOnegramTextPrompt textFieldOfAlertView:alertView index:0];
    loginField.text = login;
    loginField.autocorrectionType = UITextAutocorrectionTypeNo;
    loginField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    prompt->_alertView = alertView;
    if (TGOnegramActiveTextPrompts == nil)
        TGOnegramActiveTextPrompts = [[NSMutableSet alloc] init];
    [TGOnegramActiveTextPrompts addObject:prompt];
    [alertView show];
}

+ (bool)available
{
    return iosMajorVersion() >= 5;
}

+ (void)presentWithTitle:(NSString *)title placeholder:(NSString *)placeholder text:(NSString *)text completion:(void (^)(NSString *value))completion
{
    if (![self available])
    {
        if (completion)
            completion(nil);
        return;
    }
    TGOnegramTextPrompt *prompt = [[TGOnegramTextPrompt alloc] init];
    prompt->_completion = [completion copy];
    UIAlertView *alertView = [[UIAlertView alloc] initWithTitle:title message:nil delegate:prompt cancelButtonTitle:TGLocalized(@"Common.Cancel") otherButtonTitles:TGLocalized(@"Common.OK"), nil];
    [alertView setValue:@1 forKey:@"alertViewStyle"];
    UITextField *field = [TGOnegramTextPrompt textFieldOfAlertView:alertView];
    field.placeholder = placeholder;
    field.text = text;
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    prompt->_alertView = alertView;
    if (TGOnegramActiveTextPrompts == nil)
        TGOnegramActiveTextPrompts = [[NSMutableSet alloc] init];
    [TGOnegramActiveTextPrompts addObject:prompt];
    [alertView show];
}

- (void)alertView:(UIAlertView *)alertView didDismissWithButtonIndex:(NSInteger)buttonIndex
{
    bool cancelled = buttonIndex == alertView.cancelButtonIndex;
    NSString *value = cancelled ? nil : [TGOnegramTextPrompt textFieldOfAlertView:alertView].text;
    NSString *password = cancelled || _loginCompletion == nil ? nil : [TGOnegramTextPrompt textFieldOfAlertView:alertView index:1].text;
    void (^completion)(NSString *) = _completion;
    void (^loginCompletion)(NSString *, NSString *) = _loginCompletion;
    _completion = nil;
    _loginCompletion = nil;
    alertView.delegate = nil;
    _alertView = nil;
    [TGOnegramActiveTextPrompts removeObject:self];
    if (completion)
        completion(value);
    if (loginCompletion)
        loginCompletion(value, password);
}

@end
