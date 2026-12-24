#import "TGPeerAdminSettings.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGDatabase.h"
#import "TGInterfaceManager.h"
#import "TGTelegramNetworking.h"
#import "TGChannelManagementSignals.h"
#import "TGPeerSettingsSignals.h"
#import "TGConversationExtendedSettings.h"
#import "TGChatReactionSettings.h"

#import "TGBlockVariantCollectionItem.h"
#import "TGSwitchCollectionItem.h"

#import "TGInviteLinksController.h"
#import "TGJoinRequestsController.h"
#import "TGGroupPermissionsController.h"
#import "TGPeerReactionsController.h"
#import "TGPeerAutoDeleteController.h"
#import "TGLinkedChatController.h"
#import "TGChannelMembersController.h"
#import "TGChannelGroupHistoryController.h"
#import "TGSetupChannelAfterCreationController.h"
#import "TGPeerStatsController.h"
#import "TGPeerBoostsController.h"
#import "TGPeerAppearanceController.h"

#import "TGCustomAlertView.h"

@interface TGPeerAdminSettings () {
    int64_t _peerIdValue;
    __weak TGViewController *_parentController;
    TGCachedConversationData *_cachedData;
    
    TGBlockVariantCollectionItem *_typeItem;
    TGBlockVariantCollectionItem *_invitesItem;
    TGBlockVariantCollectionItem *_linkedItem;
    TGBlockVariantCollectionItem *_reactionsItem;
    TGBlockVariantCollectionItem *_appearanceItem;
    TGBlockVariantCollectionItem *_autoDeleteItem;
    TGBlockVariantCollectionItem *_historyItem;
    TGSwitchCollectionItem *_topicsItem;
    TGSwitchCollectionItem *_signaturesItem;
    TGSwitchCollectionItem *_profilesItem;
    TGSwitchCollectionItem *_autotranslateItem;
    
    TGBlockVariantCollectionItem *_permissionsItem;
    TGBlockVariantCollectionItem *_adminsItem;
    TGBlockVariantCollectionItem *_membersItem;
    TGBlockVariantCollectionItem *_removedItem;
    TGBlockVariantCollectionItem *_requestsItem;
    TGBlockVariantCollectionItem *_logItem;
    TGBlockVariantCollectionItem *_statsItem;
    TGBlockVariantCollectionItem *_boostsItem;
    TGSwitchCollectionItem *_antispamItem;
    TGSwitchCollectionItem *_hideMembersItem;
    
    NSString *_layoutSignature;
    
    SMetaDisposable *_cachedDataDisposable;
    SMetaDisposable *_actionDisposable;
}

@property (nonatomic, strong, readonly) TGConversation *conversation;
@property (nonatomic, readonly) int64_t peerId;
@property (nonatomic, readonly) int64_t accessHash;

@end

@implementation TGPeerAdminSettings

