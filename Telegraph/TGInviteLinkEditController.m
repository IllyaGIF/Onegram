#import "TGInviteLinkEditController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "../OnegramRuntime/OGRemoteClock.h"

#import "TGDatabase.h"
#import "TGChatInviteLink.h"
#import "TGChatInviteLinkSignals.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGCheckCollectionItem.h"
#import "TGVariantCollectionItem.h"
#import "TGSwitchCollectionItem.h"
#import "TGUsernameCollectionItem.h"

#import "TGCustomAlertView.h"
#import "TGPickerSheet.h"
#import "TGPresentation.h"

typedef enum {
    TGInviteLinkExpireHour = 0,
    TGInviteLinkExpireDay = 1,
    TGInviteLinkExpireWeek = 2,
    TGInviteLinkExpireNone = 3,
    TGInviteLinkExpireCustom = 4
} TGInviteLinkExpireMode;

static NSArray *TGInviteLinkUsageValues(void) {
    return @[@1, @10, @50, @100, @0];
}

@interface TGInviteLinkEditController () {
    int64_t _peerId;
    int64_t _accessHash;
    TGChatInviteLink *_link;
    void (^_completion)(TGChatInviteLink *);
    bool _isBroadcast;
    
    TGInviteLinkExpireMode _expireMode;
    int32_t _customExpireDate;
    int32_t _usageLimit;
    bool _requestNeeded;
    NSString *_title;
    
    TGUsernameCollectionItem *_titleItem;
    TGSwitchCollectionItem *_requestItem;
    TGCommentCollectionItem *_requestCommentItem;
    NSArray *_expireItems;
    TGVariantCollectionItem *_customExpireItem;
    NSArray *_usageItems;
    TGUsernameCollectionItem *_customUsageItem;
    
    TGPickerSheet *_pickerSheet;
    SMetaDisposable *_disposable;
}

@end

@implementation TGInviteLinkEditController

- (instancetype)initWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash link:(TGChatInviteLink *)link completion:(void (^)(TGChatInviteLink *))completion {
    self = [super init];
    if (self != nil) {
        _peerId = peerId;
        _accessHash = accessHash;
        _link = link;
        _completion = [completion copy];
        _disposable = [[SMetaDisposable alloc] init];
        
        TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:peerId];
        _isBroadcast = TGPeerIdIsChannel(peerId) && !conversation.isChannelGroup;
        
        _title = link.title;
        _requestNeeded = link.requestNeeded;
        _usageLimit = link.usageLimit;
        if (link != nil && link.expireDate != 0) {
            _expireMode = TGInviteLinkExpireCustom;
            _customExpireDate = link.expireDate;
        } else {
            _expireMode = TGInviteLinkExpireNone;
        }
        
        self.title = TGLocalized(link == nil ? @"InviteLink.Edit.CreateTitle" : @"InviteLink.Edit.EditTitle");
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)]];
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(link == nil ? @"InviteLink.Edit.Create" : @"InviteLink.Edit.Save") style:UIBarButtonItemStyleDone target:self action:@selector(savePressed)]];
        
        __weak TGInviteLinkEditController *weakSelf = self;
        
        _titleItem = [[TGUsernameCollectionItem alloc] init];
        _titleItem.placeholder = TGLocalized(@"InviteLink.Edit.NamePlaceholder");
        _titleItem.username = _title;
        _titleItem.usernameValid = true;
        _titleItem.clearable = true;
        _titleItem.autocapitalizationType = UITextAutocapitalizationTypeSentences;
        _titleItem.shouldChangeText = ^bool(NSString *text) {
            return text.length <= 32;
        };
        _titleItem.usernameChanged = ^(NSString *text) {
            __strong TGInviteLinkEditController *strongSelf = weakSelf;
            if (strongSelf != nil)
                strongSelf->_title = text;
        };
        
        _requestItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.Edit.RequestApproval") isOn:_requestNeeded];
        _requestItem.toggled = ^(bool value, __unused TGSwitchCollectionItem *item) {
            __strong TGInviteLinkEditController *strongSelf = weakSelf;
            if (strongSelf != nil) {
                strongSelf->_requestNeeded = value;
                [strongSelf _rebuild];
            }
        };
        _requestCommentItem = [[TGCommentCollectionItem alloc] initWithFormattedText:@""];
        
        NSArray *expireTitles = @[TGLocalized(@"InviteLink.Edit.ExpireHour"), TGLocalized(@"InviteLink.Edit.ExpireDay"), TGLocalized(@"InviteLink.Edit.ExpireWeek"), TGLocalized(@"InviteLink.Edit.NoLimit")];
        NSMutableArray *expireItems = [[NSMutableArray alloc] init];
        for (NSString *title in expireTitles) {
            [expireItems addObject:[[TGCheckCollectionItem alloc] initWithTitle:title action:@selector(expireItemPressed:)]];
        }
        _expireItems = expireItems;
        _customExpireItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.Edit.Custom") action:@selector(customExpirePressed)];
        _customExpireItem.deselectAutomatically = true;
        
        NSMutableArray *usageItems = [[NSMutableArray alloc] init];
        for (NSNumber *value in TGInviteLinkUsageValues()) {
            NSString *title = [value intValue] == 0 ? TGLocalized(@"InviteLink.Edit.NoLimit") : [NSString stringWithFormat:@"%d", [value intValue]];
            [usageItems addObject:[[TGCheckCollectionItem alloc] initWithTitle:title action:@selector(usageItemPressed:)]];
        }
        _usageItems = usageItems;
        
        _customUsageItem = [[TGUsernameCollectionItem alloc] init];
        _customUsageItem.placeholder = TGLocalized(@"InviteLink.Edit.CustomUsagePlaceholder");
        _customUsageItem.keyboardType = UIKeyboardTypeNumberPad;
        _customUsageItem.usernameValid = true;
        _customUsageItem.clearable = true;
        if (_usageLimit != 0 && ![TGInviteLinkUsageValues() containsObject:@(_usageLimit)])
            _customUsageItem.username = [NSString stringWithFormat:@"%d", _usageLimit];
        _customUsageItem.shouldChangeText = ^bool(NSString *text) {
            if (text.length > 6)
                return false;
            NSCharacterSet *nonDigits = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
            return [text rangeOfCharacterFromSet:nonDigits].location == NSNotFound;
        };
        _customUsageItem.usernameChanged = ^(NSString *text) {
            __strong TGInviteLinkEditController *strongSelf = weakSelf;
            if (strongSelf != nil && text.length != 0) {
                strongSelf->_usageLimit = [text intValue];
                [strongSelf _updateChecks];
            }
        };
        
        [self _rebuild];
    }
    return self;
}

