#import "TGInviteLinksController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "TGChannelManagementSignals.h"
#import "TGGroupManagementSignals.h"
#import "TGChatInviteLink.h"
#import "TGChatInviteLinkSignals.h"
#import "TGInviteLinkActions.h"
#import "TGInviteLinkDetailsController.h"
#import "TGInviteLinkEditController.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGVariantCollectionItem.h"
#import "TGGroupInfoShareLinkLinkItem.h"
#import "TGInviteLinkCollectionItem.h"
#import "TGUserSubtitleCollectionItem.h"

#import "TGCustomAlertView.h"
#import "TGPresentation.h"

static const int32_t TGInviteLinksPageSize = 50;

@interface TGInviteLinksController () {
    int64_t _peerId;
    int64_t _accessHash;
    int64_t _adminId;
    bool _isSelf;
    bool _isBroadcast;
    bool _canManageOtherAdmins;
    
    TGChatInviteLink *_primaryLink;
    NSArray *_activeLinks;
    int32_t _activeCount;
    NSArray *_revokedLinks;
    int32_t _revokedCount;
    NSArray *_admins;
    bool _loaded;
    
    SMetaDisposable *_loadDisposable;
    SMetaDisposable *_moreDisposable;
    SMetaDisposable *_actionDisposable;
    
    TGActivityIndicatorView *_activityIndicator;
    TGButtonCollectionItem *_shareItem;
}

@end

@implementation TGInviteLinksController

- (instancetype)initWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash adminId:(int64_t)adminId {
    self = [super init];
    if (self != nil) {
        _peerId = peerId;
        _accessHash = accessHash;
        _adminId = adminId == 0 ? TGTelegraphInstance.clientUserId : adminId;
        _isSelf = _adminId == TGTelegraphInstance.clientUserId;
        
        TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:peerId];
        _isBroadcast = TGPeerIdIsChannel(peerId) && !conversation.isChannelGroup;
        _canManageOtherAdmins = TGPeerIdIsChannel(peerId) ? conversation.channelRole == TGChannelRoleCreator : conversation.isCreator;
        
        if (_isSelf) {
            self.title = TGLocalized(@"InviteLink.Title");
        } else {
            TGUser *admin = [TGDatabaseInstance() loadUser:_adminId];
            self.title = admin.displayName.length != 0 ? admin.displayName : TGLocalized(@"InviteLink.Title");
        }
        
        _loadDisposable = [[SMetaDisposable alloc] init];
        _moreDisposable = [[SMetaDisposable alloc] init];
        _actionDisposable = [[SMetaDisposable alloc] init];
        
        [self _reload];
    }
    return self;
}

- (void)dealloc {
    [_loadDisposable dispose];
    [_moreDisposable dispose];
    [_actionDisposable dispose];
}

- (void)loadView {
    [super loadView];
    
    if (!_loaded) {
        _activityIndicator = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
        _activityIndicator.color = self.presentation.pallete.collectionMenuSpinnerColor;
        _activityIndicator.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
        _activityIndicator.frame = CGRectMake(CGFloor((self.view.frame.size.width - _activityIndicator.frame.size.width) / 2.0f), CGFloor((self.view.frame.size.height - _activityIndicator.frame.size.height) / 2.0f), _activityIndicator.frame.size.width, _activityIndicator.frame.size.height);
        [_activityIndicator startAnimating];
        [self.view addSubview:_activityIndicator];
        self.collectionView.alpha = 0.0f;
    }
}

- (void)_reload {
    SSignal *activeSignal = [TGChatInviteLinkSignals inviteLinksForPeerId:_peerId accessHash:_accessHash adminId:_adminId revoked:false offset:nil limit:TGInviteLinksPageSize];
    SSignal *revokedSignal = [TGChatInviteLinkSignals inviteLinksForPeerId:_peerId accessHash:_accessHash adminId:_adminId revoked:true offset:nil limit:TGInviteLinksPageSize];
    SSignal *adminsSignal = (_isSelf && _canManageOtherAdmins) ? [[TGChatInviteLinkSignals invitingAdminsForPeerId:_peerId accessHash:_accessHash] catch:^SSignal *(__unused id error) {
        return [SSignal single:@[]];
    }] : [SSignal single:@[]];
    
    __weak TGInviteLinksController *weakSelf = self;
    [_loadDisposable setDisposable:[[[SSignal combineSignals:@[activeSignal, revokedSignal, adminsSignal]] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *results) {
        __strong TGInviteLinksController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        TGChatInviteLinkList *active = results[0];
        TGChatInviteLinkList *revoked = results[1];
        [strongSelf _applyActiveLinks:active.links count:active.count append:false];
        strongSelf->_revokedLinks = revoked.links;
        strongSelf->_revokedCount = revoked.count;
        NSMutableArray *admins = [[NSMutableArray alloc] init];
        for (TGChatInviteAdmin *admin in results[2]) {
            if (admin.adminId != TGTelegraphInstance.clientUserId)
                [admins addObject:admin];
        }
        strongSelf->_admins = admins;
        strongSelf->_loaded = true;
        if (strongSelf->_primaryLink == nil && strongSelf->_isSelf)
            [strongSelf _generatePrimaryLink];
        [strongSelf _rebuild];
    } error:^(__unused id error) {
        __strong TGInviteLinksController *strongSelf = weakSelf;
        if (strongSelf != nil) {
            strongSelf->_loaded = true;
            [strongSelf _rebuild];
        }
    } completed:nil]];
}

