#import "TGGroupPermissionsController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGDatabase.h"
#import "TGPeerSettingsSignals.h"
#import "TGConversationExtendedSettings.h"
#import "TGChannelMembersController.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGSwitchCollectionItem.h"
#import "TGCheckCollectionItem.h"
#import "TGBlockVariantCollectionItem.h"

#import "TGCustomAlertView.h"
#import "TGPresentation.h"

static NSArray *TGGroupPermissionsSlowmodeValues(void) {
    return @[@0, @10, @30, @60, @300, @900, @3600];
}

static NSArray *TGGroupPermissionsBoostValues(void) {
    return @[@1, @2, @3, @4, @5, @10];
}

static int32_t TGGroupPermissionsStickersFlags(void) {
    return TGChannelBannedRightsSendStickers | TGChannelBannedRightsSendGifs | TGChannelBannedRightsSendGames | TGChannelBannedRightsSendInline;
}

@interface TGGroupPermissionsController () {
    TGConversation *_conversation;
    int64_t _peerId;
    int64_t _accessHash;
    bool _isSupergroup;
    
    TGChannelBannedRights *_rights;
    TGChannelBannedRights *_savedRights;
    TGConversationExtendedSettings *_settings;
    bool _boostsUnrestrictEnabled;
    
    NSArray *_mediaFlags;
    NSArray *_mediaItems;
    TGSwitchCollectionItem *_sendTextItem;
    TGSwitchCollectionItem *_sendMediaItem;
    TGSwitchCollectionItem *_inviteItem;
    TGSwitchCollectionItem *_pinItem;
    TGSwitchCollectionItem *_changeInfoItem;
    TGSwitchCollectionItem *_topicsItem;
    TGSwitchCollectionItem *_reactionsItem;
    NSArray *_slowmodeItems;
    TGSwitchCollectionItem *_boostersItem;
    NSArray *_boostItems;
    
    SMetaDisposable *_settingsDisposable;
    SMetaDisposable *_saveDisposable;
    SMetaDisposable *_actionDisposable;
    STimer *_saveTimer;
}

@end

@implementation TGGroupPermissionsController