- (void)dealloc {
    [_disposable dispose];
}

- (void)_updateChecks {
    for (NSUInteger i = 0; i < _expireItems.count; i++) {
        ((TGCheckCollectionItem *)_expireItems[i]).isChecked = (NSUInteger)_expireMode == i;
    }
    if (_expireMode == TGInviteLinkExpireCustom && _customExpireDate != 0)
        _customExpireItem.variant = [TGDateUtils stringForPreciseDate:_customExpireDate];
    else
        _customExpireItem.variant = @"";
    
    NSArray *usageValues = TGInviteLinkUsageValues();
    bool customUsage = _customUsageItem.username.length != 0;
    for (NSUInteger i = 0; i < _usageItems.count; i++) {
        ((TGCheckCollectionItem *)_usageItems[i]).isChecked = !customUsage && [usageValues[i] intValue] == _usageLimit;
    }
    
    NSString *requestKey = _requestNeeded ? (_isBroadcast ? @"InviteLink.Edit.RequestApprovalOnChannel" : @"InviteLink.Edit.RequestApprovalOnGroup") : (_isBroadcast ? @"InviteLink.Edit.RequestApprovalOffChannel" : @"InviteLink.Edit.RequestApprovalOffGroup");
    [_requestCommentItem setFormattedText:TGLocalized(requestKey)];
}

- (void)_rebuild {
    while (self.menuSections.sections.count != 0) {
        [self.menuSections deleteSection:0];
    }
    
    TGCollectionMenuSection *titleSection = [[TGCollectionMenuSection alloc] initWithItems:@[
        [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.Edit.NameHeader")],
        _titleItem,
        [[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"InviteLink.Edit.NameInfo")]
    ]];
    titleSection.insets = UIEdgeInsetsMake(32.0f, 0.0f, 0.0f, 0.0f);
    [self.menuSections addSection:titleSection];
    
    TGCollectionMenuSection *requestSection = [[TGCollectionMenuSection alloc] initWithItems:@[_requestItem, _requestCommentItem]];
    requestSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
    [self.menuSections addSection:requestSection];
    
    NSMutableArray *expireSectionItems = [[NSMutableArray alloc] init];
    [expireSectionItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.Edit.LimitDuration")]];
    [expireSectionItems addObjectsFromArray:_expireItems];
    [expireSectionItems addObject:_customExpireItem];
    [expireSectionItems addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"InviteLink.Edit.LimitDurationInfo")]];
    TGCollectionMenuSection *expireSection = [[TGCollectionMenuSection alloc] initWithItems:expireSectionItems];
    expireSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
    [self.menuSections addSection:expireSection];
    
    if (!_requestNeeded) {
        NSMutableArray *usageSectionItems = [[NSMutableArray alloc] init];
        [usageSectionItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.Edit.LimitUsage")]];
        [usageSectionItems addObjectsFromArray:_usageItems];
        [usageSectionItems addObject:_customUsageItem];
        [usageSectionItems addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"InviteLink.Edit.LimitUsageInfo")]];
        TGCollectionMenuSection *usageSection = [[TGCollectionMenuSection alloc] initWithItems:usageSectionItems];
        usageSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:usageSection];
    }
    
    if (_link != nil && !_link.revoked) {
        TGButtonCollectionItem *revokeItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"GroupInfo.InviteLink.RevokeLink") action:@selector(revokePressed)];
        revokeItem.titleColor = self.presentation.pallete.collectionMenuDestructiveColor;
        revokeItem.deselectAutomatically = true;
        TGCollectionMenuSection *revokeSection = [[TGCollectionMenuSection alloc] initWithItems:@[revokeItem]];
        revokeSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 32.0f, 0.0f);
        [self.menuSections addSection:revokeSection];
    }
    
    [self _updateChecks];
    [self.collectionView reloadData];
}