- (void)_applyActiveLinks:(NSArray *)links count:(int32_t)count append:(bool)append {
    NSMutableArray *activeLinks = append ? [[NSMutableArray alloc] initWithArray:_activeLinks] : [[NSMutableArray alloc] init];
    if (!append)
        _primaryLink = nil;
    for (TGChatInviteLink *link in links) {
        if (link.permanent && _primaryLink == nil)
            _primaryLink = link;
        else if (![activeLinks containsObject:link])
            [activeLinks addObject:link];
    }
    _activeLinks = activeLinks;
    _activeCount = count;
}

- (void)_generatePrimaryLink {
    SSignal *signal = TGPeerIdIsChannel(_peerId) ? [TGChannelManagementSignals exportChannelInvitationLink:_peerId accessHash:_accessHash] : [TGGroupManagementSignals exportGroupInvitationLink:TGGroupIdFromPeerId(_peerId)];
    __weak TGInviteLinksController *weakSelf = self;
    [_actionDisposable setDisposable:[[signal deliverOn:[SQueue mainQueue]] startWithNext:^(__unused id next) {
        __strong TGInviteLinksController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf _reload];
    }]];
}

- (int32_t)_primaryOffset {
    return _primaryLink != nil ? 1 : 0;
}

- (void)_rebuild {
    if (_loaded && _activityIndicator != nil) {
        [_activityIndicator stopAnimating];
        [_activityIndicator removeFromSuperview];
        _activityIndicator = nil;
        self.collectionView.alpha = 1.0f;
    }
    
    while (self.menuSections.sections.count != 0) {
        [self.menuSections deleteSection:0];
    }
    
    __weak TGInviteLinksController *weakSelf = self;
    void (^openLink)(TGChatInviteLink *) = ^(TGChatInviteLink *link) {
        __strong TGInviteLinksController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf _openLink:link];
    };
    
    if (_primaryLink != nil) {
        NSMutableArray *items = [[NSMutableArray alloc] init];
        [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.InviteLink")]];
        TGGroupInfoShareLinkLinkItem *linkItem = [[TGGroupInfoShareLinkLinkItem alloc] init];
        linkItem.text = _primaryLink.link;
        [items addObject:linkItem];
        [items addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(_isBroadcast ? @"InviteLink.PrimaryLinkHelpChannel" : @"InviteLink.PrimaryLinkHelpGroup")]];
        TGCollectionMenuSection *linkSection = [[TGCollectionMenuSection alloc] initWithItems:items];
        linkSection.insets = UIEdgeInsetsMake(32.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:linkSection];
        
        NSMutableArray *actionItems = [[NSMutableArray alloc] init];
        TGButtonCollectionItem *copyItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"GroupInfo.InviteLink.CopyLink") action:@selector(copyPrimaryPressed)];
        copyItem.deselectAutomatically = true;
        [actionItems addObject:copyItem];
        _shareItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"GroupInfo.InviteLink.ShareLink") action:@selector(sharePrimaryPressed)];
        _shareItem.deselectAutomatically = true;
        [actionItems addObject:_shareItem];
        TGVariantCollectionItem *joinedItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.Joined") variant:[NSString stringWithFormat:@"%d", _primaryLink.usage] action:@selector(primaryJoinedPressed)];
        joinedItem.deselectAutomatically = true;
        [actionItems addObject:joinedItem];
        if (_isSelf || _canManageOtherAdmins) {
            TGButtonCollectionItem *revokeItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"GroupInfo.InviteLink.RevokeLink") action:@selector(revokePrimaryPressed)];
            revokeItem.titleColor = self.presentation.pallete.collectionMenuDestructiveColor;
            revokeItem.deselectAutomatically = true;
            [actionItems addObject:revokeItem];
        }
        TGCollectionMenuSection *actionSection = [[TGCollectionMenuSection alloc] initWithItems:actionItems];
        actionSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:actionSection];
    }
    
    if (_isSelf || _activeLinks.count != 0) {
        NSMutableArray *items = [[NSMutableArray alloc] init];
        [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.AdditionalLinks")]];
        if (_isSelf) {
            TGButtonCollectionItem *createItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.Create") action:@selector(createPressed)];
            createItem.titleColor = self.presentation.pallete.collectionMenuAccentColor;
            createItem.deselectAutomatically = true;
            [items addObject:createItem];
        }
        for (TGChatInviteLink *link in _activeLinks) {
            [items addObject:[[TGInviteLinkCollectionItem alloc] initWithLink:link selected:openLink]];
        }
        if ((int32_t)_activeLinks.count + [self _primaryOffset] < _activeCount) {
            TGButtonCollectionItem *moreItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.ShowMore") action:@selector(loadMoreActivePressed)];
            moreItem.titleColor = self.presentation.pallete.collectionMenuAccentColor;
            moreItem.deselectAutomatically = true;
            [items addObject:moreItem];
        }
        if (_isSelf)
            [items addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"InviteLink.CreateInfo")]];
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
        section.insets = UIEdgeInsetsMake(32.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:section];
    }
    
    if (_admins.count != 0) {
        NSMutableArray *items = [[NSMutableArray alloc] init];
        [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.OtherAdminsLinks")]];
        for (TGChatInviteAdmin *admin in _admins) {
            TGUser *user = [TGDatabaseInstance() loadUser:admin.adminId];
            if (user == nil)
                continue;
            int64_t adminId = admin.adminId;
            TGUserSubtitleCollectionItem *item = [[TGUserSubtitleCollectionItem alloc] initWithUser:user subtitle:[effectiveLocalization() getPluralized:@"InviteLink.AdminInvites" count:admin.invitesCount] selected:^(__unused TGUserSubtitleCollectionItem *item) {
                __strong TGInviteLinksController *strongSelf = weakSelf;
                if (strongSelf != nil)
                    [strongSelf _openAdminLinks:adminId];
            }];
            item.showsDisclosure = true;
            [items addObject:item];
        }
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
        section.insets = UIEdgeInsetsMake(32.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:section];
    }
    
    if (_revokedLinks.count != 0) {
        NSMutableArray *items = [[NSMutableArray alloc] init];
        [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.RevokedLinks")]];
        TGButtonCollectionItem *deleteAllItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.DeleteAllRevokedLinks") action:@selector(deleteAllRevokedPressed)];
        deleteAllItem.titleColor = self.presentation.pallete.collectionMenuDestructiveColor;
        deleteAllItem.deselectAutomatically = true;
        [items addObject:deleteAllItem];
        for (TGChatInviteLink *link in _revokedLinks) {
            [items addObject:[[TGInviteLinkCollectionItem alloc] initWithLink:link selected:openLink]];
        }
        if ((int32_t)_revokedLinks.count < _revokedCount) {
            TGButtonCollectionItem *moreItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.ShowMore") action:@selector(loadMoreRevokedPressed)];
            moreItem.titleColor = self.presentation.pallete.collectionMenuAccentColor;
            moreItem.deselectAutomatically = true;
            [items addObject:moreItem];
        }
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
        section.insets = UIEdgeInsetsMake(32.0f, 0.0f, 32.0f, 0.0f);
        [self.menuSections addSection:section];
    }
    
    [self.collectionView reloadData];
}

- (void)copyPrimaryPressed {
    [TGInviteLinkActions copyLink:_primaryLink.link];
}

- (void)sharePrimaryPressed {
    [TGInviteLinkActions shareLink:_primaryLink.link fromController:self sourceView:_shareItem.view];
}

- (void)primaryJoinedPressed {
    if (_primaryLink != nil)
        [self _openLink:_primaryLink];
}

- (void)revokePrimaryPressed {
    __weak TGInviteLinksController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"InviteLink.RevokePrimaryAlert") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"InviteLink.RevokeAction") destructive:true completionBlock:^(bool okButtonPressed) {
        __strong TGInviteLinksController *strongSelf = weakSelf;
        if (strongSelf != nil && okButtonPressed)
            [strongSelf _revokeLink:strongSelf->_primaryLink];
    } disableKeyboardWorkaround:false];
}

