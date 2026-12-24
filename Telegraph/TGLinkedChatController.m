#import "TGLinkedChatController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGDatabase.h"
#import "TGTelegramNetworking.h"
#import "TGInterfaceManager.h"
#import "TGPeerSettingsSignals.h"
#import "TGChannelManagementSignals.h"
#import "TGGroupManagementSignals.h"
#import "TGConversationExtendedSettings.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGConversationCollectionItem.h"

#import "TGCustomAlertView.h"
#import "TGPresentation.h"

@interface TGLinkedChatController () {
    TGConversation *_conversation;
    bool _isBroadcast;
    int64_t _linkedPeerId;
    bool _loadedSettings;
    NSArray *_candidates;
    
    SMetaDisposable *_settingsDisposable;
    SMetaDisposable *_candidatesDisposable;
    SMetaDisposable *_actionDisposable;
}

@end

@implementation TGLinkedChatController

- (instancetype)initWithConversation:(TGConversation *)conversation {
    self = [super init];
    if (self != nil) {
        _conversation = conversation;
        _isBroadcast = !conversation.isChannelGroup;
        
        self.title = TGLocalized(_isBroadcast ? @"LinkedChat.DiscussionTitle" : @"LinkedChat.ChannelTitle");
        
        _settingsDisposable = [[SMetaDisposable alloc] init];
        _candidatesDisposable = [[SMetaDisposable alloc] init];
        _actionDisposable = [[SMetaDisposable alloc] init];
        
        __weak TGLinkedChatController *weakSelf = self;
        [_settingsDisposable setDisposable:[[[TGDatabaseInstance() channelCachedData:conversation.conversationId] deliverOn:[SQueue mainQueue]] startWithNext:^(TGCachedConversationData *cachedData) {
            __strong TGLinkedChatController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            strongSelf->_loadedSettings = true;
            int64_t linkedPeerId = cachedData.extendedSettings.linkedPeerId;
            bool changed = linkedPeerId != strongSelf->_linkedPeerId;
            strongSelf->_linkedPeerId = linkedPeerId;
            if (linkedPeerId == 0 && strongSelf->_isBroadcast && (changed || strongSelf->_candidates == nil))
                [strongSelf _loadCandidates];
            [strongSelf _rebuild];
        }]];
    }
    return self;
}

- (void)dealloc {
    [_settingsDisposable dispose];
    [_candidatesDisposable dispose];
    [_actionDisposable dispose];
}

- (void)_loadCandidates {
    __weak TGLinkedChatController *weakSelf = self;
    [_candidatesDisposable setDisposable:[[[TGPeerSettingsSignals groupsForDiscussion] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *conversations) {
        __strong TGLinkedChatController *strongSelf = weakSelf;
        if (strongSelf != nil) {
            strongSelf->_candidates = conversations;
            [strongSelf _rebuild];
        }
    }]];
}

- (void)_rebuild {
    while (self.menuSections.sections.count != 0) {
        [self.menuSections deleteSection:0];
    }
    
    if (!_loadedSettings) {
        [self.collectionView reloadData];
        return;
    }
    
    __weak TGLinkedChatController *weakSelf = self;
    TGConversation *linked = _linkedPeerId != 0 ? [TGDatabaseInstance() loadConversationWithId:_linkedPeerId] : nil;
    if (linked != nil) {
        TGConversationCollectionItem *linkedItem = [[TGConversationCollectionItem alloc] initWithConversation:linked];
        linkedItem.selected = ^(TGConversation *conversation) {
            [[TGInterfaceManager instance] navigateToConversationWithId:conversation.conversationId conversation:nil];
        };
        NSString *info = _isBroadcast ? [NSString stringWithFormat:TGLocalized(@"LinkedChat.LinkedGroupInfo"), linked.chatTitle] : [NSString stringWithFormat:TGLocalized(@"LinkedChat.LinkedChannelInfo"), linked.chatTitle];
        TGCollectionMenuSection *linkedSection = [[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(_isBroadcast ? @"LinkedChat.GroupHeader" : @"LinkedChat.ChannelHeader")],
            linkedItem,
            [[TGCommentCollectionItem alloc] initWithFormattedText:info]
        ]];
        linkedSection.insets = UIEdgeInsetsMake(32.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:linkedSection];
        
        TGButtonCollectionItem *unlinkItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(_isBroadcast ? @"LinkedChat.UnlinkGroup" : @"LinkedChat.UnlinkChannel") action:@selector(unlinkPressed)];
        unlinkItem.titleColor = self.presentation.pallete.collectionMenuDestructiveColor;
        unlinkItem.deselectAutomatically = true;
        TGCollectionMenuSection *unlinkSection = [[TGCollectionMenuSection alloc] initWithItems:@[unlinkItem]];
        unlinkSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 32.0f, 0.0f);
        [self.menuSections addSection:unlinkSection];
    } else if (_isBroadcast) {
        NSMutableArray *items = [[NSMutableArray alloc] init];
        [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"LinkedChat.SelectGroupHeader")]];
        TGButtonCollectionItem *createItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"LinkedChat.CreateGroup") action:@selector(createGroupPressed)];
        createItem.titleColor = self.presentation.pallete.collectionMenuAccentColor;
        createItem.deselectAutomatically = true;
        [items addObject:createItem];
        for (TGConversation *candidate in _candidates) {
            TGConversationCollectionItem *item = [[TGConversationCollectionItem alloc] initWithConversation:candidate];
            item.selected = ^(TGConversation *conversation) {
                __strong TGLinkedChatController *strongSelf = weakSelf;
                if (strongSelf != nil)
                    [strongSelf _confirmLink:conversation];
            };
            [items addObject:item];
        }
        [items addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"LinkedChat.SelectGroupInfo")]];
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
        section.insets = UIEdgeInsetsMake(32.0f, 0.0f, 32.0f, 0.0f);
        [self.menuSections addSection:section];
    } else {
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:@[[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"LinkedChat.NoChannel")]]];
        section.insets = UIEdgeInsetsMake(32.0f, 0.0f, 32.0f, 0.0f);
        [self.menuSections addSection:section];
    }
    
    [self.collectionView reloadData];
}

