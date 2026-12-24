#import "TGPeerAppearanceController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGDatabase.h"
#import "TGTelegramNetworking.h"
#import "TGPeerSettingsSignals.h"
#import "TGPeerAppearanceSignals.h"
#import "TGCustomEmojiSignals.h"
#import "TGConversationExtendedSettings.h"
#import "TGCustomEmojiPickerController.h"
#import "TGPeerBoostsController.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGCheckCollectionItem.h"
#import "TGBlockVariantCollectionItem.h"
#import "TGPeerColorPickerCollectionItem.h"

#import "TGCustomAlertView.h"
#import "TGPresentation.h"

@interface TGPeerAppearanceController () {
    TGConversation *_conversation;
    bool _isBroadcast;
    
    int32_t _nameColorId;
    int64_t _backgroundEmojiId;
    int32_t _profileColorId;
    int64_t _profileBackgroundEmojiId;
    int64_t _emojiStatusDocumentId;
    TGStickerPackIdReference *_emojiPack;
    
    NSArray *_nameColors;
    NSArray *_profileColors;
    NSArray *_emojiPacks;
    NSArray *_emojiPackItems;
    
    TGPeerColorPickerCollectionItem *_nameColorItem;
    TGBlockVariantCollectionItem *_backgroundEmojiItem;
    TGPeerColorPickerCollectionItem *_profileColorItem;
    TGBlockVariantCollectionItem *_profileEmojiItem;
    TGButtonCollectionItem *_resetProfileItem;
    TGBlockVariantCollectionItem *_emojiStatusItem;
    TGCheckCollectionItem *_noEmojiPackItem;
    
    SMetaDisposable *_dataDisposable;
    SMetaDisposable *_actionDisposable;
}

@end

@implementation TGPeerAppearanceController

- (instancetype)initWithConversation:(TGConversation *)conversation {
    self = [super init];
    if (self != nil) {
        _conversation = conversation;
        _isBroadcast = !conversation.isChannelGroup;
        _nameColorId = conversation.nameColorId;
        _backgroundEmojiId = conversation.backgroundEmojiId;
        _profileColorId = conversation.profileColorId;
        _profileBackgroundEmojiId = conversation.profileBackgroundEmojiId;
        _emojiStatusDocumentId = conversation.emojiStatusDocumentId;
        _dataDisposable = [[SMetaDisposable alloc] init];
        _actionDisposable = [[SMetaDisposable alloc] init];
        
        self.title = TGLocalized(@"PeerAppearance.Title");
        
        __weak TGPeerAppearanceController *weakSelf = self;
        
        _nameColorItem = [[TGPeerColorPickerCollectionItem alloc] init];
        _nameColorItem.broadcast = _isBroadcast;
        _nameColorItem.currentLevel = conversation.boostLevel;
        _nameColorItem.selectedColorId = _nameColorId;
        _nameColorItem.optionSelected = ^(TGPeerColorOption *option) {
            [weakSelf _nameColorSelected:option];
        };
        _backgroundEmojiItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized(@"PeerAppearance.ReplyBackgroundEmoji") variant:@"" selected:^{
            [weakSelf _pickEmoji:false];
        }];
        
        _profileColorItem = [[TGPeerColorPickerCollectionItem alloc] init];
        _profileColorItem.broadcast = _isBroadcast;
        _profileColorItem.currentLevel = conversation.boostLevel;
        _profileColorItem.selectedColorId = _profileColorId;
        _profileColorItem.optionSelected = ^(TGPeerColorOption *option) {
            [weakSelf _profileColorSelected:option];
        };
        _profileEmojiItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized(@"PeerAppearance.ProfileEmoji") variant:@"" selected:^{
            [weakSelf _pickEmoji:true];
        }];
        _resetProfileItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"PeerAppearance.ResetProfileColor") action:@selector(resetProfilePressed)];
        _resetProfileItem.titleColor = self.presentation.pallete.collectionMenuDestructiveColor;
        _resetProfileItem.deselectAutomatically = true;
        
        _emojiStatusItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized(@"PeerAppearance.EmojiStatus") variant:@"" selected:^{
            [weakSelf _pickEmojiStatus];
        }];
        
        _noEmojiPackItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"PeerAppearance.NoEmojiPack") action:@selector(emojiPackPressed:)];
        
        int64_t peerId = conversation.conversationId;
        SSignal *settingsSignal = [[[TGDatabaseInstance() channelCachedData:peerId] take:1] map:^id(TGCachedConversationData *cachedData) {
            return cachedData.extendedSettings.emojiPack ?: [NSNull null];
        }];
        SSignal *packsSignal = _isBroadcast ? [SSignal single:@[]] : [[SSignal single:@[]] then:[[TGCustomEmojiSignals installedPacks] catch:^SSignal *(__unused id error) {
            return [SSignal complete];
        }]];
        SSignal *signal = [SSignal combineSignals:@[
            [[TGPeerAppearanceSignals nameColors] catch:^SSignal *(__unused id error) {
                return [SSignal single:@[]];
            }],
            [[TGPeerAppearanceSignals profileColors] catch:^SSignal *(__unused id error) {
                return [SSignal single:@[]];
            }],
            settingsSignal,
            packsSignal
        ]];
        [_dataDisposable setDisposable:[[signal deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *values) {
            __strong TGPeerAppearanceController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            strongSelf->_nameColors = values[0];
            strongSelf->_profileColors = values[1];
            strongSelf->_emojiPack = [values[2] isKindOfClass:[TGStickerPackIdReference class]] ? values[2] : nil;
            strongSelf->_emojiPacks = [values[3] isKindOfClass:[NSArray class]] ? values[3] : @[];
            [strongSelf _rebuild];
        }]];
        
        [self _rebuild];
    }
    return self;
}

