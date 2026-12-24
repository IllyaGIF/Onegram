#import "TGInviteLinkDetailsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "../OnegramRuntime/OGRemoteClock.h"

#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "TGInterfaceManager.h"
#import "TGChatInviteLink.h"
#import "TGChatInviteLinkSignals.h"
#import "TGInviteLinkActions.h"
#import "TGInviteLinkEditController.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGVariantCollectionItem.h"
#import "TGGroupInfoShareLinkLinkItem.h"
#import "TGUserSubtitleCollectionItem.h"
#import "TGInviteLinkCollectionItem.h"

#import "TGCustomAlertView.h"
#import "TGCustomActionSheet.h"
#import "TGPresentation.h"

static const int32_t TGInviteLinkDetailsPageSize = 50;

@interface TGInviteLinkDetailsController () {
    int64_t _peerId;
    int64_t _accessHash;
    TGChatInviteLink *_link;
    void (^_changed)(void);
    bool _isBroadcast;
    
    NSArray *_importers;
    int32_t _importersCount;
    NSArray *_requesters;
    int32_t _requestersCount;
    
    TGButtonCollectionItem *_shareItem;
    
    SMetaDisposable *_loadDisposable;
    SMetaDisposable *_moreDisposable;
    SMetaDisposable *_actionDisposable;
}

@end

@implementation TGInviteLinkDetailsController

- (instancetype)initWithPeerId:(int64_t)peerId accessHash:(int64_t)accessHash link:(TGChatInviteLink *)link changed:(void (^)(void))changed {
    self = [super init];
    if (self != nil) {
        _peerId = peerId;
        _accessHash = accessHash;
        _link = link;
        _changed = [changed copy];
        
        TGConversation *conversation = [TGDatabaseInstance() loadConversationWithId:peerId];
        _isBroadcast = TGPeerIdIsChannel(peerId) && !conversation.isChannelGroup;
        
        _loadDisposable = [[SMetaDisposable alloc] init];
        _moreDisposable = [[SMetaDisposable alloc] init];
        _actionDisposable = [[SMetaDisposable alloc] init];
        
        [self _updateTitle];
        [self _rebuild];
        [self _reload];
    }
    return self;
}

- (void)dealloc {
    [_loadDisposable dispose];
    [_moreDisposable dispose];
    [_actionDisposable dispose];
}

- (void)_updateTitle {
    self.title = _link.title.length != 0 ? _link.title : TGLocalized(@"InviteLink.InviteLinkTitle");
    if (!_link.permanent && !_link.revoked)
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Edit") style:UIBarButtonItemStylePlain target:self action:@selector(editPressed)]];
    else
        [self setRightBarButtonItem:nil];
}

- (void)_notifyChanged {
    if (_changed != nil)
        _changed();
}

- (void)_reload {
    SSignal *linkSignal = [[TGChatInviteLinkSignals inviteLinkForPeerId:_peerId accessHash:_accessHash link:_link.link] catch:^SSignal *(__unused id error) {
        return [SSignal single:[NSNull null]];
    }];
    SSignal *importersSignal = [TGChatInviteLinkSignals importersForPeerId:_peerId accessHash:_accessHash link:_link.link requested:false query:nil offset:nil limit:TGInviteLinkDetailsPageSize];
    SSignal *requestersSignal = (_link.requestNeeded && !_link.revoked) ? [TGChatInviteLinkSignals importersForPeerId:_peerId accessHash:_accessHash link:_link.link requested:true query:nil offset:nil limit:TGInviteLinkDetailsPageSize] : [SSignal single:[NSNull null]];
    
    __weak TGInviteLinkDetailsController *weakSelf = self;
    [_loadDisposable setDisposable:[[[SSignal combineSignals:@[linkSignal, importersSignal, requestersSignal]] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *results) {
        __strong TGInviteLinkDetailsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if ([results[0] isKindOfClass:[TGChatInviteLink class]]) {
            strongSelf->_link = results[0];
            [strongSelf _updateTitle];
        }
        TGChatInviteImporterList *importers = results[1];
        strongSelf->_importers = importers.importers;
        strongSelf->_importersCount = importers.count;
        if ([results[2] isKindOfClass:[TGChatInviteImporterList class]]) {
            TGChatInviteImporterList *requesters = results[2];
            strongSelf->_requesters = requesters.importers;
            strongSelf->_requestersCount = requesters.count;
        } else {
            strongSelf->_requesters = nil;
            strongSelf->_requestersCount = 0;
        }
        [strongSelf _rebuild];
    }]];
}

