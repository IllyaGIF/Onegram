#import "TGPeerReactionsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGDatabase.h"
#import "TGPeerSettingsSignals.h"
#import "TGConversationExtendedSettings.h"
#import "TGChatReactionSettings.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGSwitchCollectionItem.h"
#import "TGCheckCollectionItem.h"

#import "TGCustomAlertView.h"
#import "TGPresentation.h"

static NSArray *TGPeerReactionsLimitValues(void) {
    return @[@1, @2, @3, @5, @7, @11];
}

@interface TGPeerReactionsController () {
    TGConversation *_conversation;
    int64_t _peerId;
    int64_t _accessHash;
    bool _isBroadcast;
    
    TGChatReactionSettings *_initialSettings;
    TGChatReactionMode _mode;
    bool _allowCustom;
    NSMutableArray *_selectedEmojis;
    NSArray *_customEmojiIds;
    int32_t _limit;
    bool _paidEnabled;
    NSArray *_availableEmojis;
    bool _loadedSettings;
    
    TGCheckCollectionItem *_allItem;
    TGCheckCollectionItem *_someItem;
    TGCheckCollectionItem *_noneItem;
    TGSwitchCollectionItem *_allowCustomItem;
    TGSwitchCollectionItem *_paidItem;
    NSArray *_limitItems;
    NSMutableDictionary *_emojiItems;
    
    SMetaDisposable *_loadDisposable;
}

@end

@implementation TGPeerReactionsController

- (instancetype)initWithConversation:(TGConversation *)conversation {
    self = [super init];
    if (self != nil) {
        _conversation = conversation;
        _peerId = conversation.conversationId;
        _accessHash = conversation.accessHash;
        _isBroadcast = TGPeerIdIsChannel(_peerId) && !conversation.isChannelGroup;
        _selectedEmojis = [[NSMutableArray alloc] init];
        _emojiItems = [[NSMutableDictionary alloc] init];
        _limit = 11;
        
        self.title = TGLocalized(@"PeerReactions.Title");
        
        _allItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"PeerReactions.All") action:@selector(allPressed)];
        _someItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"PeerReactions.Some") action:@selector(somePressed)];
        _noneItem = [[TGCheckCollectionItem alloc] initWithTitle:TGLocalized(@"PeerReactions.None") action:@selector(nonePressed)];
        
        __weak TGPeerReactionsController *weakSelf = self;
        _allowCustomItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"PeerReactions.AllowCustom") isOn:false];
        _allowCustomItem.toggled = ^(bool value, __unused TGSwitchCollectionItem *item) {
            __strong TGPeerReactionsController *strongSelf = weakSelf;
            if (strongSelf != nil)
                strongSelf->_allowCustom = value;
        };
        _paidItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"PeerReactions.Paid") isOn:false];
        _paidItem.toggled = ^(bool value, __unused TGSwitchCollectionItem *item) {
            __strong TGPeerReactionsController *strongSelf = weakSelf;
            if (strongSelf != nil)
                strongSelf->_paidEnabled = value;
        };
        NSMutableArray *limitItems = [[NSMutableArray alloc] init];
        for (NSNumber *value in TGPeerReactionsLimitValues()) {
            [limitItems addObject:[[TGCheckCollectionItem alloc] initWithTitle:[NSString stringWithFormat:@"%d", [value intValue]] action:@selector(limitPressed:)]];
        }
        _limitItems = limitItems;
        
        _loadDisposable = [[SMetaDisposable alloc] init];
        SSignal *settingsSignal = [[TGDatabaseInstance() channelCachedData:_peerId] take:1];
        SSignal *emojisSignal = [[TGPeerSettingsSignals availableReactionEmojis] catch:^SSignal *(__unused id error) {
            return [SSignal single:@[]];
        }];
        [_loadDisposable setDisposable:[[[SSignal combineSignals:@[settingsSignal, emojisSignal]] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *results) {
            __strong TGPeerReactionsController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            TGCachedConversationData *cachedData = [results[0] isKindOfClass:[TGCachedConversationData class]] ? results[0] : nil;
            [strongSelf _applySettings:cachedData.extendedSettings.reactions availableEmojis:results[1]];
        }]];
    }
    return self;
}