- (void)expireItemPressed:(TGCheckCollectionItem *)item {
    NSUInteger index = [_expireItems indexOfObject:item];
    if (index == NSNotFound)
        return;
    _expireMode = (TGInviteLinkExpireMode)index;
    [self _updateChecks];
}

- (void)customExpirePressed {
    [self.view endEditing:true];
    __weak TGInviteLinkEditController *weakSelf = self;
    _pickerSheet = [[TGPickerSheet alloc] initWithDateSelection:^(NSTimeInterval item) {
        __strong TGInviteLinkEditController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        int32_t date = (int32_t)item;
        if (date > (int32_t)OGRemoteClockTime()) {
            strongSelf->_expireMode = TGInviteLinkExpireCustom;
            strongSelf->_customExpireDate = date;
        } else {
            strongSelf->_expireMode = TGInviteLinkExpireNone;
        }
        [strongSelf _updateChecks];
    } banTimeout:true];
    _pickerSheet.emptyValue = TGLocalized(@"InviteLink.Edit.NoLimit");
    [_pickerSheet show];
}

- (void)usageItemPressed:(TGCheckCollectionItem *)item {
    NSUInteger index = [_usageItems indexOfObject:item];
    if (index == NSNotFound)
        return;
    _usageLimit = [TGInviteLinkUsageValues()[index] intValue];
    _customUsageItem.username = @"";
    [_customUsageItem resignFirstResponder];
    [self _updateChecks];
}

- (int32_t)_expireDate {
    int32_t now = (int32_t)OGRemoteClockTime();
    switch (_expireMode) {
        case TGInviteLinkExpireHour:
            return now + 60 * 60;
        case TGInviteLinkExpireDay:
            return now + 60 * 60 * 24;
        case TGInviteLinkExpireWeek:
            return now + 60 * 60 * 24 * 7;
        case TGInviteLinkExpireCustom:
            return _customExpireDate;
        default:
            return 0;
    }
}

- (void)cancelPressed {
    [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
}

- (void)savePressed {
    [self.view endEditing:true];
    
    NSString *title = [_title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    int32_t usageLimit = _requestNeeded ? 0 : _usageLimit;
    SSignal *signal = nil;
    if (_link == nil)
        signal = [TGChatInviteLinkSignals createInviteLinkForPeerId:_peerId accessHash:_accessHash title:title expireDate:[self _expireDate] usageLimit:usageLimit requestNeeded:_requestNeeded];
    else
        signal = [TGChatInviteLinkSignals editInviteLinkForPeerId:_peerId accessHash:_accessHash link:_link.link title:title expireDate:[self _expireDate] usageLimit:usageLimit requestNeeded:_requestNeeded];
    
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [progressWindow show:true];
    __weak TGInviteLinkEditController *weakSelf = self;
    [_disposable setDisposable:[[[signal deliverOn:[SQueue mainQueue]] onDispose:^{
        TGDispatchOnMainThread(^{
            [progressWindow dismiss:true];
        });
    }] startWithNext:^(TGChatInviteLink *link) {
        __strong TGInviteLinkEditController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if (strongSelf->_completion != nil)
            strongSelf->_completion(link);
        [strongSelf.presentingViewController dismissViewControllerAnimated:true completion:nil];
    } error:^(__unused id error) {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

- (void)revokePressed {
    __weak TGInviteLinkEditController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"InviteLink.RevokeAlert") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"InviteLink.RevokeAction") destructive:true completionBlock:^(bool okButtonPressed) {
        __strong TGInviteLinkEditController *strongSelf = weakSelf;
        if (strongSelf != nil && okButtonPressed)
            [strongSelf _revoke];
    } disableKeyboardWorkaround:false];
}

- (void)_revoke {
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [progressWindow show:true];
    __weak TGInviteLinkEditController *weakSelf = self;
    [_disposable setDisposable:[[[[TGChatInviteLinkSignals revokeInviteLinkForPeerId:_peerId accessHash:_accessHash link:_link.link] deliverOn:[SQueue mainQueue]] onDispose:^{
        TGDispatchOnMainThread(^{
            [progressWindow dismiss:true];
        });
    }] startWithNext:^(TGChatInviteLinkRevocation *revocation) {
        __strong TGInviteLinkEditController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if (strongSelf->_completion != nil)
            strongSelf->_completion(revocation.revokedLink);
        [strongSelf.presentingViewController dismissViewControllerAnimated:true completion:nil];
    } error:^(__unused id error) {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

@end