- (void)_rebuild {
    while (self.menuSections.sections.count != 0) {
        [self.menuSections deleteSection:0];
    }
    
    int32_t now = (int32_t)OGRemoteClockTime();
    bool active = [_link isActiveAtTime:now];
    __weak TGInviteLinkDetailsController *weakSelf = self;
    
    NSMutableArray *linkItems = [[NSMutableArray alloc] init];
    [linkItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.InviteLink")]];
    TGGroupInfoShareLinkLinkItem *linkItem = [[TGGroupInfoShareLinkLinkItem alloc] init];
    linkItem.text = _link.link;
    [linkItems addObject:linkItem];
    [linkItems addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:[TGInviteLinkCollectionItem statusForLink:_link time:now]]];
    TGCollectionMenuSection *linkSection = [[TGCollectionMenuSection alloc] initWithItems:linkItems];
    linkSection.insets = UIEdgeInsetsMake(32.0f, 0.0f, 0.0f, 0.0f);
    [self.menuSections addSection:linkSection];
    
    if (active) {
        TGButtonCollectionItem *copyItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"GroupInfo.InviteLink.CopyLink") action:@selector(copyPressed)];
        copyItem.deselectAutomatically = true;
        _shareItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"GroupInfo.InviteLink.ShareLink") action:@selector(sharePressed)];
        _shareItem.deselectAutomatically = true;
        TGCollectionMenuSection *actionSection = [[TGCollectionMenuSection alloc] initWithItems:@[copyItem, _shareItem]];
        actionSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:actionSection];
    }
    
    NSMutableArray *infoItems = [[NSMutableArray alloc] init];
    if (_link.adminId != 0 && _link.adminId != TGTelegraphInstance.clientUserId) {
        TGUser *admin = [TGDatabaseInstance() loadUser:_link.adminId];
        if (admin != nil) {
            [infoItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.CreatedBy")]];
            int64_t adminId = admin.uid;
            [infoItems addObject:[[TGUserSubtitleCollectionItem alloc] initWithUser:admin subtitle:[TGDateUtils stringForPreciseDate:_link.date] selected:^(__unused TGUserSubtitleCollectionItem *item) {
                [[TGInterfaceManager instance] navigateToProfileOfUser:adminId];
            }]];
        }
    }
    if (_link.expireDate != 0) {
        TGVariantCollectionItem *expireItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized([_link isExpiredAtTime:now] ? @"InviteLink.ExpiredAt" : @"InviteLink.ExpiresAt") variant:[TGDateUtils stringForPreciseDate:_link.expireDate] action:nil];
        expireItem.selectable = false;
        expireItem.hideArrow = true;
        [infoItems addObject:expireItem];
    }
    if (_link.usageLimit != 0) {
        TGVariantCollectionItem *usageItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.UsageLimit") variant:[NSString stringWithFormat:@"%d / %d", _link.usage, _link.usageLimit] action:nil];
        usageItem.selectable = false;
        usageItem.hideArrow = true;
        [infoItems addObject:usageItem];
    }
    if (infoItems.count != 0) {
        TGCollectionMenuSection *infoSection = [[TGCollectionMenuSection alloc] initWithItems:infoItems];
        infoSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:infoSection];
    }
    
    if (_requesters.count != 0) {
        NSMutableArray *items = [[NSMutableArray alloc] init];
        [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:[effectiveLocalization() getPluralized:@"InviteLink.RequestedHeader" count:MAX(_requestersCount, (int32_t)_requesters.count)]]];
        for (TGChatInviteImporter *importer in _requesters) {
            TGUser *user = [TGDatabaseInstance() loadUser:importer.userId];
            if (user == nil)
                continue;
            int64_t userId = importer.userId;
            TGUserSubtitleCollectionItem *item = [[TGUserSubtitleCollectionItem alloc] initWithUser:user subtitle:[NSString stringWithFormat:TGLocalized(@"InviteLink.RequestedAt"), [TGDateUtils stringForMessageListDate:importer.date]] selected:^(__unused TGUserSubtitleCollectionItem *item) {
                __strong TGInviteLinkDetailsController *strongSelf = weakSelf;
                if (strongSelf != nil)
                    [strongSelf _requesterSelected:userId];
            }];
            item.comment = importer.about;
            [items addObject:item];
        }
        if (_requesters.count > 1) {
            TGButtonCollectionItem *approveAllItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(_isBroadcast ? @"JoinRequests.ApproveAllChannel" : @"JoinRequests.ApproveAllGroup") action:@selector(approveAllPressed)];
            approveAllItem.titleColor = self.presentation.pallete.collectionMenuAccentColor;
            approveAllItem.deselectAutomatically = true;
            [items addObject:approveAllItem];
            TGButtonCollectionItem *dismissAllItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"JoinRequests.DismissAll") action:@selector(dismissAllPressed)];
            dismissAllItem.titleColor = self.presentation.pallete.collectionMenuDestructiveColor;
            dismissAllItem.deselectAutomatically = true;
            [items addObject:dismissAllItem];
        }
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
        section.insets = UIEdgeInsetsMake(32.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:section];
    }
    
    NSMutableArray *joinedItems = [[NSMutableArray alloc] init];
    [joinedItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:_importersCount == 0 ? TGLocalized(@"InviteLink.JoinedHeaderNone") : [effectiveLocalization() getPluralized:@"InviteLink.JoinedHeader" count:_importersCount]]];
    for (TGChatInviteImporter *importer in _importers) {
        TGUser *user = [TGDatabaseInstance() loadUser:importer.userId];
        if (user == nil)
            continue;
        int64_t userId = importer.userId;
        TGUserSubtitleCollectionItem *item = [[TGUserSubtitleCollectionItem alloc] initWithUser:user subtitle:[NSString stringWithFormat:TGLocalized(@"InviteLink.JoinedAt"), [TGDateUtils stringForMessageListDate:importer.date]] selected:^(__unused TGUserSubtitleCollectionItem *item) {
            [[TGInterfaceManager instance] navigateToProfileOfUser:userId];
        }];
        [joinedItems addObject:item];
    }
    if ((int32_t)_importers.count < _importersCount) {
        TGButtonCollectionItem *moreItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.ShowMore") action:@selector(loadMorePressed)];
        moreItem.titleColor = self.presentation.pallete.collectionMenuAccentColor;
        moreItem.deselectAutomatically = true;
        [joinedItems addObject:moreItem];
    }
    if (_importers.count == 0)
        [joinedItems addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(_isBroadcast ? @"InviteLink.NoOneJoinedChannel" : @"InviteLink.NoOneJoinedGroup")]];
    TGCollectionMenuSection *joinedSection = [[TGCollectionMenuSection alloc] initWithItems:joinedItems];
    joinedSection.insets = UIEdgeInsetsMake(32.0f, 0.0f, 0.0f, 0.0f);
    [self.menuSections addSection:joinedSection];
    
    TGButtonCollectionItem *destructiveItem = nil;
    if (!_link.revoked)
        destructiveItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"GroupInfo.InviteLink.RevokeLink") action:@selector(revokePressed)];
    else
        destructiveItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.DeleteLink") action:@selector(deletePressed)];
    destructiveItem.titleColor = self.presentation.pallete.collectionMenuDestructiveColor;
    destructiveItem.deselectAutomatically = true;
    TGCollectionMenuSection *destructiveSection = [[TGCollectionMenuSection alloc] initWithItems:@[destructiveItem]];
    destructiveSection.insets = UIEdgeInsetsMake(32.0f, 0.0f, 32.0f, 0.0f);
    [self.menuSections addSection:destructiveSection];
    
    [self.collectionView reloadData];
}

