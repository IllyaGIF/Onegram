#import "TGProxyDetailsController.h"

#import "TGHeaderCollectionItem.h"
#import "TGCheckCollectionItem.h"
#import "TGUsernameCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGCommentCollectionItem.h"

#import "TGCustomAlertView.h"

#import "TGProxyItem.h"
#import "TGOnegramProxyTools.h"
#import "TGOnegramTextPrompt.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "../OnegramPlatform/OGPlatformUIKit.h"

#include <ctype.h>

@interface TGProxyDetailsController ()
{
    bool _editing;
    
    TGCheckCollectionItem *_socksItem;
    TGCheckCollectionItem *_telegramItem;
    
    TGUsernameCollectionItem *_addressItem;
    TGUsernameCollectionItem *_portItem;
    
    TGHeaderCollectionItem *_credentialsItem;
    TGUsernameCollectionItem *_usernameItem;
    TGUsernameCollectionItem *_passwordItem;
    TGUsernameCollectionItem *_secretItem;
    TGCommentCollectionItem *_adNoticeItem;
    
    TGCollectionMenuSection *_typeSection;
    TGCollectionMenuSection *_connectionSection;
    TGCollectionMenuSection *_authSection;
    
    TGButtonCollectionItem *_shareItem;
    TGCollectionMenuSection *_shareSection;
    TGProxyItem *_ogProxy;
    TGButtonCollectionItem *_ogRenameItem;
}
@end

static bool TGProxySecretIsValid(NSString *secret)
{
    static const NSUInteger shortestSecretLength = 32;
    NSUInteger length = secret.length;
    if (length < shortestSecretLength || (length & 1) != 0)
        return false;
    for (NSUInteger i = 0; i < length; i++)
    {
        unichar character = [secret characterAtIndex:i];
        if (character > 0x7f || !isxdigit(character))
            return false;
    }
    return true;
}

@implementation TGProxyDetailsController