- (instancetype)initWithPeerId:(int64_t)peerId conversation:(TGConversation *)conversation parentController:(TGViewController *)parentController {
    self = [super init];
    if (self != nil) {
        _peerIdValue = peerId;
        _conversation = conversation;
        _parentController = parentController;
        _cachedDataDisposable = [[SMetaDisposable alloc] init];
        _actionDisposable = [[SMetaDisposable alloc] init];
        
        __weak TGPeerAdminSettings *weakSelf = self;
        
        _typeItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized([self _isBroadcast] ? @"PeerAdmin.ChannelType" : @"PeerAdmin.GroupType") variant:@"" selected:^{
            [weakSelf _openType];
        }];
        _invitesItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized(@"InviteLink.Title") variant:@"" selected:^{
            [weakSelf _push:[[TGInviteLinksController alloc] initWithPeerId:weakSelf.peerId accessHash:weakSelf.accessHash adminId:0]];
        }];
        _linkedItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized([self _isBroadcast] ? @"LinkedChat.DiscussionTitle" : @"LinkedChat.ChannelTitle") variant:@"" selected:^{
            [weakSelf _push:[[TGLinkedChatController alloc] initWithConversation:weakSelf.conversation]];
        }];
        _reactionsItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized(@"PeerReactions.Title") variant:@"" selected:^{
            [weakSelf _push:[[TGPeerReactionsController alloc] initWithConversation:weakSelf.conversation]];
        }];
        _appearanceItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized(@"PeerAppearance.Title") variant:@"" selected:^{
            [weakSelf _push:[[TGPeerAppearanceController alloc] initWithConversation:weakSelf.conversation]];
        }];
        _autoDeleteItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized(@"AutoDelete.Title") variant:@"" selected:^{
            [weakSelf _push:[[TGPeerAutoDeleteController alloc] initWithConversation:weakSelf.conversation]];
        }];
        _historyItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized(@"GroupInfo.GroupHistory") variant:@"" selected:^{
            __strong TGPeerAdminSettings *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf _presentModal:[[TGChannelGroupHistoryController alloc] initWithConversation:strongSelf->_conversation]];
        }];
        _topicsItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"PeerAdmin.Topics") isOn:false];
        _topicsItem.toggled = ^(bool value, TGSwitchCollectionItem *item) {
            __strong TGPeerAdminSettings *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf _runToggle:[TGPeerSettingsSignals toggleForum:value tabs:false peerId:strongSelf.peerId accessHash:strongSelf.accessHash] item:item value:value];
        };
        _signaturesItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"Channel.SignMessages") isOn:false];
        _signaturesItem.toggled = ^(bool value, TGSwitchCollectionItem *item) {
            __strong TGPeerAdminSettings *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf _runToggle:[TGPeerSettingsSignals toggleSignatures:value profiles:value && strongSelf->_conversation.signatureProfiles peerId:strongSelf.peerId accessHash:strongSelf.accessHash] item:item value:value];
        };
        _profilesItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"PeerAdmin.ShowAuthorProfiles") isOn:false];
        _profilesItem.toggled = ^(bool value, TGSwitchCollectionItem *item) {
            __strong TGPeerAdminSettings *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf _runToggle:[TGPeerSettingsSignals toggleSignatures:true profiles:value peerId:strongSelf.peerId accessHash:strongSelf.accessHash] item:item value:value];
        };
        _autotranslateItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"PeerAdmin.Autotranslate") isOn:false];
        _autotranslateItem.toggled = ^(bool value, TGSwitchCollectionItem *item) {
            __strong TGPeerAdminSettings *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf _runToggle:[TGPeerSettingsSignals toggleAutotranslation:value peerId:strongSelf.peerId accessHash:strongSelf.accessHash] item:item value:value];
        };
        
        _permissionsItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized(@"GroupPermissions.Title") variant:@"" selected:^{
            [weakSelf _push:[[TGGroupPermissionsController alloc] initWithConversation:weakSelf.conversation]];
        }];
        _adminsItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized(@"PeerAdmin.Administrators") variant:@"" selected:^{
            [weakSelf _push:[[TGChannelMembersController alloc] initWithConversation:weakSelf.conversation mode:TGChannelMembersModeAdmins]];
        }];
        _membersItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized([self _isBroadcast] ? @"PeerAdmin.Subscribers" : @"PeerAdmin.Members") variant:@"" selected:^{
            [weakSelf _push:[[TGChannelMembersController alloc] initWithConversation:weakSelf.conversation mode:TGChannelMembersModeMembers]];
        }];
        _removedItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized(@"PeerAdmin.RemovedUsers") variant:@"" selected:^{
            [weakSelf _push:[[TGChannelMembersController alloc] initWithConversation:weakSelf.conversation mode:TGChannelMembersModeBannedAndRestricted]];
        }];
        _requestsItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized(@"JoinRequests.Title") variant:@"" selected:^{
            [weakSelf _push:[[TGJoinRequestsController alloc] initWithPeerId:weakSelf.peerId accessHash:weakSelf.accessHash]];
        }];
        _logItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized(@"PeerAdmin.RecentActions") variant:@"" selected:^{
            __strong TGPeerAdminSettings *strongSelf = weakSelf;
            if (strongSelf != nil)
                [[TGInterfaceManager instance] navigateToChannelLogWithConversation:strongSelf->_conversation animated:true];
        }];
        _statsItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized(@"PeerStats.Title") variant:@"" selected:^{
            [weakSelf _push:[[TGPeerStatsController alloc] initWithConversation:weakSelf.conversation]];
        }];
        _boostsItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized(@"PeerBoosts.Title") variant:@"" selected:^{
            [weakSelf _push:[[TGPeerBoostsController alloc] initWithConversation:weakSelf.conversation]];
        }];
        _antispamItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"PeerAdmin.Antispam") isOn:false];
        _antispamItem.toggled = ^(bool value, TGSwitchCollectionItem *item) {
            __strong TGPeerAdminSettings *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf _runToggle:[TGPeerSettingsSignals toggleAntispam:value peerId:strongSelf.peerId accessHash:strongSelf.accessHash] item:item value:value];
        };
        _hideMembersItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"PeerAdmin.HideMembers") isOn:false];
        _hideMembersItem.toggled = ^(bool value, TGSwitchCollectionItem *item) {
            __strong TGPeerAdminSettings *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf _runToggle:[TGPeerSettingsSignals toggleParticipantsHidden:value peerId:strongSelf.peerId accessHash:strongSelf.accessHash] item:item value:value];
        };
        
        [self _updateValues];
        
        [_cachedDataDisposable setDisposable:[[[TGDatabaseInstance() channelCachedData:peerId] deliverOn:[SQueue mainQueue]] startWithNext:^(TGCachedConversationData *cachedData) {
            __strong TGPeerAdminSettings *strongSelf = weakSelf;
            if (strongSelf != nil) {
                strongSelf->_cachedData = cachedData;
                [strongSelf _updateValues];
            }
        }]];
    }
    return self;
}