- (void)copyPressed {
    [TGInviteLinkActions copyLink:_link.link];
}

- (void)sharePressed {
    [TGInviteLinkActions shareLink:_link.link fromController:self sourceView:_shareItem.view];
}

- (void)editPressed {
    __weak TGInviteLinkDetailsController *weakSelf = self;
    TGInviteLinkEditController *controller = [[TGInviteLinkEditController alloc] initWithPeerId:_peerId accessHash:_accessHash link:_link completion:^(TGChatInviteLink *link) {
        __strong TGInviteLinkDetailsController *strongSelf = weakSelf;
        if (strongSelf == nil || link == nil)
            return;
        strongSelf->_link = link;
        [strongSelf _updateTitle];
        [strongSelf _notifyChanged];
        [strongSelf _reload];
    }];
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[controller]];
    [self presentViewController:navigationController animated:true completion:nil];
}

- (void)loadMorePressed {
    TGChatInviteImporter *offset = _importers.lastObject;
    if (offset == nil)
        return;
    __weak TGInviteLinkDetailsController *weakSelf = self;
    [_moreDisposable setDisposable:[[[TGChatInviteLinkSignals importersForPeerId:_peerId accessHash:_accessHash link:_link.link requested:false query:nil offset:offset limit:TGInviteLinkDetailsPageSize] deliverOn:[SQueue mainQueue]] startWithNext:^(TGChatInviteImporterList *list) {
        __strong TGInviteLinkDetailsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        NSMutableArray *importers = [[NSMutableArray alloc] initWithArray:strongSelf->_importers];
        [importers addObjectsFromArray:list.importers];
        strongSelf->_importers = importers;
        strongSelf->_importersCount = list.count;
        [strongSelf _rebuild];
    }]];
}