- (instancetype)initWithProxy:(TGProxyItem *)proxy
{
    self = [super init];
    if (self != nil)
    {
        self.title = proxy == nil ? TGLocalized(@"SocksProxySetup.AddProxyTitle") : TGLocalized(@"SocksProxySetup.ProxyDetailsTitle");
        
        if (proxy == nil)
        {
            [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)]];
            [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)]];
        }
        else
        {
            _editing = true;
            [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)]];
        }
        
        CGFloat minimalInset = 100.0f;
        
        __weak TGProxyDetailsController *weakSelf = self;
        
        void (^checkFields)(NSString *) = ^(NSString *__unused value) {
            __strong TGProxyDetailsController *strongSelf = weakSelf;
            if (strongSelf != nil) {
                [strongSelf checkInputValues];
            }
        };
        
        void (^focusOnNextItem)(TGUsernameCollectionItem *) = ^(TGUsernameCollectionItem *currentItem) {
            __strong TGProxyDetailsController *strongSelf = weakSelf;
            if (strongSelf != nil) {
                [strongSelf focusOnNextItem:currentItem];
            }
        };
        
        _socksItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"SocksProxySetup.ProxySocks5") action:@selector(socksPressed)];
        _telegramItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"SocksProxySetup.ProxyTelegram") action:@selector(telegramPressed)];
        
        if (proxy != nil)
        {
            _socksItem.isChecked = !proxy.isMTProxy;
            _telegramItem.isChecked = proxy.isMTProxy;
        }
        else
        {
            _socksItem.isChecked = true;
        }
        
        _typeSection = [[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"SocksProxySetup.ProxyType")],
            _socksItem,
            _telegramItem
        ]];
        [self.menuSections addSection:_typeSection];
        
        _addressItem = [[TGUsernameCollectionItem alloc] init];
        _addressItem.title = TGLocalized(@"SocksProxySetup.Hostname");
        _addressItem.placeholder = TGLocalized(@"SocksProxySetup.HostnamePlaceholder");
        if (proxy.server != nil) {
            _addressItem.username = proxy.server;
        } else {
            _addressItem.username = @"";
        }
        _addressItem.minimalInset = minimalInset;
        _addressItem.usernameChanged = checkFields;
        _addressItem.usernameValid = true;
        _addressItem.returnPressed = focusOnNextItem;
        
        _portItem = [[TGUsernameCollectionItem alloc] init];
        _portItem.title = TGLocalized(@"SocksProxySetup.Port");
        _portItem.placeholder = TGLocalized(@"SocksProxySetup.PortPlaceholder");
        if (proxy.port != 0) {
            _portItem.username = [NSString stringWithFormat:@"%d", (int)proxy.port];
        } else {
            _portItem.username = @"";
        }
        _portItem.minimalInset = minimalInset;
        _portItem.usernameChanged = checkFields;
        _portItem.usernameValid = true;
        _portItem.returnPressed = focusOnNextItem;
        _portItem.keyboardType = UIKeyboardTypeNumberPad;
        
        _connectionSection = [[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"SocksProxySetup.Connection")],
            _addressItem,
            _portItem
        ]];
        [self.menuSections addSection:_connectionSection];

        _usernameItem = [[TGUsernameCollectionItem alloc] init];
        _usernameItem.title = TGLocalized(@"SocksProxySetup.Username");
        _usernameItem.placeholder = TGLocalized(@"SocksProxySetup.UsernamePlaceholder");
        if (proxy.username != nil) {
            _usernameItem.username = proxy.username;
        } else {
            _usernameItem.username = @"";
        }
        _usernameItem.minimalInset = minimalInset;
        _usernameItem.usernameChanged = checkFields;
        _usernameItem.usernameValid = true;
        _usernameItem.returnPressed = focusOnNextItem;
        
        _passwordItem = [[TGUsernameCollectionItem alloc] init];
        _passwordItem.title = TGLocalized(@"SocksProxySetup.Password");
        _passwordItem.placeholder = TGLocalized(@"SocksProxySetup.PasswordPlaceholder");
        _passwordItem.secureEntry = true;
        if (proxy.password != nil) {
            _passwordItem.username = proxy.password;
        } else {
            _passwordItem.username = @"";
        }
        _passwordItem.minimalInset = minimalInset;
        _passwordItem.usernameChanged = checkFields;
        _passwordItem.usernameValid = true;
        _passwordItem.returnPressed = focusOnNextItem;
        
        _secretItem = [[TGUsernameCollectionItem alloc] init];
        _secretItem.title = TGLocalized(@"SocksProxySetup.Secret");
        _secretItem.placeholder = TGLocalized(@"SocksProxySetup.SecretPlaceholder");
        _secretItem.keyboardType = UIKeyboardTypeASCIICapable;
        if (proxy.secret != nil) {
            _secretItem.username = proxy.secret;
        }
        _secretItem.minimalInset = minimalInset;
        _secretItem.usernameChanged = checkFields;
        _secretItem.usernameValid = true;
        _secretItem.returnPressed = focusOnNextItem;
        
        _adNoticeItem = [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"SocksProxySetup.AdNoticeHelp")];
        
        _credentialsItem = [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"SocksProxySetup.Credentials")];
        _authSection = [[TGCollectionMenuSection alloc] initWithItems:@[_credentialsItem]];
        [self.menuSections addSection:_authSection];
        
        _shareItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"Conversation.ContextMenuShare") action:@selector(sharePressed)];
        _shareItem.deselectAutomatically = true;
        _shareSection = [[TGCollectionMenuSection alloc] initWithItems:@[_shareItem]];
        [self.menuSections addSection:_shareSection];

        _ogProxy = proxy;
        if (proxy != nil)
        {
            NSMutableArray *toolItems = [[NSMutableArray alloc] init];
            if ([TGOnegramTextPrompt available])
            {
                _ogRenameItem = [[TGButtonCollectionItem alloc] initWithTitle:[self og_renameTitle] action:@selector(og_renamePressed)];
                _ogRenameItem.deselectAutomatically = true;
                [toolItems addObject:_ogRenameItem];
            }
            TGButtonCollectionItem *infoItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramProxy.AddressInfo") action:@selector(og_addressInfoPressed)];
            infoItem.deselectAutomatically = true;
            [toolItems addObject:infoItem];
            [toolItems addObject:[[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"OnegramProxy.AddressInfoHelp")]];
            [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:toolItems]];
        }
        
        if (self.menuSections.sections.count != 0) {
            UIEdgeInsets topSectionInsets = ((TGCollectionMenuSection *)self.menuSections.sections[0]).insets;
            topSectionInsets.top = 32.0f;
            ((TGCollectionMenuSection *)self.menuSections.sections[0]).insets = topSectionInsets;
        }
        
        [self updateSectionsAnimated:false];
        [self checkInputValues];
    }
    return self;
}