- (void)dealloc {
    [_dataDisposable dispose];
    [_actionDisposable dispose];
}

- (NSString *)_emojiVariant:(int64_t)documentId {
    return documentId != 0 ? TGLocalized(@"PeerAppearance.EmojiSet") : TGLocalized(@"PeerAppearance.EmojiNone");
}

- (void)_updateItems {
    _nameColorItem.options = _nameColors;
    _nameColorItem.selectedColorId = _nameColorId;
    _profileColorItem.options = _profileColors;
    _profileColorItem.selectedColorId = _profileColorId;
    _backgroundEmojiItem.variant = [self _emojiVariant:_backgroundEmojiId];
    _profileEmojiItem.variant = [self _emojiVariant:_profileBackgroundEmojiId];
    _emojiStatusItem.variant = [self _emojiVariant:_emojiStatusDocumentId];
    _noEmojiPackItem.isChecked = _emojiPack == nil;
    for (NSUInteger i = 0; i < _emojiPackItems.count; i++) {
        TGCustomEmojiPack *pack = _emojiPacks[i];
        ((TGCheckCollectionItem *)_emojiPackItems[i]).isChecked = _emojiPack != nil && _emojiPack.packId == pack.packId;
    }
}

- (void)_rebuild {
    while (self.menuSections.sections.count != 0) {
        [self.menuSections deleteSection:0];
    }
    
    if (_isBroadcast && _nameColors.count != 0) {
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"PeerAppearance.NameColor")],
            _nameColorItem,
            _backgroundEmojiItem,
            [[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"PeerAppearance.NameColorHelp")]
        ]];
        section.insets = UIEdgeInsetsMake(32.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:section];
    }
    
    if (_profileColors.count != 0) {
        NSMutableArray *items = [[NSMutableArray alloc] initWithArray:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"PeerAppearance.ProfileColor")],
            _profileColorItem,
            _profileEmojiItem
        ]];
        if (_profileColorId >= 0 || _profileBackgroundEmojiId != 0)
            [items addObject:_resetProfileItem];
        [items addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(_isBroadcast ? @"PeerAppearance.ProfileColorHelpChannel" : @"PeerAppearance.ProfileColorHelpGroup")]];
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
        section.insets = UIEdgeInsetsMake(self.menuSections.sections.count == 0 ? 32.0f : 22.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:section];
    }
    
    TGCollectionMenuSection *statusSection = [[TGCollectionMenuSection alloc] initWithItems:@[
        _emojiStatusItem,
        [[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(_isBroadcast ? @"PeerAppearance.EmojiStatusHelpChannel" : @"PeerAppearance.EmojiStatusHelpGroup")]
    ]];
    statusSection.insets = UIEdgeInsetsMake(self.menuSections.sections.count == 0 ? 32.0f : 22.0f, 0.0f, _isBroadcast ? 32.0f : 0.0f, 0.0f);
    [self.menuSections addSection:statusSection];
    
    if (!_isBroadcast) {
        NSMutableArray *items = [[NSMutableArray alloc] init];
        [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"PeerAppearance.EmojiPack")]];
        [items addObject:_noEmojiPackItem];
        NSMutableArray *packItems = [[NSMutableArray alloc] init];
        for (TGCustomEmojiPack *pack in _emojiPacks) {
            TGCheckCollectionItem *item = [[TGCheckCollectionItem alloc] initWithTitle:pack.title action:@selector(emojiPackPressed:)];
            [packItems addObject:item];
            [items addObject:item];
        }
        _emojiPackItems = packItems;
        [items addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"PeerAppearance.EmojiPackHelp")]];
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
        section.insets = UIEdgeInsetsMake(22.0f, 0.0f, 32.0f, 0.0f);
        [self.menuSections addSection:section];
    }
    
    [self _updateItems];
    [self.collectionView reloadData];
}

