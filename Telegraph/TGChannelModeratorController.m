#import "TGChannelModeratorController.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGProgressSpinnerView.h"

#import "TGCheckCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGHeaderCollectionItem.h"
#import "TGDatabase.h"
#import "TGChannelManagementSignals.h"
#import "TGButtonCollectionItem.h"

#import "TGChannelModeratorCollectionItem.h"

#import "TGSwitchCollectionItem.h"
#import "TGUsernameCollectionItem.h"
#import "TGPasswordPromptController.h"
#import "TGPeerSettingsSignals.h"
#import "TGCustomAlertView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGTelegraph.h"

#import "TGPresentation.h"

@interface TGChannelModeratorController () {
    TGConversation *_conversation;
    TGUser *_user;
    TGCachedConversationMember *_originalMember;
    TGChannelAdminRights *_baseRights;
    
    TGSwitchCollectionItem *_canAddAdmins;
    NSMutableArray *_rightItems;
    NSMutableArray *_rightFlags;
    
    TGUsernameCollectionItem *_rankItem;
    
    TGCommentCollectionItem *_rightsInfoItem;
    
    id<SDisposable> _disposable;
    TGActivityIndicatorView *_activityIndicator;
    bool _receivedMember;
    
    bool _isPreview;
}

@end

@implementation TGChannelModeratorController

- (instancetype)initWithConversation:(TGConversation *)conversation user:(TGUser *)user currentSignal:(SSignal *)currentSignal {
    self = [super init];
    if (self != nil) {
        _conversation = conversation;
        _user = user;
        
        self.title = TGLocalized(@"Channel.Moderator.Title");
        
        __weak TGChannelModeratorController *weakSelf = self;
        _disposable = [[currentSignal deliverOn:[SQueue mainQueue]] startWithNext:^(TGCachedConversationMember *current) {
            __strong TGChannelModeratorController *strongSelf = weakSelf;
            if (strongSelf != nil) {
                [strongSelf resetSections:current];
            }
        }];
    }
    return self;
}