- (void)dealloc {
    [_loadDisposable dispose];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    
    [self _save];
}

- (void)_applySettings:(TGChatReactionSettings *)settings availableEmojis:(NSArray *)availableEmojis {
    _initialSettings = settings;
    _loadedSettings = true;
    _mode = settings != nil ? settings.mode : TGChatReactionModeAll;
    _allowCustom = settings.allowCustom;
    [_selectedEmojis removeAllObjects];
    if (settings != nil)
        [_selectedEmojis addObjectsFromArray:settings.emojis];
    _customEmojiIds = settings.customEmojiIds;
    _limit = settings.limit > 0 ? settings.limit : 11;
    _paidEnabled = settings.paidEnabled;
    
    NSMutableArray *emojis = [[NSMutableArray alloc] initWithArray:availableEmojis];
    for (NSString *emoji in _selectedEmojis) {
        if (![emojis containsObject:emoji])
            [emojis addObject:emoji];
    }
    _availableEmojis = emojis;
    
    [_allowCustomItem setIsOn:_allowCustom animated:false];
    [_paidItem setIsOn:_paidEnabled animated:false];
    [self _rebuild];
}

- (TGSwitchCollectionItem *)_itemForEmoji:(NSString *)emoji {
    TGSwitchCollectionItem *item = _emojiItems[emoji];
    if (item == nil) {
        item = [[TGSwitchCollectionItem alloc] initWithTitle:emoji isOn:false];
        __weak TGPeerReactionsController *weakSelf = self;
        item.toggled = ^(bool value, __unused TGSwitchCollectionItem *item) {
            __strong TGPeerReactionsController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            if (value) {
                if (![strongSelf->_selectedEmojis containsObject:emoji])
                    [strongSelf->_selectedEmojis addObject:emoji];
            } else {
                [strongSelf->_selectedEmojis removeObject:emoji];
            }
        };
        _emojiItems[emoji] = item;
    }
    [item setIsOn:[_selectedEmojis containsObject:emoji] animated:false];
    return item;
}