- (void)dealloc {
    [_cachedDataDisposable dispose];
    [_actionDisposable dispose];
}

- (int64_t)peerId {
    return _peerIdValue;
}

- (int64_t)accessHash {
    return _conversation.accessHash;
}

- (void)updateConversation:(TGConversation *)conversation {
    _conversation = conversation;
    [self _updateValues];
}

- (bool)_isChannel {
    return TGPeerIdIsChannel(_peerIdValue);
}

- (bool)_isBroadcast {
    return [self _isChannel] && !_conversation.isChannelGroup;
}

- (bool)_isCreator {
    return [self _isChannel] ? _conversation.channelRole == TGChannelRoleCreator : _conversation.isCreator;
}

- (bool)_isAdmin {
    if ([self _isCreator])
        return true;
    return [self _isChannel] ? _conversation.channelAdminRights.hasAnyRights : _conversation.isAdmin;
}

- (bool)_hasRight:(TGChannelAdminRightsFlags)flag {
    if ([self _isCreator])
        return true;
    if ([self _isChannel])
        return [_conversation.channelAdminRights hasFlag:flag];
    return _conversation.isAdmin;
}

- (NSString *)_countString:(int32_t)count {
    return count > 0 ? [NSString stringWithFormat:@"%d", count] : @"";
}