- (void)_runAction:(SSignal *)signal applied:(void (^)(void))applied {
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [progressWindow show:true];
    __weak TGPeerAppearanceController *weakSelf = self;
    [_actionDisposable setDisposable:[[[signal deliverOn:[SQueue mainQueue]] onDispose:^{
        TGDispatchOnMainThread(^{
            [progressWindow dismiss:true];
        });
    }] startWithNext:nil error:^(id error) {
        __strong TGPeerAppearanceController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        NSString *errorType = [[TGTelegramNetworking instance] extractNetworkErrorType:error];
        if ([errorType hasPrefix:@"BOOSTS_REQUIRED"] || [errorType hasPrefix:@"CHAT_LEVEL"])
            [strongSelf _presentBoostsRequired:0];
        else
            [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:^{
        __strong TGPeerAppearanceController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if (applied != nil)
            applied();
        [strongSelf _rebuild];
    }]];
}

- (void)_presentBoostsRequired:(int32_t)level {
    NSString *message = level > 0 ? [NSString stringWithFormat:TGLocalized(@"PeerAppearance.LevelRequired"), level] : TGLocalized(@"PeerAdmin.ErrorBoostsRequired");
    __weak TGPeerAppearanceController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:nil message:message cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"PeerBoosts.Title") completionBlock:^(bool okButtonPressed) {
        __strong TGPeerAppearanceController *strongSelf = weakSelf;
        if (okButtonPressed && strongSelf != nil)
            [strongSelf.navigationController pushViewController:[[TGPeerBoostsController alloc] initWithConversation:strongSelf->_conversation] animated:true];
    }];
}

- (bool)_checkLevel:(TGPeerColorOption *)option {
    int32_t minLevel = [option minLevelForBroadcast:_isBroadcast];
    if (minLevel > _conversation.boostLevel) {
        [self _presentBoostsRequired:minLevel];
        return false;
    }
    return true;
}

- (void)_nameColorSelected:(TGPeerColorOption *)option {
    if (option.colorId == _nameColorId || ![self _checkLevel:option])
        return;
    int32_t colorId = option.colorId;
    __weak TGPeerAppearanceController *weakSelf = self;
    [self _runAction:[TGPeerSettingsSignals updateColorId:colorId backgroundEmojiId:_backgroundEmojiId forProfile:false peerId:_conversation.conversationId accessHash:_conversation.accessHash] applied:^{
        __strong TGPeerAppearanceController *strongSelf = weakSelf;
        if (strongSelf != nil)
            strongSelf->_nameColorId = colorId;
    }];
}

- (void)_profileColorSelected:(TGPeerColorOption *)option {
    if (option.colorId == _profileColorId || ![self _checkLevel:option])
        return;
    int32_t colorId = option.colorId;
    __weak TGPeerAppearanceController *weakSelf = self;
    [self _runAction:[TGPeerSettingsSignals updateColorId:colorId backgroundEmojiId:_profileBackgroundEmojiId forProfile:true peerId:_conversation.conversationId accessHash:_conversation.accessHash] applied:^{
        __strong TGPeerAppearanceController *strongSelf = weakSelf;
        if (strongSelf != nil)
            strongSelf->_profileColorId = colorId;
    }];
}

