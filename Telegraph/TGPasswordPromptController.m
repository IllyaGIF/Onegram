#import "TGPasswordPromptController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGUsernameCollectionItem.h"

@interface TGPasswordPromptController () {
    TGUsernameCollectionItem *_passwordItem;
    UIBarButtonItem *_doneItem;
}

@end

@implementation TGPasswordPromptController

- (instancetype)initWithTitle:(NSString *)title info:(NSString *)info {
    self = [super init];
    if (self != nil) {
        self.title = title;
        
        _doneItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)];
        _doneItem.enabled = false;
        [self setRightBarButtonItem:_doneItem];
        
        __weak TGPasswordPromptController *weakSelf = self;
        _passwordItem = [[TGUsernameCollectionItem alloc] init];
        _passwordItem.placeholder = TGLocalized(@"PasswordPrompt.Placeholder");
        _passwordItem.secureEntry = true;
        _passwordItem.usernameValid = true;
        _passwordItem.returnKeyType = UIReturnKeyDone;
        _passwordItem.usernameChanged = ^(NSString *text) {
            __strong TGPasswordPromptController *strongSelf = weakSelf;
            if (strongSelf != nil)
                strongSelf->_doneItem.enabled = text.length != 0;
        };
        _passwordItem.returnPressed = ^(__unused TGUsernameCollectionItem *item) {
            __strong TGPasswordPromptController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf donePressed];
        };
        
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"PasswordPrompt.Header")],
            _passwordItem,
            [[TGCommentCollectionItem alloc] initWithFormattedText:info]
        ]];
        section.insets = UIEdgeInsetsMake(32.0f, 0.0f, 32.0f, 0.0f);
        [self.menuSections addSection:section];
    }
    return self;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    
    [_passwordItem becomeFirstResponder];
}

- (void)donePressed {
    NSString *password = _passwordItem.username;
    if (password.length == 0)
        return;
    [self.view endEditing:true];
    if (_completion != nil)
        _completion(password);
}

@end
