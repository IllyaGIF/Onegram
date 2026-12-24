#import "TGChannelBanController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGCheckCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGHeaderCollectionItem.h"
#import "TGDatabase.h"
#import "TGChannelManagementSignals.h"
#import "TGButtonCollectionItem.h"
#import "TGVariantCollectionItem.h"

#import "TGChannelModeratorCollectionItem.h"

#import "TGSwitchCollectionItem.h"

#import "TGCustomActionSheet.h"

#import "TGTelegramNetworking.h"

#import "TGPickerSheet.h"
#import "TGAppDelegate.h"

#import "TGPresentation.h"
#import "../OnegramRuntime/OGRemoteClock.h"

static NSArray *timeoutValues() {
    NSArray *values = @[@(1 * 60 * 60 * 24),
                        @(1 * 60 * 60 * 24 * 7),
                        @(INT32_MAX)];
    return values;
}

static NSString *stringForBanTimeout(int32_t value) {
    if (value == INT32_MAX || value == 0) {
        return TGLocalized(@"MessageTimer.Forever");
    } else {
        return [TGStringUtils stringForMessageTimerSeconds:value];
    }
}

@interface TGChannelBanController () {
    UIActivityIndicatorView *_activityIndicator;
    bool _receivedMember;
    TGCachedConversationMember *_member;
    
    TGConversation *_conversation;
    TGUser *_user;
    TGCachedConversationMember *_originalMember;
    
    TGChannelBannedRights *_rights;
    NSMutableArray *_rightItems;
    NSMutableArray *_rightFlags;
    
    TGVariantCollectionItem *_blockTimeout;
    int32_t _banTimeout;
    
    TGButtonCollectionItem *_unbanItem;
    
    id<SDisposable> _memberDisposable;
    
    TGPickerSheet *_pickerSheet;
    
    bool _isPreview;
}

@end

@implementation TGChannelBanController

- (instancetype)initWithConversation:(TGConversation *)conversation user:(TGUser *)user current:(TGCachedConversationMember *)current member:(SSignal *)member {
    self = [super init];
    if (self != nil) {
        _conversation = conversation;
        _user = user;
        _originalMember = current;
        
        _member = [[TGCachedConversationMember alloc] initWithUid:user.uid isCreator:false adminRights:nil bannedRights:[[TGChannelBannedRights alloc] initWithBanReadMessages:true banSendMessages:true banSendMedia:true banSendStickers:true banSendGifs:true banSendGames:true banSendInline:true banEmbedLinks:true timeout:INT32_MAX] timestamp:0 inviterId:0 adminInviterId:0 kickedById:0 adminCanManage:false];
        
        self.title = TGLocalized(@"Channel.BanUser.Title");
        
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)]];
        
        __weak TGChannelBanController *weakSelf = self;
        _memberDisposable = [[member deliverOn:[SQueue mainQueue]] startWithNext:^(TGCachedConversationMember *next) {
            __strong TGChannelBanController *strongSelf = weakSelf;
            if (strongSelf != nil) {
                if (next != nil) {
                    if (current == nil) {
                        if (next.bannedRights == nil) {
                            next = [next withUpdatedBannedRights:[[TGChannelBannedRights alloc] initWithBanReadMessages:true banSendMessages:true banSendMedia:true banSendStickers:true banSendGifs:true banSendGames:true banSendInline:true banEmbedLinks:true timeout:INT32_MAX]];
                        }
                    }
                    strongSelf->_member = next;
                }
                strongSelf->_receivedMember = true;
                [strongSelf resetSections];
            }
        }];
    }
    return self;
}

- (void)dealloc {
    [_memberDisposable dispose];
}