- (void)updateSectionsAnimated:(bool)animated
{
    bool isTelegram = _telegramItem.isChecked;
    bool changed = false;
    
    _credentialsItem.title = isTelegram ? TGLocalized(@"SocksProxySetup.RequiredCredentials") : TGLocalized(@"SocksProxySetup.Credentials");
    
    if (animated)
        [self.menuSections beginRecordingChanges];
    
    NSUInteger credentialsSectionIndex = [self.menuSections.sections indexOfObject:_authSection];
    NSUInteger indexOfSecretItem = [self.menuSections.sections[credentialsSectionIndex] indexOfItem:_secretItem];
    NSUInteger indexOfAdItem = [self.menuSections.sections[credentialsSectionIndex] indexOfItem:_adNoticeItem];
    NSUInteger indexOfUsernameItem = [self.menuSections.sections[credentialsSectionIndex] indexOfItem:_usernameItem];
    NSUInteger indexOfPasswordItem = [self.menuSections.sections[credentialsSectionIndex] indexOfItem:_passwordItem];
    
    if (isTelegram)
    {
        if (indexOfPasswordItem != NSNotFound)
            [self.menuSections deleteItemFromSection:credentialsSectionIndex atIndex:indexOfPasswordItem];
        if (indexOfUsernameItem != NSNotFound)
            [self.menuSections deleteItemFromSection:credentialsSectionIndex atIndex:indexOfUsernameItem];
        if (indexOfSecretItem == NSNotFound)
        {
            [self.menuSections insertItem:_secretItem toSection:credentialsSectionIndex atIndex:1];
            [self.menuSections addItemToSection:credentialsSectionIndex item:_adNoticeItem];
        }
    }
    else
    {
        if (indexOfSecretItem != NSNotFound)
        {
            [self.menuSections deleteItemFromSection:credentialsSectionIndex atIndex:indexOfAdItem];
            [self.menuSections deleteItemFromSection:credentialsSectionIndex atIndex:indexOfSecretItem];
        }
        if (indexOfUsernameItem == NSNotFound)
            [self.menuSections insertItem:_usernameItem toSection:credentialsSectionIndex atIndex:1];
        if (indexOfPasswordItem == NSNotFound)
            [self.menuSections insertItem:_passwordItem toSection:credentialsSectionIndex atIndex:2];
    }
    
    if (animated)
        [self.menuSections commitRecordedChanges:self.collectionView];
    else if (changed)
        [self.collectionView reloadData];
}

- (NSString *)og_renameTitle {
    NSString *name = [TGOnegramProxyTools nameForProxy:_ogProxy];
    return name.length != 0 ? [[NSString alloc] initWithFormat:TGLocalized(@"OnegramProxy.RenameCurrent"), name] : TGLocalized(@"OnegramProxy.Rename");
}

- (void)og_renamePressed {
    __weak TGProxyDetailsController *weakSelf = self;
    [TGOnegramTextPrompt presentWithTitle:TGLocalized(@"OnegramProxy.Rename") placeholder:_ogProxy.server text:[TGOnegramProxyTools nameForProxy:_ogProxy] completion:^(NSString *value) {
        __strong TGProxyDetailsController *strongSelf = weakSelf;
        if (strongSelf == nil || value == nil)
            return;
        [TGOnegramProxyTools setName:value forProxy:strongSelf->_ogProxy];
        strongSelf->_ogRenameItem.title = [strongSelf og_renameTitle];
    }];
}