- (void)resetSections:(TGCachedConversationMember *)current {
    _receivedMember = true;
    
    _originalMember = current;
    
    TGCachedConversationMember *sourceMember = [[TGCachedConversationMember alloc] initWithUid:TGTelegraphInstance.clientUserId isCreator:_conversation.channelRole == TGChannelRoleCreator adminRights:_conversation.channelAdminRights bannedRights:nil timestamp:0 inviterId:0 adminInviterId:0 kickedById:0 adminCanManage:false];
    
    TGConversation *conversation = _conversation;
    
    TGChannelAdminRights *adminRights = [[TGChannelAdminRights alloc] initWithCanChangeInfo:sourceMember.isCreator || sourceMember.adminRights.canChangeInfo canPostMessages:!conversation.isChannelGroup && (sourceMember.isCreator || sourceMember.adminRights.canPostMessages) canEditMessages:!conversation.isChannelGroup && (sourceMember.isCreator || sourceMember.adminRights.canEditMessages) canDeleteMessages:sourceMember.isCreator || sourceMember.adminRights.canDeleteMessages canBanUsers:conversation.isChannelGroup && (sourceMember.isCreator || sourceMember.adminRights.canBanUsers) canInviteUsers:conversation.isChannelGroup && (sourceMember.isCreator || sourceMember.adminRights.canInviteUsers) canChangeInviteLink:conversation.isChannelGroup && (sourceMember.isCreator || sourceMember.adminRights.canChangeInviteLink) canPinMessages:conversation.isChannelGroup && (sourceMember.isCreator || sourceMember.adminRights.canPinMessages) canAddAdmins:false canManageDirectMessages:!conversation.isChannelGroup && (sourceMember.isCreator || sourceMember.adminRights.canManageDirectMessages) canManageCalls:sourceMember.isCreator || sourceMember.adminRights.canManageCalls];
    if (current.adminRights != nil) {
        adminRights = current.adminRights;
    }
    TGCachedConversationMember *_member = [[TGCachedConversationMember alloc] initWithUid:_user.uid isCreator:false adminRights:adminRights bannedRights:nil timestamp:0 inviterId:0 adminInviterId:0 kickedById:0 adminCanManage:false];
    
    bool isPreview = _originalMember != nil && !sourceMember.isCreator && (current.adminRights != nil && current.adminInviterId != sourceMember.uid);
    _isPreview = isPreview;
    
    if (isPreview) {
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(cancelPressed)]];
    } else {
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)]];
    }
    
    TGChannelModeratorCollectionItem *userItem = [[TGChannelModeratorCollectionItem alloc] init];
    userItem.user = _user;
    TGCollectionMenuSection *userSection = [[TGCollectionMenuSection alloc] initWithItems:@[userItem]];
    UIEdgeInsets insets = userSection.insets;
    insets.top = 35.0f;
    userSection.insets = insets;
    [self.menuSections addSection:userSection];
    
    __weak TGChannelModeratorController *weakSelf = self;
    
    _baseRights = _member.adminRights;
    _rightItems = [[NSMutableArray alloc] init];
    _rightFlags = [[NSMutableArray alloc] init];
    
    bool isGroup = conversation.isChannelGroup;
    bool (^sourceHas)(TGChannelAdminRightsFlags) = ^bool(TGChannelAdminRightsFlags flag) {
        return isPreview || sourceMember.isCreator || [sourceMember.adminRights hasFlag:flag];
    };
    
    NSMutableArray *rightsItems = [[NSMutableArray alloc] init];
    [rightsItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:[TGLocalized(@"Channel.EditAdmin.PermissionsHeader") uppercaseString]]];
    
    void (^addRight)(NSString *, TGChannelAdminRightsFlags) = ^(NSString *title, TGChannelAdminRightsFlags flag) {
        __strong TGChannelModeratorController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        TGSwitchCollectionItem *item = [[TGSwitchCollectionItem alloc] initWithTitle:title isOn:[strongSelf->_baseRights hasFlag:flag]];
        item.isPermission = true;
        [strongSelf->_rightItems addObject:item];
        [strongSelf->_rightFlags addObject:@(flag)];
        [rightsItems addObject:item];
    };
    
    if (sourceHas(TGChannelAdminRightsChangeInfo))
        addRight(isGroup ? TGLocalized(@"Group.EditAdmin.PermissionChangeInfo") : TGLocalized(@"Channel.EditAdmin.PermissionChangeInfo"), TGChannelAdminRightsChangeInfo);
    if (!isGroup && sourceHas(TGChannelAdminRightsPostMessages))
        addRight(TGLocalized(@"Channel.EditAdmin.PermissionPostMessages"), TGChannelAdminRightsPostMessages);
    if (!isGroup && sourceHas(TGChannelAdminRightsEditMessages))
        addRight(TGLocalized(@"Channel.EditAdmin.PermissionEditMessages"), TGChannelAdminRightsEditMessages);
    if (sourceHas(TGChannelAdminRightsDeleteMessages))
        addRight(TGLocalized(@"Channel.EditAdmin.PermissionDeleteMessages"), TGChannelAdminRightsDeleteMessages);
    if (isGroup && sourceHas(TGChannelAdminRightsBanUsers))
        addRight(TGLocalized(@"Channel.EditAdmin.PermissionBanUsers"), TGChannelAdminRightsBanUsers);
    if (sourceHas(TGChannelAdminRightsInviteUsers))
        addRight(TGLocalized(@"Channel.EditAdmin.PermissionInviteUsers"), TGChannelAdminRightsInviteUsers);
    if (isGroup && sourceHas(TGChannelAdminRightsPinMessages))
        addRight(TGLocalized(@"Channel.EditAdmin.PermissionPinMessages"), TGChannelAdminRightsPinMessages);
    if (isGroup && conversation.isForum && sourceHas(TGChannelAdminRightsManageTopics))
        addRight(TGLocalized(@"Channel.EditAdmin.PermissionManageTopics"), TGChannelAdminRightsManageTopics);
    if (sourceHas(TGChannelAdminRightsPostStories))
        addRight(TGLocalized(@"Channel.EditAdmin.PermissionPostStories"), TGChannelAdminRightsPostStories);
    if (sourceHas(TGChannelAdminRightsEditStories))
        addRight(TGLocalized(@"Channel.EditAdmin.PermissionEditStories"), TGChannelAdminRightsEditStories);
    if (sourceHas(TGChannelAdminRightsDeleteStories))
        addRight(TGLocalized(@"Channel.EditAdmin.PermissionDeleteStories"), TGChannelAdminRightsDeleteStories);
    if (sourceHas(TGChannelAdminRightsManageCalls))
        addRight(TGLocalized(@"Channel.AdminLog.CanManageCalls"), TGChannelAdminRightsManageCalls);
    if (!isGroup && conversation.directMessagesEnabled && sourceHas(TGChannelAdminRightsManageDirectMessages))
        addRight(TGLocalized(@"Channel.EditAdmin.PermissionManageDirectMessages"), TGChannelAdminRightsManageDirectMessages);
    if (isGroup && sourceHas(TGChannelAdminRightsAnonymous))
        addRight(TGLocalized(@"Channel.EditAdmin.PermissionAnonymous"), TGChannelAdminRightsAnonymous);
    
    _rightsInfoItem = [[TGCommentCollectionItem alloc] initWithText:@""];
    _canAddAdmins = nil;
    if (sourceHas(TGChannelAdminRightsAddAdmins)) {
        addRight(TGLocalized(@"Channel.EditAdmin.PermissionAddAdmins"), TGChannelAdminRightsAddAdmins);
        _canAddAdmins = _rightItems.lastObject;
        _canAddAdmins.toggled = ^(__unused bool value, __unused TGSwitchCollectionItem *item) {
            __strong TGChannelModeratorController *strongSelf = weakSelf;
            if (strongSelf) {
                [strongSelf updateAccessLevelHelp];
            }
        };
        [rightsItems addObject:_rightsInfoItem];
    }
    
    if (isPreview) {
        for (id item in rightsItems) {
            if ([item isKindOfClass:[TGSwitchCollectionItem class]]) {
                ((TGSwitchCollectionItem *)item).isEnabled = false;
            }
        }
    } else {
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)]];
    }
    
    TGCollectionMenuSection *rightsSection = [[TGCollectionMenuSection alloc] initWithItems:rightsItems];
    [self.menuSections addSection:rightsSection];
    
    if (isGroup) {
        _rankItem = [[TGUsernameCollectionItem alloc] init];
        _rankItem.placeholder = TGLocalized(_user.uid == TGTelegraphInstance.clientUserId && sourceMember.isCreator ? @"Channel.EditAdmin.RankOwnerPlaceholder" : @"Channel.EditAdmin.RankAdminPlaceholder");
        _rankItem.username = current.rank;
        _rankItem.usernameValid = true;
        _rankItem.clearable = !isPreview;
        _rankItem.shouldChangeText = ^bool(NSString *text) {
            return !isPreview && text.length <= 16;
        };
        TGCollectionMenuSection *rankSection = [[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"Channel.EditAdmin.RankHeader")],
            _rankItem,
            [[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"Channel.EditAdmin.RankInfo")]
        ]];
        [self.menuSections addSection:rankSection];
    }
    
    if (sourceMember.isCreator && !isPreview && _user.uid != TGTelegraphInstance.clientUserId && _user.kind == TGUserKindGeneric) {
        TGButtonCollectionItem *transferItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(isGroup ? @"Channel.EditAdmin.TransferGroupOwnership" : @"Channel.EditAdmin.TransferChannelOwnership") action:@selector(transferOwnershipPressed)];
        transferItem.titleColor = self.presentation.pallete.collectionMenuAccentColor;
        transferItem.deselectAutomatically = true;
        TGCollectionMenuSection *transferSection = [[TGCollectionMenuSection alloc] initWithItems:@[transferItem]];
        [self.menuSections addSection:transferSection];
    }
    
    if (_originalMember != nil && (sourceMember.isCreator || _originalMember.adminCanManage)) {
        TGButtonCollectionItem *dismissItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"Channel.Moderator.AccessLevelRevoke") action:@selector(dismissPressed)];
        dismissItem.titleColor = self.presentation.pallete.collectionMenuDestructiveColor;
        TGCollectionMenuSection *dismissModeratorSection = [[TGCollectionMenuSection alloc] initWithItems:@[dismissItem]];
        [self.menuSections addSection:dismissModeratorSection];
    }
    
    [self updateAccessLevelHelp];
    
    if (self.isViewLoaded) {
        [_activityIndicator removeFromSuperview];
        self.collectionView.alpha = 1.0f;
        [self.collectionView reloadData];
    }
}