- (void)resetSections {
    while (self.menuSections.sections.count != 0) {
        [self.menuSections deleteSection:0];
    }
    
    _isPreview = (_conversation.channelRole != TGChannelRoleCreator) && !_conversation.channelAdminRights.canBanUsers;
    
    if (!_isPreview) {
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)]];
    }
    
    TGChannelModeratorCollectionItem *userItem = [[TGChannelModeratorCollectionItem alloc] init];
    userItem.user = _user;
    TGCollectionMenuSection *userSection = [[TGCollectionMenuSection alloc] initWithItems:@[userItem]];
    UIEdgeInsets insets = userSection.insets;
    insets.top = 35.0f;
    userSection.insets = insets;
    [self.menuSections addSection:userSection];
    
    TGHeaderCollectionItem *accessLevelHeader = [[TGHeaderCollectionItem alloc] initWithTitle:[TGLocalized(@"Channel.BanUser.PermissionsHeader") uppercaseString]];
    
    __weak TGChannelBanController *weakSelf = self;
    
    _rights = _member.bannedRights != nil ? _member.bannedRights : [[TGChannelBannedRights alloc] initWithFlags:0 timeout:0];
    _rightItems = [[NSMutableArray alloc] init];
    _rightFlags = [[NSMutableArray alloc] init];
    
    NSMutableArray *rightsItems = [[NSMutableArray alloc] init];
    [rightsItems addObject:accessLevelHeader];
    
    int32_t stickersFlags = TGChannelBannedRightsSendStickers | TGChannelBannedRightsSendGifs | TGChannelBannedRightsSendGames | TGChannelBannedRightsSendInline;
    NSMutableArray *titles = [[NSMutableArray alloc] initWithArray:@[TGLocalized(@"Channel.BanUser.PermissionReadMessages"), TGLocalized(@"GroupPermissions.SendText"), TGLocalized(@"GroupPermissions.SendMedia"), TGLocalized(@"GroupPermissions.Photos"), TGLocalized(@"GroupPermissions.Videos"), TGLocalized(@"GroupPermissions.StickersGifs"), TGLocalized(@"GroupPermissions.Music"), TGLocalized(@"GroupPermissions.Files"), TGLocalized(@"GroupPermissions.VoiceMessages"), TGLocalized(@"GroupPermissions.VideoMessages"), TGLocalized(@"GroupPermissions.EmbedLinks"), TGLocalized(@"GroupPermissions.Polls"), TGLocalized(@"GroupPermissions.AddMembers"), TGLocalized(@"GroupPermissions.PinMessages"), TGLocalized(@"GroupPermissions.ChangeInfo"), TGLocalized(@"GroupPermissions.SendReactions")]];
    NSMutableArray *flags = [[NSMutableArray alloc] initWithArray:@[@(TGChannelBannedRightsViewMessages), @(TGChannelBannedRightsSendPlain), @(TGChannelBannedRightsAllMedia & ~TGChannelBannedRightsSendMedia), @(TGChannelBannedRightsSendPhotos), @(TGChannelBannedRightsSendVideos), @(stickersFlags), @(TGChannelBannedRightsSendAudios), @(TGChannelBannedRightsSendDocs), @(TGChannelBannedRightsSendVoices), @(TGChannelBannedRightsSendRoundVideos), @(TGChannelBannedRightsEmbedLinks), @(TGChannelBannedRightsSendPolls), @(TGChannelBannedRightsInviteUsers), @(TGChannelBannedRightsPinMessages), @(TGChannelBannedRightsChangeInfo), @(TGChannelBannedRightsSendReactions)]];
    if (_conversation.isForum) {
        [titles addObject:TGLocalized(@"GroupPermissions.CreateTopics")];
        [flags addObject:@(TGChannelBannedRightsManageTopics)];
    }
    for (NSUInteger i = 0; i < titles.count; i++) {
        int32_t flag = [flags[i] intValue];
        TGSwitchCollectionItem *item = [[TGSwitchCollectionItem alloc] initWithTitle:titles[i] isOn:([_rights tlFlags] & flag) == 0];
        item.isPermission = true;
        item.toggled = ^(bool value, __unused TGSwitchCollectionItem *item) {
            __strong TGChannelBanController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf _setAllowed:value flags:flag];
        };
        [_rightItems addObject:item];
        [_rightFlags addObject:@(flag)];
        [rightsItems addObject:item];
    }
    
    TGCollectionMenuSection *rightsSection = [[TGCollectionMenuSection alloc] initWithItems:rightsItems];
    [self.menuSections addSection:rightsSection];
    
    if (_isPreview) {
        for (id item in rightsItems) {
            if ([item isKindOfClass:[TGSwitchCollectionItem class]]) {
                ((TGSwitchCollectionItem *)item).isEnabled = false;
            }
        }
    }
    
    _banTimeout = _member.bannedRights.timeout;
    int32_t timestamp = (int32_t)OGRemoteClockTime();
    _blockTimeout = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"Channel.BanUser.BlockFor") variant:stringForBanTimeout(_banTimeout == INT32_MAX ? _banTimeout : (_banTimeout - timestamp)) action:@selector(timeoutPressed)];
    _blockTimeout.deselectAutomatically = true;
    if (_isPreview) {
        _blockTimeout.enabled = false;
        _blockTimeout.hideArrow = true;
    }
    TGCollectionMenuSection *timeoutSection = [[TGCollectionMenuSection alloc] initWithItems:@[_blockTimeout]];
    [self.menuSections addSection:timeoutSection];
    
    _unbanItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"Channel.BanUser.Unban") action:@selector(unbanPressed)];
    _unbanItem.deselectAutomatically = true;
    _unbanItem.titleColor = self.presentation.pallete.collectionMenuDestructiveColor;
    TGCollectionMenuSection *unbanSection = [[TGCollectionMenuSection alloc] initWithItems:@[_unbanItem]];
    if (!_isPreview) {
        [self.menuSections addSection:unbanSection];
    }
    
    if (self.isViewLoaded) {
        [_activityIndicator removeFromSuperview];
        self.collectionView.alpha = 1.0f;
        [self.collectionView reloadData];
    }
}