- (void)_updateValues {
    TGConversationExtendedSettings *settings = _cachedData.extendedSettings;
    
    _typeItem.title = TGLocalized([self _isBroadcast] ? @"PeerAdmin.ChannelType" : @"PeerAdmin.GroupType");
    _linkedItem.title = TGLocalized([self _isBroadcast] ? @"LinkedChat.DiscussionTitle" : @"LinkedChat.ChannelTitle");
    _membersItem.title = TGLocalized([self _isBroadcast] ? @"PeerAdmin.Subscribers" : @"PeerAdmin.Members");
    _typeItem.variant = TGLocalized(_conversation.username.length != 0 ? @"Channel.Setup.TypePublic" : @"Channel.Setup.TypePrivate");
    
    TGConversation *linked = settings.linkedPeerId != 0 ? [TGDatabaseInstance() loadConversationWithId:settings.linkedPeerId] : nil;
    _linkedItem.variant = linked != nil ? linked.chatTitle : ([self _isBroadcast] ? TGLocalized(@"PeerAdmin.LinkedAdd") : @"");
    
    TGChatReactionSettings *reactions = settings.reactions;
    if (reactions == nil || reactions.mode == TGChatReactionModeAll)
        _reactionsItem.variant = TGLocalized(@"PeerReactions.AllShort");
    else if (reactions.mode == TGChatReactionModeSome)
        _reactionsItem.variant = [NSString stringWithFormat:@"%d", (int)(reactions.emojis.count + reactions.customEmojiIds.count)];
    else
        _reactionsItem.variant = TGLocalized(@"PeerReactions.NoneShort");
    
    _autoDeleteItem.variant = [TGPeerAutoDeleteController stringForPeriod:settings.ttlPeriod];
    _historyItem.variant = _cachedData.preHistory ? TGLocalized(@"GroupInfo.GroupHistoryVisible") : TGLocalized(@"GroupInfo.GroupHistoryHidden");
    _appearanceItem.variant = @"";
    
    [_topicsItem setIsOn:_conversation.isForum animated:false];
    [_signaturesItem setIsOn:_conversation.signaturesEnabled animated:false];
    [_profilesItem setIsOn:_conversation.signatureProfiles animated:false];
    [_autotranslateItem setIsOn:_conversation.autotranslation animated:false];
    [_antispamItem setIsOn:settings.antispam animated:false];
    [_hideMembersItem setIsOn:settings.participantsHidden animated:false];
    
    TGChannelBannedRights *defaultRights = _conversation.defaultBannedRights;
    int32_t totalRights = 15;
    int32_t allowed = totalRights;
    if (defaultRights != nil) {
        int32_t flags[] = {TGChannelBannedRightsSendPlain, TGChannelBannedRightsSendPhotos, TGChannelBannedRightsSendVideos, TGChannelBannedRightsSendStickers, TGChannelBannedRightsSendAudios, TGChannelBannedRightsSendDocs, TGChannelBannedRightsSendVoices, TGChannelBannedRightsSendRoundVideos, TGChannelBannedRightsEmbedLinks, TGChannelBannedRightsSendPolls, TGChannelBannedRightsInviteUsers, TGChannelBannedRightsPinMessages, TGChannelBannedRightsChangeInfo, TGChannelBannedRightsManageTopics, TGChannelBannedRightsSendReactions};
        for (int i = 0; i < totalRights; i++) {
            if ([defaultRights hasFlag:flags[i]])
                allowed--;
        }
    }
    _permissionsItem.variant = [NSString stringWithFormat:@"%d/%d", allowed, totalRights];
    
    _adminsItem.variant = [self _countString:_cachedData.managementCount];
    _membersItem.variant = [self _countString:_cachedData.memberCount];
    _removedItem.variant = [self _countString:_cachedData.blacklistCount];
    _requestsItem.variant = [self _countString:settings.requestsPending];
    _boostsItem.variant = _conversation.boostLevel > 0 ? [NSString stringWithFormat:TGLocalized(@"PeerBoosts.LevelShort"), _conversation.boostLevel] : @"";
    
    NSString *signature = [NSString stringWithFormat:@"%d_%d_%d_%d_%d", settings.requestsPending > 0, settings.canViewStats, _conversation.signaturesEnabled, (int)[self _isAdmin], settings.linkedPeerId != 0];
    if (_layoutSignature != nil && ![_layoutSignature isEqualToString:signature] && _layoutChanged != nil) {
        _layoutSignature = signature;
        _layoutChanged();
    } else {
        _layoutSignature = signature;
    }
}

- (NSArray *)settingsItems {
    NSMutableArray *items = [[NSMutableArray alloc] init];
    TGConversationExtendedSettings *settings = _cachedData.extendedSettings;
    bool isChannel = [self _isChannel];
    bool isBroadcast = [self _isBroadcast];
    bool canChangeInfo = [self _hasRight:TGChannelAdminRightsChangeInfo];
    
    if (isChannel && [self _isCreator])
        [items addObject:_typeItem];
    if ([self _hasRight:TGChannelAdminRightsInviteUsers])
        [items addObject:_invitesItem];
    if (isChannel && canChangeInfo && (isBroadcast || settings.linkedPeerId != 0))
        [items addObject:_linkedItem];
    if (canChangeInfo)
        [items addObject:_reactionsItem];
    if (isChannel && canChangeInfo)
        [items addObject:_appearanceItem];
    if (canChangeInfo || [self _hasRight:TGChannelAdminRightsDeleteMessages])
        [items addObject:_autoDeleteItem];
    if (isChannel && !isBroadcast && canChangeInfo && _conversation.username.length == 0 && settings.linkedPeerId == 0)
        [items addObject:_historyItem];
    if (isChannel && !isBroadcast && canChangeInfo)
        [items addObject:_topicsItem];
    if (isBroadcast && canChangeInfo) {
        [items addObject:_signaturesItem];
        if (_conversation.signaturesEnabled)
            [items addObject:_profilesItem];
    }
    if (isBroadcast && [self _isCreator])
        [items addObject:_autotranslateItem];
    return items;
}