- (instancetype)initWithConversation:(TGConversation *)conversation {
    self = [super init];
    if (self != nil) {
        _conversation = conversation;
        _peerId = conversation.conversationId;
        _accessHash = conversation.accessHash;
        _isSupergroup = TGPeerIdIsChannel(_peerId);
        _rights = conversation.defaultBannedRights != nil ? [conversation.defaultBannedRights withTimeout:0] : [[TGChannelBannedRights alloc] initWithFlags:0 timeout:0];
        _savedRights = _rights;
        
        self.title = TGLocalized(@"GroupPermissions.Title");
        
        _settingsDisposable = [[SMetaDisposable alloc] init];
        _saveDisposable = [[SMetaDisposable alloc] init];
        _actionDisposable = [[SMetaDisposable alloc] init];
        
        __weak TGGroupPermissionsController *weakSelf = self;
        TGSwitchCollectionItem *(^makeSwitch)(NSString *, int32_t) = ^TGSwitchCollectionItem *(NSString *title, int32_t flags) {
            TGSwitchCollectionItem *item = [[TGSwitchCollectionItem alloc] initWithTitle:title isOn:false];
            item.toggled = ^(bool value, __unused TGSwitchCollectionItem *item) {
                __strong TGGroupPermissionsController *strongSelf = weakSelf;
                if (strongSelf != nil)
                    [strongSelf _setAllowed:value flags:flags];
            };
            return item;
        };
        
        _sendTextItem = makeSwitch(TGLocalized(@"GroupPermissions.SendText"), TGChannelBannedRightsSendPlain);
        _sendMediaItem = makeSwitch(TGLocalized(@"GroupPermissions.SendMedia"), TGChannelBannedRightsAllMedia);
        
        _mediaFlags = @[@(TGChannelBannedRightsSendPhotos), @(TGChannelBannedRightsSendVideos), @(TGGroupPermissionsStickersFlags()), @(TGChannelBannedRightsSendAudios), @(TGChannelBannedRightsSendDocs), @(TGChannelBannedRightsSendVoices), @(TGChannelBannedRightsSendRoundVideos), @(TGChannelBannedRightsEmbedLinks), @(TGChannelBannedRightsSendPolls)];
        NSArray *mediaTitles = @[TGLocalized(@"GroupPermissions.Photos"), TGLocalized(@"GroupPermissions.Videos"), TGLocalized(@"GroupPermissions.StickersGifs"), TGLocalized(@"GroupPermissions.Music"), TGLocalized(@"GroupPermissions.Files"), TGLocalized(@"GroupPermissions.VoiceMessages"), TGLocalized(@"GroupPermissions.VideoMessages"), TGLocalized(@"GroupPermissions.EmbedLinks"), TGLocalized(@"GroupPermissions.Polls")];
        NSMutableArray *mediaItems = [[NSMutableArray alloc] init];
        for (NSUInteger i = 0; i < _mediaFlags.count; i++) {
            [mediaItems addObject:makeSwitch(mediaTitles[i], [_mediaFlags[i] intValue])];
        }
        _mediaItems = mediaItems;
        
        _inviteItem = makeSwitch(TGLocalized(@"GroupPermissions.AddMembers"), TGChannelBannedRightsInviteUsers);
        _pinItem = makeSwitch(TGLocalized(@"GroupPermissions.PinMessages"), TGChannelBannedRightsPinMessages);
        _changeInfoItem = makeSwitch(TGLocalized(@"GroupPermissions.ChangeInfo"), TGChannelBannedRightsChangeInfo);
        _topicsItem = makeSwitch(TGLocalized(@"GroupPermissions.CreateTopics"), TGChannelBannedRightsManageTopics);
        _reactionsItem = makeSwitch(TGLocalized(@"GroupPermissions.SendReactions"), TGChannelBannedRightsSendReactions);
        
        NSMutableArray *slowmodeItems = [[NSMutableArray alloc] init];
        for (NSNumber *value in TGGroupPermissionsSlowmodeValues()) {
            NSString *title = [value intValue] == 0 ? TGLocalized(@"GroupPermissions.SlowmodeOff") : [TGStringUtils stringForMessageTimerSeconds:[value intValue]];
            [slowmodeItems addObject:[[TGCheckCollectionItem alloc] initWithTitle:title action:@selector(slowmodePressed:)]];
        }
        _slowmodeItems = slowmodeItems;
        
        _boostersItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"GroupPermissions.DoNotRestrictBoosters") isOn:false];
        _boostersItem.toggled = ^(bool value, __unused TGSwitchCollectionItem *item) {
            __strong TGGroupPermissionsController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf _setBoosters:value ? 1 : 0];
        };
        NSMutableArray *boostItems = [[NSMutableArray alloc] init];
        for (NSNumber *value in TGGroupPermissionsBoostValues()) {
            [boostItems addObject:[[TGCheckCollectionItem alloc] initWithTitle:[effectiveLocalization() getPluralized:@"GroupPermissions.Boosts" count:[value intValue]] action:@selector(boostPressed:)]];
        }
        _boostItems = boostItems;
        
        [self _rebuild];
        
        [_settingsDisposable setDisposable:[[[TGDatabaseInstance() channelCachedData:_peerId] deliverOn:[SQueue mainQueue]] startWithNext:^(TGCachedConversationData *cachedData) {
            __strong TGGroupPermissionsController *strongSelf = weakSelf;
            if (strongSelf != nil && cachedData.extendedSettings != nil) {
                strongSelf->_settings = cachedData.extendedSettings;
                [strongSelf _rebuild];
            }
        }]];
    }
    return self;
}

- (void)dealloc {
    [_settingsDisposable dispose];
    [_actionDisposable dispose];
    [_saveTimer invalidate];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    
    [self _flushRights];
}

- (bool)_isAllowed:(int32_t)flags {
    return ([_rights tlFlags] & flags) == 0;
}