- (void)_revokeLink:(TGChatInviteLink *)link {
    if (link == nil)
        return;
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [progressWindow show:true];
    __weak TGInviteLinksController *weakSelf = self;
    [_actionDisposable setDisposable:[[[[TGChatInviteLinkSignals revokeInviteLinkForPeerId:_peerId accessHash:_accessHash link:link.link] deliverOn:[SQueue mainQueue]] onDispose:^{
        TGDispatchOnMainThread(^{
            [progressWindow dismiss:true];
        });
    }] startWithNext:^(__unused id next) {
        __strong TGInviteLinksController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf _reload];
    } error:^(__unused id error) {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

- (void)createPressed {
    __weak TGInviteLinksController *weakSelf = self;
    TGInviteLinkEditController *controller = [[TGInviteLinkEditController alloc] initWithPeerId:_peerId accessHash:_accessHash link:nil completion:^(__unused TGChatInviteLink *link) {
        __strong TGInviteLinksController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf _reload];
    }];
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[controller]];
    [self presentViewController:navigationController animated:true completion:nil];
}

- (void)_openLink:(TGChatInviteLink *)link {
    __weak TGInviteLinksController *weakSelf = self;
    TGInviteLinkDetailsController *controller = [[TGInviteLinkDetailsController alloc] initWithPeerId:_peerId accessHash:_accessHash link:link changed:^{
        __strong TGInviteLinksController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf _reload];
    }];
    [self.navigationController pushViewController:controller animated:true];
}