- (void)_requesterSelected:(int64_t)userId {
    __weak TGInviteLinkDetailsController *weakSelf = self;
    NSArray *actions = @[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(_isBroadcast ? @"JoinRequests.ApproveChannel" : @"JoinRequests.ApproveGroup") action:@"approve"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"JoinRequests.Dismiss") action:@"dismiss" type:TGActionSheetActionTypeDestructive],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"JoinRequests.OpenProfile") action:@"profile"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
    ];
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action) {
        __strong TGInviteLinkDetailsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if ([action isEqualToString:@"approve"])
            [strongSelf _processRequest:userId approve:true];
        else if ([action isEqualToString:@"dismiss"])
            [strongSelf _processRequest:userId approve:false];
        else if ([action isEqualToString:@"profile"])
            [[TGInterfaceManager instance] navigateToProfileOfUser:userId];
    } target:self] showInView:self.view];
}

- (void)_processRequest:(int64_t)userId approve:(bool)approve {
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [progressWindow show:true];
    __weak TGInviteLinkDetailsController *weakSelf = self;
    [_actionDisposable setDisposable:[[[[TGChatInviteLinkSignals processJoinRequestForPeerId:_peerId accessHash:_accessHash userId:userId approve:approve] deliverOn:[SQueue mainQueue]] onDispose:^{
        TGDispatchOnMainThread(^{
            [progressWindow dismiss:true];
        });
    }] startWithNext:nil error:^(__unused id error) {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:^{
        __strong TGInviteLinkDetailsController *strongSelf = weakSelf;
        if (strongSelf != nil) {
            [strongSelf _notifyChanged];
            [strongSelf _reload];
        }
    }]];
}

- (void)approveAllPressed {
    [self _processAll:true];
}

- (void)dismissAllPressed {
    [self _processAll:false];
}

- (void)_processAll:(bool)approve {
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [progressWindow show:true];
    __weak TGInviteLinkDetailsController *weakSelf = self;
    [_actionDisposable setDisposable:[[[[TGChatInviteLinkSignals processAllJoinRequestsForPeerId:_peerId accessHash:_accessHash link:_link.link approve:approve] deliverOn:[SQueue mainQueue]] onDispose:^{
        TGDispatchOnMainThread(^{
            [progressWindow dismiss:true];
        });
    }] startWithNext:nil error:^(__unused id error) {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:^{
        __strong TGInviteLinkDetailsController *strongSelf = weakSelf;
        if (strongSelf != nil) {
            [strongSelf _notifyChanged];
            [strongSelf _reload];
        }
    }]];
}

- (void)revokePressed {
    __weak TGInviteLinkDetailsController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(_link.permanent ? @"InviteLink.RevokePrimaryAlert" : @"InviteLink.RevokeAlert") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"InviteLink.RevokeAction") destructive:true completionBlock:^(bool okButtonPressed) {
        __strong TGInviteLinkDetailsController *strongSelf = weakSelf;
        if (strongSelf != nil && okButtonPressed)
            [strongSelf _revoke];
    } disableKeyboardWorkaround:false];
}

- (void)_revoke {
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [progressWindow show:true];
    __weak TGInviteLinkDetailsController *weakSelf = self;
    [_actionDisposable setDisposable:[[[[TGChatInviteLinkSignals revokeInviteLinkForPeerId:_peerId accessHash:_accessHash link:_link.link] deliverOn:[SQueue mainQueue]] onDispose:^{
        TGDispatchOnMainThread(^{
            [progressWindow dismiss:true];
        });
    }] startWithNext:^(TGChatInviteLinkRevocation *revocation) {
        __strong TGInviteLinkDetailsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_link = revocation.revokedLink;
        [strongSelf _updateTitle];
        [strongSelf _notifyChanged];
        [strongSelf _reload];
    } error:^(__unused id error) {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

- (void)deletePressed {
    __weak TGInviteLinkDetailsController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"InviteLink.DeleteLinkAlert") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"InviteLink.DeleteAction") destructive:true completionBlock:^(bool okButtonPressed) {
        __strong TGInviteLinkDetailsController *strongSelf = weakSelf;
        if (strongSelf != nil && okButtonPressed)
            [strongSelf _delete];
    } disableKeyboardWorkaround:false];
}

- (void)_delete {
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [progressWindow show:true];
    __weak TGInviteLinkDetailsController *weakSelf = self;
    [_actionDisposable setDisposable:[[[[TGChatInviteLinkSignals deleteInviteLinkForPeerId:_peerId accessHash:_accessHash link:_link.link] deliverOn:[SQueue mainQueue]] onDispose:^{
        TGDispatchOnMainThread(^{
            [progressWindow dismiss:true];
        });
    }] startWithNext:^(__unused id next) {
        __strong TGInviteLinkDetailsController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf _notifyChanged];
        [strongSelf.navigationController popViewControllerAnimated:true];
    } error:^(__unused id error) {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

@end