- (NSArray *)managementItems {
    NSMutableArray *items = [[NSMutableArray alloc] init];
    TGConversationExtendedSettings *settings = _cachedData.extendedSettings;
    bool isChannel = [self _isChannel];
    bool isBroadcast = [self _isBroadcast];
    
    if (!isBroadcast && [self _hasRight:TGChannelAdminRightsBanUsers])
        [items addObject:_permissionsItem];
    if (isChannel && [self _isAdmin]) {
        [items addObject:_adminsItem];
        [items addObject:_membersItem];
        if ([self _hasRight:TGChannelAdminRightsBanUsers])
            [items addObject:_removedItem];
    }
    if (settings.requestsPending > 0 && [self _hasRight:TGChannelAdminRightsInviteUsers])
        [items addObject:_requestsItem];
    if (isChannel && [self _isAdmin])
        [items addObject:_logItem];
    if (isChannel && settings.canViewStats)
        [items addObject:_statsItem];
    if (isChannel && [self _isAdmin])
        [items addObject:_boostsItem];
    if (isChannel && !isBroadcast && [self _hasRight:TGChannelAdminRightsDeleteMessages])
        [items addObject:_antispamItem];
    if (isChannel && !isBroadcast && [self _hasRight:TGChannelAdminRightsBanUsers])
        [items addObject:_hideMembersItem];
    return items;
}

- (void)_push:(UIViewController *)controller {
    TGViewController *parentController = _parentController;
    if (parentController != nil && controller != nil)
        [parentController.navigationController pushViewController:controller animated:true];
}

- (void)_presentModal:(UIViewController *)controller {
    TGViewController *parentController = _parentController;
    if (parentController == nil || controller == nil)
        return;
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[controller] navigationBarClass:[TGWhiteNavigationBar class]];
    if ([parentController inPopover]) {
        navigationController.modalPresentationStyle = UIModalPresentationCurrentContext;
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleChildInPopover;
    }
    [parentController presentViewController:navigationController animated:true completion:nil];
}

- (void)_openType {
    int64_t peerId = _peerIdValue;
    int64_t accessHash = _conversation.accessHash;
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [progressWindow show:true];
    __weak TGPeerAdminSettings *weakSelf = self;
    [_actionDisposable setDisposable:[[[[[[[TGDatabaseInstance() channelCachedData:peerId] take:1] mapToSignal:^SSignal *(TGCachedConversationData *cachedData) {
        if (cachedData.privateLink.length != 0)
            return [SSignal single:cachedData.privateLink];
        return [TGChannelManagementSignals exportChannelInvitationLink:peerId accessHash:accessHash];
    }] deliverOn:[SQueue mainQueue]] onDispose:^{
        TGDispatchOnMainThread(^{
            [progressWindow dismiss:true];
        });
    }] timeout:5.0 onQueue:[SQueue mainQueue] orSignal:[SSignal fail:nil]] startWithNext:^(NSString *link) {
        __strong TGPeerAdminSettings *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf _presentModal:[[TGSetupChannelAfterCreationController alloc] initWithConversation:strongSelf->_conversation exportedLink:link modal:true conversationsToDeleteForPublicUsernames:@[] checkConversationsToDeleteForPublicUsernames:true]];
    } error:^(__unused id error) {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

- (void)_runToggle:(SSignal *)signal item:(TGSwitchCollectionItem *)item value:(bool)value {
    __weak TGSwitchCollectionItem *weakItem = item;
    [_actionDisposable setDisposable:[[signal deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(id error) {
        __strong TGSwitchCollectionItem *strongItem = weakItem;
        [strongItem setIsOn:!value animated:true];
        NSString *errorType = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
        NSString *message = TGLocalized(@"Login.UnknownError");
        if ([errorType hasPrefix:@"BOOSTS_REQUIRED"] || [errorType hasPrefix:@"CHAT_LEVEL"])
            message = TGLocalized(@"PeerAdmin.ErrorBoostsRequired");
        else if ([errorType isEqualToString:@"PARTICIPANTS_TOO_FEW"])
            message = TGLocalized(@"PeerAdmin.ErrorTooFewMembers");
        [TGCustomAlertView presentAlertWithTitle:nil message:message cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

@end