- (void)_openAdminLinks:(int64_t)adminId {
    TGInviteLinksController *controller = [[TGInviteLinksController alloc] initWithPeerId:_peerId accessHash:_accessHash adminId:adminId];
    [self.navigationController pushViewController:controller animated:true];
}

- (void)loadMoreActivePressed {
    TGChatInviteLink *offset = _activeLinks.lastObject;
    if (offset == nil)
        return;
    __weak TGInviteLinksController *weakSelf = self;
    [_moreDisposable setDisposable:[[[TGChatInviteLinkSignals inviteLinksForPeerId:_peerId accessHash:_accessHash adminId:_adminId revoked:false offset:offset limit:TGInviteLinksPageSize] deliverOn:[SQueue mainQueue]] startWithNext:^(TGChatInviteLinkList *list) {
        __strong TGInviteLinksController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf _applyActiveLinks:list.links count:list.count append:true];
        [strongSelf _rebuild];
    }]];
}

- (void)loadMoreRevokedPressed {
    TGChatInviteLink *offset = _revokedLinks.lastObject;
    if (offset == nil)
        return;
    __weak TGInviteLinksController *weakSelf = self;
    [_moreDisposable setDisposable:[[[TGChatInviteLinkSignals inviteLinksForPeerId:_peerId accessHash:_accessHash adminId:_adminId revoked:true offset:offset limit:TGInviteLinksPageSize] deliverOn:[SQueue mainQueue]] startWithNext:^(TGChatInviteLinkList *list) {
        __strong TGInviteLinksController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        NSMutableArray *revokedLinks = [[NSMutableArray alloc] initWithArray:strongSelf->_revokedLinks];
        for (TGChatInviteLink *link in list.links) {
            if (![revokedLinks containsObject:link])
                [revokedLinks addObject:link];
        }
        strongSelf->_revokedLinks = revokedLinks;
        strongSelf->_revokedCount = list.count;
        [strongSelf _rebuild];
    }]];
}

- (void)deleteAllRevokedPressed {
    __weak TGInviteLinksController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"InviteLink.DeleteAllRevokedLinksAlert") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"InviteLink.DeleteAction") destructive:true completionBlock:^(bool okButtonPressed) {
        __strong TGInviteLinksController *strongSelf = weakSelf;
        if (strongSelf != nil && okButtonPressed)
            [strongSelf _deleteAllRevoked];
    } disableKeyboardWorkaround:false];
}

- (void)_deleteAllRevoked {
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [progressWindow show:true];
    __weak TGInviteLinksController *weakSelf = self;
    [_actionDisposable setDisposable:[[[[TGChatInviteLinkSignals deleteRevokedInviteLinksForPeerId:_peerId accessHash:_accessHash adminId:_adminId] deliverOn:[SQueue mainQueue]] onDispose:^{
        TGDispatchOnMainThread(^{
            [progressWindow dismiss:true];
        });
    }] startWithNext:^(__unused id next) {
        __strong TGInviteLinksController *strongSelf = weakSelf;
        if (strongSelf != nil) {
            strongSelf->_revokedLinks = @[];
            strongSelf->_revokedCount = 0;
            [strongSelf _rebuild];
        }
    } error:^(__unused id error) {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

@end