- (void)updateAccessLevelHelp {
    if (_user.uid == TGTelegraphInstance.clientUserId) {
        [_rightsInfoItem setFormattedText:@""];
    } else if (_isPreview) {
        [_rightsInfoItem setFormattedText:TGLocalized(@"Channel.EditAdmin.CannotEdit")];
    } else if (_canAddAdmins.isOn) {
        [_rightsInfoItem setFormattedText:TGLocalized(@"Channel.EditAdmin.PermissinAddAdminOn")];
    } else {
        [_rightsInfoItem setFormattedText:TGLocalized(@"Channel.EditAdmin.PermissinAddAdminOff")];
    }
    
    [self.collectionLayout invalidateLayout];
    [self.collectionView layoutSubviews];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    
    if (!_receivedMember) {
        _activityIndicator = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
        _activityIndicator.frame = CGRectMake(CGFloor((self.view.frame.size.width - _activityIndicator.frame.size.width) / 2.0f), CGFloor((self.view.frame.size.height - _activityIndicator.frame.size.height) / 2.0f), _activityIndicator.frame.size.width, _activityIndicator.frame.size.height);
        _activityIndicator.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleBottomMargin;
        _activityIndicator.color = self.presentation.pallete.secondaryTextColor;
        [_activityIndicator startAnimating];
        [self.view addSubview:_activityIndicator];
        
        self.collectionView.alpha = 0.0f;
    }
}