- (void)_rebuild {
    while (self.menuSections.sections.count != 0) {
        [self.menuSections deleteSection:0];
    }
    
    if (!_loadedSettings) {
        [self.collectionView reloadData];
        return;
    }
    
    _allItem.isChecked = _mode == TGChatReactionModeAll;
    _someItem.isChecked = _mode == TGChatReactionModeSome;
    _noneItem.isChecked = _mode == TGChatReactionModeNone;
    
    NSString *infoKey = nil;
    switch (_mode) {
        case TGChatReactionModeAll:
            infoKey = _isBroadcast ? @"PeerReactions.AllInfoChannel" : @"PeerReactions.AllInfoGroup";
            break;
        case TGChatReactionModeSome:
            infoKey = _isBroadcast ? @"PeerReactions.SomeInfoChannel" : @"PeerReactions.SomeInfoGroup";
            break;
        default:
            infoKey = _isBroadcast ? @"PeerReactions.NoneInfoChannel" : @"PeerReactions.NoneInfoGroup";
            break;
    }
    NSMutableArray *modeItems = [[NSMutableArray alloc] initWithArray:@[
        [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"PeerReactions.AvailableHeader")],
        _allItem,
        _someItem,
        _noneItem,
        [[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(infoKey)]
    ]];
    TGCollectionMenuSection *modeSection = [[TGCollectionMenuSection alloc] initWithItems:modeItems];
    modeSection.insets = UIEdgeInsetsMake(32.0f, 0.0f, 0.0f, 0.0f);
    [self.menuSections addSection:modeSection];
    
    if (_mode == TGChatReactionModeAll && !_isBroadcast) {
        TGCollectionMenuSection *customSection = [[TGCollectionMenuSection alloc] initWithItems:@[_allowCustomItem, [[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"PeerReactions.AllowCustomInfo")]]];
        customSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:customSection];
    }
    
    if (_mode != TGChatReactionModeNone) {
        NSMutableArray *limitSectionItems = [[NSMutableArray alloc] init];
        [limitSectionItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"PeerReactions.LimitHeader")]];
        NSArray *limitValues = TGPeerReactionsLimitValues();
        for (NSUInteger i = 0; i < _limitItems.count; i++) {
            ((TGCheckCollectionItem *)_limitItems[i]).isChecked = [limitValues[i] intValue] == _limit;
            [limitSectionItems addObject:_limitItems[i]];
        }
        [limitSectionItems addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(_isBroadcast ? @"PeerReactions.LimitInfoChannel" : @"PeerReactions.LimitInfoGroup")]];
        TGCollectionMenuSection *limitSection = [[TGCollectionMenuSection alloc] initWithItems:limitSectionItems];
        limitSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:limitSection];
    }
    
    if (_isBroadcast) {
        TGCollectionMenuSection *paidSection = [[TGCollectionMenuSection alloc] initWithItems:@[_paidItem, [[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"PeerReactions.PaidInfo")]]];
        paidSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:paidSection];
    }
    
    if (_mode == TGChatReactionModeSome) {
        NSMutableArray *emojiSectionItems = [[NSMutableArray alloc] init];
        [emojiSectionItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"PeerReactions.EmojiHeader")]];
        for (NSString *emoji in _availableEmojis) {
            [emojiSectionItems addObject:[self _itemForEmoji:emoji]];
        }
        if (_customEmojiIds.count != 0)
            [emojiSectionItems addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:[effectiveLocalization() getPluralized:@"PeerReactions.CustomKept" count:(int32_t)_customEmojiIds.count]]];
        TGCollectionMenuSection *emojiSection = [[TGCollectionMenuSection alloc] initWithItems:emojiSectionItems];
        emojiSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 32.0f, 0.0f);
        [self.menuSections addSection:emojiSection];
    }
    
    [self.collectionView reloadData];
}

- (void)allPressed {
    _mode = TGChatReactionModeAll;
    [self _rebuild];
}

- (void)somePressed {
    _mode = TGChatReactionModeSome;
    [self _rebuild];
}

- (void)nonePressed {
    _mode = TGChatReactionModeNone;
    [self _rebuild];
}

- (void)limitPressed:(TGCheckCollectionItem *)item {
    NSUInteger index = [_limitItems indexOfObject:item];
    if (index == NSNotFound)
        return;
    _limit = [TGPeerReactionsLimitValues()[index] intValue];
    NSArray *limitValues = TGPeerReactionsLimitValues();
    for (NSUInteger i = 0; i < _limitItems.count; i++) {
        ((TGCheckCollectionItem *)_limitItems[i]).isChecked = [limitValues[i] intValue] == _limit;
    }
}

- (void)_save {
    if (!_loadedSettings)
        return;
    NSMutableArray *emojis = [[NSMutableArray alloc] init];
    for (NSString *emoji in _availableEmojis) {
        if ([_selectedEmojis containsObject:emoji])
            [emojis addObject:emoji];
    }
    TGChatReactionMode mode = _mode;
    if (mode == TGChatReactionModeSome && emojis.count == 0 && _customEmojiIds.count == 0)
        mode = TGChatReactionModeNone;
    TGChatReactionSettings *settings = [[TGChatReactionSettings alloc] initWithMode:mode allowCustom:mode == TGChatReactionModeAll && _allowCustom emojis:mode == TGChatReactionModeSome ? emojis : @[] customEmojiIds:mode == TGChatReactionModeSome ? _customEmojiIds : @[] limit:_limit paidEnabled:_paidEnabled];
    if ([settings isEqual:_initialSettings])
        return;
    _initialSettings = settings;
    [[[TGPeerSettingsSignals updateReactions:settings peerId:_peerId accessHash:_accessHash] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error) {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil];
}

@end