- (void)viewDidLoad {
    [super viewDidLoad];
    
    if (!_receivedMember) {
        _activityIndicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
        _activityIndicator.frame = CGRectMake(CGFloor((self.view.frame.size.width - _activityIndicator.frame.size.width) / 2.0f), CGFloor((self.view.frame.size.height - _activityIndicator.frame.size.height) / 2.0f), _activityIndicator.frame.size.width, _activityIndicator.frame.size.height);
        _activityIndicator.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleBottomMargin;
        [_activityIndicator startAnimating];
        [self.view addSubview:_activityIndicator];
        
        self.collectionView.alpha = 0.0f;
    }
}

- (void)cancelPressed {
    if (_done) {
        _done(nil);
    }
}

- (void)unbanPressed {
    if (_done) {
        _done([[TGChannelBannedRights alloc] initWithFlags:0 timeout:0]);
    }
}

- (void)donePressed {
    if (_done) {
        TGChannelBannedRights *rights = [_rights withTimeout:_banTimeout];
        if (_originalMember != nil) {
            if ([[_originalMember bannedRights] isEqual:rights]) {
                _done(nil);
                return;
            }
        }
        _done(rights);
    }
}

- (void)_setAllowed:(bool)allowed flags:(int32_t)flags {
    int32_t current = [_rights tlFlags];
    int32_t updated = allowed ? (current & ~flags) : (current | flags);
    if ((flags & TGChannelBannedRightsViewMessages) != 0 && !allowed)
        updated = TGChannelBannedRightsAllMedia | TGChannelBannedRightsViewMessages | TGChannelBannedRightsSendMessages | TGChannelBannedRightsSendPlain | TGChannelBannedRightsInviteUsers | TGChannelBannedRightsPinMessages | TGChannelBannedRightsChangeInfo | TGChannelBannedRightsManageTopics | TGChannelBannedRightsSendReactions;
    if (allowed)
        updated &= ~TGChannelBannedRightsViewMessages;
    
    int32_t mediaFlags = TGChannelBannedRightsAllMedia & ~TGChannelBannedRightsSendMedia;
    if ((updated & mediaFlags) == mediaFlags)
        updated |= TGChannelBannedRightsSendMedia;
    else
        updated &= ~TGChannelBannedRightsSendMedia;
    if ((updated & TGChannelBannedRightsSendPlain) != 0 && (updated & TGChannelBannedRightsSendMedia) != 0)
        updated |= TGChannelBannedRightsSendMessages;
    else
        updated &= ~TGChannelBannedRightsSendMessages;
    
    _rights = [[TGChannelBannedRights alloc] initWithFlags:updated timeout:_rights.timeout];
    for (NSUInteger i = 0; i < _rightItems.count; i++) {
        [(TGSwitchCollectionItem *)_rightItems[i] setIsOn:(updated & [_rightFlags[i] intValue]) == 0 animated:true];
    }
}

@end