- (void)resetProfilePressed {
    __weak TGPeerAppearanceController *weakSelf = self;
    [self _runAction:[TGPeerSettingsSignals updateColorId:-1 backgroundEmojiId:0 forProfile:true peerId:_conversation.conversationId accessHash:_conversation.accessHash] applied:^{
        __strong TGPeerAppearanceController *strongSelf = weakSelf;
        if (strongSelf != nil) {
            strongSelf->_profileColorId = -1;
            strongSelf->_profileBackgroundEmojiId = 0;
        }
    }];
}

- (void)_pickEmoji:(bool)forProfile {
    int64_t currentId = forProfile ? _profileBackgroundEmojiId : _backgroundEmojiId;
    TGCustomEmojiPickerController *controller = [[TGCustomEmojiPickerController alloc] initWithTitle:TGLocalized(forProfile ? @"PeerAppearance.ProfileEmoji" : @"PeerAppearance.ReplyBackgroundEmoji") removeTitle:currentId != 0 ? TGLocalized(@"PeerAppearance.EmojiRemove") : nil featuredTitle:nil featuredDocumentIds:nil];
    __weak TGPeerAppearanceController *weakSelf = self;
    controller.completion = ^(int64_t documentId) {
        __strong TGPeerAppearanceController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf.navigationController popToViewController:strongSelf animated:true];
        if (documentId == currentId)
            return;
        int32_t colorId = forProfile ? strongSelf->_profileColorId : strongSelf->_nameColorId;
        [strongSelf _runAction:[TGPeerSettingsSignals updateColorId:colorId backgroundEmojiId:documentId forProfile:forProfile peerId:strongSelf->_conversation.conversationId accessHash:strongSelf->_conversation.accessHash] applied:^{
            __strong TGPeerAppearanceController *innerSelf = weakSelf;
            if (innerSelf == nil)
                return;
            if (forProfile)
                innerSelf->_profileBackgroundEmojiId = documentId;
            else
                innerSelf->_backgroundEmojiId = documentId;
        }];
    };
    [self.navigationController pushViewController:controller animated:true];
}

- (void)_pickEmojiStatus {
    TGCustomEmojiPickerController *controller = [[TGCustomEmojiPickerController alloc] initWithTitle:TGLocalized(@"PeerAppearance.EmojiStatus") removeTitle:_emojiStatusDocumentId != 0 ? TGLocalized(@"PeerAppearance.EmojiRemove") : nil featuredTitle:TGLocalized(@"PeerAppearance.DefaultStatuses") featuredDocumentIds:[[TGPeerAppearanceSignals channelDefaultEmojiStatusIds] catch:^SSignal *(__unused id error) {
        return [SSignal single:@[]];
    }]];
    __weak TGPeerAppearanceController *weakSelf = self;
    controller.completion = ^(int64_t documentId) {
        __strong TGPeerAppearanceController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf.navigationController popToViewController:strongSelf animated:true];
        if (documentId == strongSelf->_emojiStatusDocumentId)
            return;
        [strongSelf _runAction:[TGPeerSettingsSignals updateEmojiStatusDocumentId:documentId until:0 peerId:strongSelf->_conversation.conversationId accessHash:strongSelf->_conversation.accessHash] applied:^{
            __strong TGPeerAppearanceController *innerSelf = weakSelf;
            if (innerSelf != nil)
                innerSelf->_emojiStatusDocumentId = documentId;
        }];
    };
    [self.navigationController pushViewController:controller animated:true];
}

- (void)emojiPackPressed:(TGCheckCollectionItem *)item {
    TGStickerPackIdReference *reference = nil;
    NSUInteger index = [_emojiPackItems indexOfObject:item];
    if (index != NSNotFound) {
        TGCustomEmojiPack *pack = _emojiPacks[index];
        reference = [[TGStickerPackIdReference alloc] initWithPackId:pack.packId packAccessHash:pack.accessHash shortName:pack.shortName];
    }
    if ((reference == nil && _emojiPack == nil) || (reference != nil && _emojiPack != nil && reference.packId == _emojiPack.packId))
        return;
    __weak TGPeerAppearanceController *weakSelf = self;
    [self _runAction:[TGPeerSettingsSignals setEmojiPack:reference peerId:_conversation.conversationId accessHash:_conversation.accessHash] applied:^{
        __strong TGPeerAppearanceController *strongSelf = weakSelf;
        if (strongSelf != nil)
            strongSelf->_emojiPack = reference;
    }];
}

@end