- (void)og_addressInfoPressed {
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.1];
    NSString *server = _addressItem.username.length != 0 ? _addressItem.username : _ogProxy.server;
    [[[TGOnegramProxyTools addressInfoForServer:server] deliverOn:[SQueue mainQueue]] startWithNext:^(NSString *info) {
        [progressWindow dismiss:true];
        [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"OnegramProxy.AddressInfo") message:info cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } error:^(id error) {
        [progressWindow dismiss:true];
        NSString *message = [error isKindOfClass:[NSString class]] && ((NSString *)error).length != 0 ? [[NSString alloc] initWithFormat:@"%@ (%@)", TGLocalized(@"OnegramProxy.AddressInfoFailed"), error] : TGLocalized(@"OnegramProxy.AddressInfoFailed");
        [TGCustomAlertView presentAlertWithTitle:nil message:message cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil];
}

- (void)cancelPressed {
    [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
}

- (void)donePressed {
    if (_editing)
        [self.navigationController popViewControllerAnimated:true];
    else
        [self.presentingViewController dismissViewControllerAnimated:true completion:nil];

    if (self.completionBlock != nil)
        self.completionBlock([[TGProxyItem alloc] initWithServer:_addressItem.username port:(uint16_t)[_portItem.username intValue] username:_usernameItem.username password:_passwordItem.username secret:_secretItem.username]);
}

- (void)checkInputValues {
    bool ready = false;
    bool hasConnection = _addressItem.username.length != 0 && _portItem.username.length != 0;
    if (_socksItem.isChecked)
    {
        ready = hasConnection;
    }
    else if (_telegramItem.isChecked)
    {
        ready = hasConnection && TGProxySecretIsValid(_secretItem.username);
    }
    self.navigationItem.rightBarButtonItem.enabled = ready;
    _shareItem.highlightable = ready;
    _shareItem.enabled = ready;
}

- (void)focusOnNextItem:(TGCollectionItem *)currentItem {
    bool foundCurrent = false;
    for (TGCollectionMenuSection *section in self.menuSections.sections) {
        for (TGCollectionItem *item in section.items) {
            if (item == currentItem) {
                foundCurrent = true;
            } else if (foundCurrent) {
                if ([item isKindOfClass:[TGUsernameCollectionItem class]]) {
                    [(TGUsernameCollectionItem *)item becomeFirstResponder];
                    
                    NSIndexPath *indexPath = [self indexPathForItem:item];
                    if (indexPath != nil) {
                        [self.collectionView scrollToItemAtIndexPath:indexPath atScrollPosition:UICollectionViewScrollPositionCenteredVertically animated:true];
                        [self.collectionView layoutSubviews];
                        if ([item isKindOfClass:[TGUsernameCollectionItem class]]) {
                            [((TGUsernameCollectionItem *)item) becomeFirstResponder];
                        }
                    }
                    
                    return;
                }
            }
        }
    }
    
    [self.view endEditing:true];
}

- (void)sharePressed {
    NSMutableString *result = nil;
    if (_socksItem.isChecked)
    {
        result = [[NSMutableString alloc] initWithFormat:@"https://t.me/socks?server=%@&port=%@", [TGStringUtils stringByEscapingForActorURL:_addressItem.username], [TGStringUtils stringByEscapingForURL:_portItem.username]];
        if (_usernameItem.username.length != 0) {
            [result appendFormat:@"&user=%@&pass=%@", [TGStringUtils stringByEscapingForURL:_usernameItem.username], [TGStringUtils stringByEscapingForURL:_passwordItem.username]];
        }
    }
    else if (_telegramItem.isChecked)
    {
        result = [[NSMutableString alloc] initWithFormat:@"https://t.me/proxy?server=%@&port=%@", [TGStringUtils stringByEscapingForActorURL:_addressItem.username], [TGStringUtils stringByEscapingForURL:_portItem.username]];
        [result appendFormat:@"&secret=%@", [TGStringUtils stringByEscapingForURL:_secretItem.username]];
    }
    else
    {
        return;
    }
    
    NSURL *url = [NSURL URLWithString:result];
    if (TGShareItemsViaLegacyPasteboard(@[url]))
        return;

    UIView *sourceView = nil;
    CGRect sourceRect = CGRectZero;
    if (iosMajorVersion() >= 8 && [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad)
    {
        sourceView = [_shareItem boundView];
        sourceRect = sourceView.bounds;
    }
    OGPlatformPresentActivityItems(self, @[url], sourceView, sourceRect, nil, UIPopoverArrowDirectionAny, nil);
}

- (void)socksPressed
{
    _socksItem.isChecked = true;
    _telegramItem.isChecked = false;
    [self checkInputValues];
    [self updateSectionsAnimated:true];
}

- (void)telegramPressed
{
    _socksItem.isChecked = false;
    _telegramItem.isChecked = true;
    [self checkInputValues];
    [self updateSectionsAnimated:true];
}

@end