- (void)cancelPressed {
    if (_done) {
        _done(nil, nil);
    }
}

- (void)donePressed {
    if (_done) {
        int32_t flags = [_baseRights tlFlags] & ~TGChannelAdminRightsChangeInviteLink;
        for (NSUInteger i = 0; i < _rightItems.count; i++) {
            int32_t flag = [_rightFlags[i] intValue];
            if (((TGSwitchCollectionItem *)_rightItems[i]).isOn)
                flags |= flag;
            else
                flags &= ~flag;
        }
        TGChannelAdminRights *rights = [[TGChannelAdminRights alloc] initWithFlags:flags];
        NSString *rank = nil;
        if (_rankItem != nil) {
            NSString *updatedRank = [_rankItem.username stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (!TGStringCompare(updatedRank.length == 0 ? nil : updatedRank, _originalMember.rank.length == 0 ? nil : _originalMember.rank))
                rank = updatedRank == nil ? @"" : updatedRank;
        }
        if (_originalMember != nil && rank == nil && [[_originalMember adminRights] isEqual:rights]) {
            _done(nil, nil);
            return;
        }
        _done(rights, rank);
    }
}

- (void)transferOwnershipPressed {
    NSString *message = [NSString stringWithFormat:TGLocalized(_conversation.isChannelGroup ? @"Channel.EditAdmin.TransferGroupConfirm" : @"Channel.EditAdmin.TransferChannelConfirm"), _user.displayName, _conversation.chatTitle];
    __weak TGChannelModeratorController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Channel.EditAdmin.TransferTitle") message:message cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Channel.EditAdmin.TransferAction") destructive:true completionBlock:^(bool okButtonPressed) {
        __strong TGChannelModeratorController *strongSelf = weakSelf;
        if (strongSelf == nil || !okButtonPressed)
            return;
        TGPasswordPromptController *passwordController = [[TGPasswordPromptController alloc] initWithTitle:TGLocalized(@"Channel.EditAdmin.TransferTitle") info:TGLocalized(@"Channel.EditAdmin.TransferPasswordInfo")];
        __weak TGPasswordPromptController *weakPasswordController = passwordController;
        passwordController.completion = ^(NSString *password) {
            __strong TGChannelModeratorController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf _transferOwnershipWithPassword:password passwordController:weakPasswordController];
        };
        [strongSelf.navigationController pushViewController:passwordController animated:true];
    } disableKeyboardWorkaround:false];
}

- (void)_transferOwnershipWithPassword:(NSString *)password passwordController:(TGPasswordPromptController *)passwordController {
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [progressWindow show:true];
    __weak TGChannelModeratorController *weakSelf = self;
    __weak TGPasswordPromptController *weakPasswordController = passwordController;
    [[[[TGPeerSettingsSignals transferOwnershipPeerId:_conversation.conversationId accessHash:_conversation.accessHash userId:_user.uid password:password] deliverOn:[SQueue mainQueue]] onDispose:^{
        TGDispatchOnMainThread(^{
            [progressWindow dismiss:true];
        });
    }] startWithNext:nil error:^(id error) {
        NSString *errorType = [error isKindOfClass:[NSString class]] ? error : @"";
        NSString *message = TGLocalized(@"Login.UnknownError");
        if ([errorType isEqualToString:@"PASSWORD_HASH_INVALID"])
            message = TGLocalized(@"Channel.EditAdmin.TransferErrorPassword");
        else if ([errorType isEqualToString:@"PASSWORD_MISSING"])
            message = TGLocalized(@"Channel.EditAdmin.TransferErrorNoPassword");
        else if ([errorType hasPrefix:@"PASSWORD_TOO_FRESH"] || [errorType hasPrefix:@"SESSION_TOO_FRESH"])
            message = TGLocalized(@"Channel.EditAdmin.TransferErrorTooFresh");
        else if ([errorType isEqualToString:@"CHANNELS_ADMIN_PUBLIC_TOO_MUCH"] || [errorType isEqualToString:@"ADMINS_TOO_MUCH"])
            message = TGLocalized(@"Channel.EditAdmin.TransferErrorTooMuch");
        [TGCustomAlertView presentAlertWithTitle:nil message:message cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:^{
        __strong TGChannelModeratorController *strongSelf = weakSelf;
        __strong TGPasswordPromptController *strongPasswordController = weakPasswordController;
        if (strongPasswordController != nil)
            [strongSelf.navigationController popViewControllerAnimated:false];
        if (strongSelf != nil && strongSelf->_done != nil)
            strongSelf->_done(nil, nil);
    }];
}

- (void)dismissPressed {
    if (_revoke) {
        _revoke();
    }
}

@end