- (void)_runAction:(SSignal *)signal {
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [progressWindow show:true];
    [_actionDisposable setDisposable:[[[signal deliverOn:[SQueue mainQueue]] onDispose:^{
        TGDispatchOnMainThread(^{
            [progressWindow dismiss:true];
        });
    }] startWithNext:nil error:^(id error) {
        NSString *errorType = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
        NSString *message = TGLocalized(@"Login.UnknownError");
        if ([errorType isEqualToString:@"LINK_NOT_MODIFIED"])
            message = TGLocalized(@"LinkedChat.ErrorNotModified");
        else if ([errorType isEqualToString:@"CHAT_ADMIN_REQUIRED"])
            message = TGLocalized(@"LinkedChat.ErrorAdminRequired");
        [TGCustomAlertView presentAlertWithTitle:nil message:message cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

- (SSignal *)_linkSignalForGroup:(TGConversation *)group {
    int64_t channelPeerId = _isBroadcast ? _conversation.conversationId : _linkedPeerId;
    int64_t channelAccessHash = _isBroadcast ? _conversation.accessHash : [TGDatabaseInstance() loadConversationWithId:_linkedPeerId].accessHash;
    SSignal *groupSignal = TGPeerIdIsGroup(group.conversationId) ? [[TGGroupManagementSignals migrateGroup:group.conversationId] take:1] : [SSignal single:group];
    return [groupSignal mapToSignal:^SSignal *(TGConversation *resolvedGroup) {
        if (![resolvedGroup isKindOfClass:[TGConversation class]] || !TGPeerIdIsChannel(resolvedGroup.conversationId))
            return [SSignal fail:nil];
        SSignal *linkSignal = [TGPeerSettingsSignals setDiscussionGroupPeerId:resolvedGroup.conversationId groupAccessHash:resolvedGroup.accessHash forChannelPeerId:channelPeerId channelAccessHash:channelAccessHash previousGroupPeerId:0];
        return [linkSignal catch:^SSignal *(id error) {
            NSString *errorType = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
            if ([errorType isEqualToString:@"MEGAGROUP_PREHISTORY_HIDDEN"])
                return [[TGChannelManagementSignals togglePreHistoryHidden:resolvedGroup.conversationId accessHash:resolvedGroup.accessHash enabled:false] then:linkSignal];
            return [SSignal fail:error];
        }];
    }];
}

- (void)_confirmLink:(TGConversation *)group {
    NSString *text = [NSString stringWithFormat:TGLocalized(group.username.length != 0 ? @"LinkedChat.ConfirmPublic" : @"LinkedChat.Confirm"), group.chatTitle, _conversation.chatTitle];
    __weak TGLinkedChatController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:nil message:text cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"LinkedChat.LinkGroup") completionBlock:^(bool okButtonPressed) {
        __strong TGLinkedChatController *strongSelf = weakSelf;
        if (strongSelf != nil && okButtonPressed)
            [strongSelf _runAction:[strongSelf _linkSignalForGroup:group]];
    }];
}

- (void)createGroupPressed {
    NSString *title = [NSString stringWithFormat:TGLocalized(@"LinkedChat.NewGroupTitle"), _conversation.chatTitle];
    __weak TGLinkedChatController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:nil message:[NSString stringWithFormat:TGLocalized(@"LinkedChat.CreateGroupConfirm"), title] cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"LinkedChat.CreateAction") completionBlock:^(bool okButtonPressed) {
        __strong TGLinkedChatController *strongSelf = weakSelf;
        if (strongSelf == nil || !okButtonPressed)
            return;
        SSignal *signal = [[[TGChannelManagementSignals makeChannelWithTitle:title about:@"" group:true] take:1] mapToSignal:^SSignal *(TGConversation *group) {
            __strong TGLinkedChatController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return [SSignal complete];
            return [strongSelf _linkSignalForGroup:group];
        }];
        [strongSelf _runAction:signal];
    }];
}

- (void)unlinkPressed {
    __weak TGLinkedChatController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(_isBroadcast ? @"LinkedChat.UnlinkGroupConfirm" : @"LinkedChat.UnlinkChannelConfirm") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"LinkedChat.UnlinkAction") destructive:true completionBlock:^(bool okButtonPressed) {
        __strong TGLinkedChatController *strongSelf = weakSelf;
        if (strongSelf == nil || !okButtonPressed)
            return;
        int64_t channelPeerId = strongSelf->_isBroadcast ? strongSelf->_conversation.conversationId : strongSelf->_linkedPeerId;
        int64_t channelAccessHash = strongSelf->_isBroadcast ? strongSelf->_conversation.accessHash : [TGDatabaseInstance() loadConversationWithId:strongSelf->_linkedPeerId].accessHash;
        int64_t previousGroupPeerId = strongSelf->_isBroadcast ? strongSelf->_linkedPeerId : strongSelf->_conversation.conversationId;
        [strongSelf _runAction:[TGPeerSettingsSignals setDiscussionGroupPeerId:0 groupAccessHash:0 forChannelPeerId:channelPeerId channelAccessHash:channelAccessHash previousGroupPeerId:previousGroupPeerId]];
    } disableKeyboardWorkaround:false];
}

@end