- (void)_setAllowed:(bool)allowed flags:(int32_t)flags {
    int32_t current = [_rights tlFlags];
    int32_t updated = allowed ? (current & ~flags) : (current | flags);
    
    if ((updated & (TGChannelBannedRightsAllMedia & ~TGChannelBannedRightsSendMedia)) == (TGChannelBannedRightsAllMedia & ~TGChannelBannedRightsSendMedia))
        updated |= TGChannelBannedRightsSendMedia;
    else
        updated &= ~TGChannelBannedRightsSendMedia;
    if ((updated & TGChannelBannedRightsSendPlain) != 0 && (updated & TGChannelBannedRightsSendMedia) != 0)
        updated |= TGChannelBannedRightsSendMessages;
    else
        updated &= ~TGChannelBannedRightsSendMessages;
    
    _rights = [[TGChannelBannedRights alloc] initWithFlags:updated timeout:0];
    [self _updateSwitches];
    [self _scheduleSave];
}

- (void)_updateSwitches {
    [_sendTextItem setIsOn:[self _isAllowed:TGChannelBannedRightsSendPlain] animated:true];
    bool allMediaAllowed = true;
    for (NSUInteger i = 0; i < _mediaItems.count; i++) {
        bool allowed = [self _isAllowed:[_mediaFlags[i] intValue]];
        allMediaAllowed = allMediaAllowed && allowed;
        [(TGSwitchCollectionItem *)_mediaItems[i] setIsOn:allowed animated:true];
    }
    [_sendMediaItem setIsOn:allMediaAllowed animated:true];
    [_inviteItem setIsOn:[self _isAllowed:TGChannelBannedRightsInviteUsers] animated:true];
    [_pinItem setIsOn:[self _isAllowed:TGChannelBannedRightsPinMessages] animated:true];
    [_changeInfoItem setIsOn:[self _isAllowed:TGChannelBannedRightsChangeInfo] animated:true];
    [_topicsItem setIsOn:[self _isAllowed:TGChannelBannedRightsManageTopics] animated:true];
    [_reactionsItem setIsOn:[self _isAllowed:TGChannelBannedRightsSendReactions] animated:true];
    
    NSArray *slowmodeValues = TGGroupPermissionsSlowmodeValues();
    for (NSUInteger i = 0; i < _slowmodeItems.count; i++) {
        ((TGCheckCollectionItem *)_slowmodeItems[i]).isChecked = [slowmodeValues[i] intValue] == _settings.slowmodeSeconds;
    }
    
    [_boostersItem setIsOn:_settings.boostsUnrestrict > 0 animated:true];
    NSArray *boostValues = TGGroupPermissionsBoostValues();
    for (NSUInteger i = 0; i < _boostItems.count; i++) {
        ((TGCheckCollectionItem *)_boostItems[i]).isChecked = [boostValues[i] intValue] == _settings.boostsUnrestrict;
    }
}

- (void)_rebuild {
    while (self.menuSections.sections.count != 0) {
        [self.menuSections deleteSection:0];
    }
    
    NSMutableArray *rightsItems = [[NSMutableArray alloc] init];
    [rightsItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"GroupPermissions.WhatCanMembersDo")]];
    [rightsItems addObject:_sendTextItem];
    [rightsItems addObject:_sendMediaItem];
    [rightsItems addObject:_inviteItem];
    [rightsItems addObject:_pinItem];
    [rightsItems addObject:_changeInfoItem];
    if (_isSupergroup && _conversation.isForum)
        [rightsItems addObject:_topicsItem];
    [rightsItems addObject:_reactionsItem];
    TGCollectionMenuSection *rightsSection = [[TGCollectionMenuSection alloc] initWithItems:rightsItems];
    rightsSection.insets = UIEdgeInsetsMake(32.0f, 0.0f, 0.0f, 0.0f);
    [self.menuSections addSection:rightsSection];
    
    NSMutableArray *mediaSectionItems = [[NSMutableArray alloc] init];
    [mediaSectionItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"GroupPermissions.MediaHeader")]];
    [mediaSectionItems addObjectsFromArray:_mediaItems];
    TGCollectionMenuSection *mediaSection = [[TGCollectionMenuSection alloc] initWithItems:mediaSectionItems];
    mediaSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
    [self.menuSections addSection:mediaSection];
    
    if (_isSupergroup) {
        NSMutableArray *slowmodeSectionItems = [[NSMutableArray alloc] init];
        [slowmodeSectionItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"GroupPermissions.SlowmodeHeader")]];
        [slowmodeSectionItems addObjectsFromArray:_slowmodeItems];
        [slowmodeSectionItems addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"GroupPermissions.SlowmodeInfo")]];
        TGCollectionMenuSection *slowmodeSection = [[TGCollectionMenuSection alloc] initWithItems:slowmodeSectionItems];
        slowmodeSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
        [self.menuSections addSection:slowmodeSection];
        
        if ([_rights numberOfRestrictions] != 0 || _settings.slowmodeSeconds != 0) {
            NSMutableArray *boostSectionItems = [[NSMutableArray alloc] init];
            [boostSectionItems addObject:_boostersItem];
            if (_settings.boostsUnrestrict > 0) {
                [boostSectionItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"GroupPermissions.BoostsHeader")]];
                [boostSectionItems addObjectsFromArray:_boostItems];
            }
            [boostSectionItems addObject:[[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"GroupPermissions.DoNotRestrictBoostersInfo")]];
            TGCollectionMenuSection *boostSection = [[TGCollectionMenuSection alloc] initWithItems:boostSectionItems];
            boostSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
            [self.menuSections addSection:boostSection];
        }
        
        __weak TGGroupPermissionsController *weakSelf = self;
        TGBlockVariantCollectionItem *exceptionsItem = [[TGBlockVariantCollectionItem alloc] initWithTitle:TGLocalized(@"GroupPermissions.Exceptions") variant:@"" selected:^{
            __strong TGGroupPermissionsController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf.navigationController pushViewController:[[TGChannelMembersController alloc] initWithConversation:strongSelf->_conversation mode:TGChannelMembersModeBannedAndRestricted] animated:true];
        }];
        TGCollectionMenuSection *exceptionsSection = [[TGCollectionMenuSection alloc] initWithItems:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"GroupPermissions.ExceptionsHeader")],
            exceptionsItem,
            [[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"GroupPermissions.ExceptionsInfo")]
        ]];
        exceptionsSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 32.0f, 0.0f);
        [self.menuSections addSection:exceptionsSection];
    }
    
    [self _updateSwitches];
    [self.collectionView reloadData];
}

- (void)_scheduleSave {
    [_saveTimer invalidate];
    __weak TGGroupPermissionsController *weakSelf = self;
    _saveTimer = [[STimer alloc] initWithTimeout:0.8 repeat:false completion:^{
        __strong TGGroupPermissionsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf _flushRights];
    } queue:[SQueue mainQueue]];
    [_saveTimer start];
}

- (void)_flushRights {
    [_saveTimer invalidate];
    _saveTimer = nil;
    if ([_rights isEqual:_savedRights])
        return;
    TGChannelBannedRights *rights = _rights;
    _savedRights = rights;
    [_saveDisposable setDisposable:[[[TGPeerSettingsSignals updateDefaultBannedRights:rights peerId:_peerId accessHash:_accessHash] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error) {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

- (void)slowmodePressed:(TGCheckCollectionItem *)item {
    NSUInteger index = [_slowmodeItems indexOfObject:item];
    if (index == NSNotFound)
        return;
    int32_t seconds = [TGGroupPermissionsSlowmodeValues()[index] intValue];
    [_actionDisposable setDisposable:[[[TGPeerSettingsSignals updateSlowmodeSeconds:seconds peerId:_peerId accessHash:_accessHash] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error) {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

- (void)boostPressed:(TGCheckCollectionItem *)item {
    NSUInteger index = [_boostItems indexOfObject:item];
    if (index == NSNotFound)
        return;
    [self _setBoosters:[TGGroupPermissionsBoostValues()[index] intValue]];
}

- (void)_setBoosters:(int32_t)boosts {
    [_actionDisposable setDisposable:[[[TGPeerSettingsSignals updateBoostsToUnblockRestrictions:boosts peerId:_peerId accessHash:_accessHash] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error) {
        [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Login.UnknownError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

@end
