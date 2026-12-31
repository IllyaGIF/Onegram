#import "TGUserInfoCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGUserInfoCollectionItemView.h"
#import "TGPresentation.h"
#import "TGOnegramSettings.h"
#import "TGProfileHeaderLayout.h"
#import "../OnegramUI/Core/OGTheme.h"
#import "../OnegramUI/Core/OGProfileAppearance.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGRemoteImageView.h"

@interface TGUserInfoCollectionItem ()
{
    TGUser *_user;
    bool _editing;
    
    NSString *_updatingFirstName;
    NSString *_updatingLastName;
    UIImage *_updatingAvatar;
    bool _hasUpdatingAvatar;
    
    NSString *_editingFirstName;
    NSString *_editingLastName;
    
    bool _firstBind;
}

@end

@implementation TGUserInfoCollectionItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _actionHandle = [[ASHandle alloc] initWithDelegate:self releaseOnMainThread:true];
        
        self.selectable = false;
        self.highlightable = false;
        _firstBind = true;
        
        _automaticallyManageUserPresence = true;
        _brandedDetailsTextScale = 1.0f;
    }
    return self;
}

- (void)dealloc
{
    [_actionHandle reset];
}

- (Class)itemViewClass
{
    return [TGUserInfoCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    if ([TGPresentation brandedIOS6Style])
    {
        OGProfileAppearance *appearance = [OGTheme brandedTheme].profileAppearance;
        CGFloat baseHeight = _about.length > 0 ? appearance.itemHeightWithAbout : appearance.itemHeight;
        CGFloat cardHeight = appearance.cardTop + (_about.length > 0 ? appearance.cardInnerHeightWithAbout : appearance.cardInnerHeight);
        baseHeight = MAX(baseHeight, cardHeight);
        CGFloat musicHeight = _profileMusicDocument != nil ? MAX(appearance.itemMusicHeight, appearance.musicHeight) : 0.0f;
        CGFloat walletHeight = (_walletBalance != nil && !_editing) ? 36.0f : 0.0f;
        return CGSizeMake(containerSize.width, baseHeight + _additinalHeight + musicHeight + walletHeight);
    }

    CGFloat walletHeight = (_walletBalance != nil && !_editing) ? 28.0f : 0.0f;
    if ([self usesModernLayout])
        return CGSizeMake(containerSize.width, TGProfileHeaderHeight(_profileMusicDocument != nil ? 36.0f : 0.0f) + walletHeight);

    CGFloat baseHeight = [TGPresentation classicTelegramStyle] ? (_editing ? 108.0f : 86.0f) : 97.0f;
    CGFloat musicHeight = _profileMusicDocument != nil ? 44.0f : 0.0f;
    return CGSizeMake(containerSize.width, baseHeight + _additinalHeight + musicHeight + walletHeight);
}

- (bool)scalesWithInterface
{
    return ![TGPresentation brandedIOS6Style] && ![self usesModernLayout];
}

- (bool)spansContainerWidth
{
    return [self usesModernLayout];
}

- (bool)usesModernLayout
{
    return !_editing && TGOnegramModernInterfaceEnabled();
}

- (bool)transparent
{
    return [super transparent] || [self usesModernLayout] || [TGPresentation classicTelegramStyle];
}

- (void)setModernHeaderColor:(UIColor *)modernHeaderColor
{
    _modernHeaderColor = modernHeaderColor;
    [(TGUserInfoCollectionItemView *)[self boundView] setModernHeaderColor:modernHeaderColor];
}

- (void)setStarsRatingLevel:(NSNumber *)starsRatingLevel
{
    _starsRatingLevel = starsRatingLevel;
    [(TGUserInfoCollectionItemView *)[self boundView] setStarsRatingLevel:starsRatingLevel];
}

- (void)setWalletBalance:(NSNumber *)walletBalance
{
    _walletBalance = walletBalance;
    [(TGUserInfoCollectionItemView *)[self boundView] setWalletBalance:walletBalance];
}

- (void)setPinnedGifts:(NSArray *)pinnedGifts
{
    _pinnedGifts = pinnedGifts;
    [(TGUserInfoCollectionItemView *)[self boundView] setPinnedGifts:pinnedGifts];
}

- (void)setStoryRingState:(int)storyRingState
{
    _storyRingState = storyRingState;
    [(TGUserInfoCollectionItemView *)[self boundView] setStoryRingState:storyRingState];
}

- (void)setModernSubtitleShowsContactDetails:(bool)modernSubtitleShowsContactDetails
{
    _modernSubtitleShowsContactDetails = modernSubtitleShowsContactDetails;
    [(TGUserInfoCollectionItemView *)[self boundView] setModernSubtitleShowsContactDetails:modernSubtitleShowsContactDetails];
}

- (NSString *)currentFirstName
{
    return (_updatingFirstName != nil || _updatingLastName != nil) ? _updatingFirstName : (_useRealName ? _user.realFirstName : [_user.firstName stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]);
}

- (NSString *)currentLastName
{
    return (_updatingFirstName != nil || _updatingLastName != nil) ? _updatingLastName : (_useRealName ? _user.realLastName : [_user.lastName stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]);
}

- (void)bindView:(TGUserInfoCollectionItemView *)view
{
    [super bindView:view];
    
    view.itemHandle = _actionHandle;
    
    [view setMultilineName:_multilineName];
    [view setDisableAvatarPlaceholder:_disableAvatarPlaceholder];
    [view setAvatarOffset:_avatarOffset];
    [view setNameOffset:_nameOffset];
    view.customProperties = _user.customProperties;
    [view setFirstName:[self currentFirstName] lastName:[self currentLastName] uidForPlaceholderCalculation:_user.uid];
    view.isVerified = _user.isVerified;
    view.hasPremium = _user.hasPremium;
    view.emojiStatusId = _user.emojiStatusId;
    [view setProfileMusicDocument:_profileMusicDocument];
    [view setPhoneNumber:_phoneNumber];
    [view setUsername:_username];
    [view setAbout:_about];
    [view setBrandedDetailsTextScale:_brandedDetailsTextScale];
    [view setModernSubtitleShowsContactDetails:_modernSubtitleShowsContactDetails];
    [view setStoryRingState:_storyRingState];
    [view setModernHeaderColor:_modernHeaderColor];
    [view setStarsRatingLevel:_starsRatingLevel];
    [view setWalletBalance:_walletBalance];
    [view setPinnedGifts:_pinnedGifts];
    
    if (!_disableAvatar)
    {
        if (_hasUpdatingAvatar)
            [view setAvatarImage:_updatingAvatar animated:false];
        else
            [view setAvatarUri:_user.photoFullUrlSmall animated:false synchronous:_firstBind];
    }
    
    if (_automaticallyManageUserPresence)
    {
        bool active = false;
        NSString *status = [self stringForPresence:_user.presence accentColored:&active];
        [view setStatus:status active:active];
    }
    else
        [view setStatus:_customStatus active:false];
    
    [view setUpdatingAvatar:_hasUpdatingAvatar animated:false];
    
    if (_editing)
    {
        _editingFirstName = _useRealName ? _user.realFirstName : _user.firstName;
        _editingLastName = _useRealName ? _user.realLastName : _user.lastName;
    }
    
    [view setEditing:_editing animated:false];
    
    [view setShowCall:_showCall];
    
    _firstBind = false;
}

- (void)unbindView
{
    ((TGUserInfoCollectionItemView *)[self boundView]).itemHandle = nil;
    
    [super unbindView];
}

- (void)setDisableAvatarPlaceholder:(bool)disableAvatarPlaceholder
{
    _disableAvatarPlaceholder = disableAvatarPlaceholder;
    
    [(TGUserInfoCollectionItemView *)[self boundView] setDisableAvatarPlaceholder:disableAvatarPlaceholder];
}

- (void)setMultilineName:(bool)multilineName
{
    _multilineName = multilineName;
    [(TGUserInfoCollectionItemView *)[self boundView] setMultilineName:multilineName];
}

- (void)setUser:(TGUser *)user animated:(bool)animated
{
    _user = user;
    
    if (!_editing)
    {
        _editingFirstName = user.realFirstName;
        _editingLastName = user.realLastName;
    }
    
    if ([self boundView] != nil)
    {
        TGUserInfoCollectionItemView *view = (TGUserInfoCollectionItemView *)[self boundView];
        view.customProperties = _user.customProperties;
        
        [view setFirstName:[self currentFirstName] lastName:[self currentLastName] uidForPlaceholderCalculation:_user.uid];
        
        if (!_disableAvatar)
        {
            if (_hasUpdatingAvatar)
            {
                if (_updatingAvatar != nil)
                    [view setAvatarImage:_updatingAvatar animated:animated];
            }
            else
            {
                [view setAvatarUri:_user.photoFullUrlSmall animated:animated synchronous:false];
            }
        }
        
        if (_automaticallyManageUserPresence)
        {
            bool active = false;
            NSString *status = [self stringForPresence:_user.presence accentColored:&active];
            [view setStatus:status active:active];
        }
        
        view.isVerified = _user.isVerified;
        view.hasPremium = _user.hasPremium;
        view.emojiStatusId = _user.emojiStatusId;
    }
    [self contentChanged];
}

- (void)setPhoneNumber:(NSString *)phoneNumber
{
    _phoneNumber = phoneNumber;
    [(TGUserInfoCollectionItemView *)[self boundView] setPhoneNumber:phoneNumber];
}

- (void)setUsername:(NSString *)username
{
    _username = username;
    [(TGUserInfoCollectionItemView *)[self boundView] setUsername:username];
}

- (void)setAbout:(NSString *)about
{
    _about = about;
    [(TGUserInfoCollectionItemView *)[self boundView] setAbout:about];
}

- (void)setProfileMusicDocument:(TGDocumentMediaAttachment *)profileMusicDocument
{
    if (_profileMusicDocument == profileMusicDocument || (_profileMusicDocument.documentId != 0 && _profileMusicDocument.documentId == profileMusicDocument.documentId))
        return;

    _profileMusicDocument = profileMusicDocument;
    [(TGUserInfoCollectionItemView *)[self boundView] setProfileMusicDocument:_profileMusicDocument];
}

- (void)setCustomStatus:(NSString *)customStatus
{
    _customStatus = customStatus;
    
    if (!_automaticallyManageUserPresence)
        [(TGUserInfoCollectionItemView *)self.boundView setStatus:_customStatus active:false];
}

- (void)setEditing:(bool)editing animated:(bool)animated
{
    _editing = editing;
    
    if (self.view != nil)
        [((TGUserInfoCollectionItemView *)self.view) setEditing:editing animated:animated];
    
    if (_editing)
    {
        _editingFirstName = _useRealName ? _user.realFirstName : _user.firstName;
        _editingLastName = _useRealName ? _user.realLastName : _user.lastName;
    }
    [self contentChanged];
}

- (void)setUpdatingFirstName:(NSString *)updatingFirstName updatingLastName:(NSString *)updatingLastName
{
    if (!TGStringCompare(_updatingFirstName, updatingFirstName) || !TGStringCompare(_updatingLastName, updatingLastName))
    {
        _updatingFirstName = updatingFirstName;
        _updatingLastName = updatingLastName;
        
        [((TGUserInfoCollectionItemView *)[self boundView]) setFirstName:[self currentFirstName] lastName:[self currentLastName] uidForPlaceholderCalculation:_user.uid];
    }
    [self contentChanged];
}

- (void)setUpdatingAvatar:(UIImage *)updatingAvatar hasUpdatingAvatar:(bool)hasUpdatingAvatar
{
    if (_updatingAvatar != updatingAvatar || _hasUpdatingAvatar != hasUpdatingAvatar)
    {
        _updatingAvatar = updatingAvatar;
        _hasUpdatingAvatar = hasUpdatingAvatar;
        
        if ([self boundView] != nil)
        {
            TGUserInfoCollectionItemView *view = (TGUserInfoCollectionItemView *)[self boundView];
            
            if (!_disableAvatar)
            {
                if (_hasUpdatingAvatar)
                    [view setAvatarImage:_updatingAvatar animated:false];
                else
                    [view setAvatarUri:_user.photoFullUrlSmall animated:false synchronous:false];
            }
            
            [view setUpdatingAvatar:_hasUpdatingAvatar animated:true];
        }
    }
    [self contentChanged];
}

- (void)resetUpdatingAvatar:(NSString *)url
{
    _updatingAvatar = nil;
    _hasUpdatingAvatar = false;
    
    if ([self boundView] != nil)
    {
        TGUserInfoCollectionItemView *view = (TGUserInfoCollectionItemView *)[self boundView];
     
        if (!_disableAvatar)
        {
            if (url != nil)
                [view setAvatarUri:url animated:false synchronous:false];
        }
        
        [view setUpdatingAvatar:_hasUpdatingAvatar animated:true];
    }
    [self contentChanged];
}

- (void)setHasUpdatingAvatar:(bool)hasUpdatingAvatar
{
    _hasUpdatingAvatar = hasUpdatingAvatar;
    
    if ([self boundView] != nil)
    {
        TGUserInfoCollectionItemView *view = (TGUserInfoCollectionItemView *)[self boundView];
        [view setUpdatingAvatar:_hasUpdatingAvatar animated:true];
    }
    [self contentChanged];
}

- (bool)hasUpdatingAvatar
{
    return _updatingAvatar;
}

- (void)updateTimestamp
{
    if (_automaticallyManageUserPresence)
    {
        bool active = false;
        NSString *status = [self stringForPresence:_user.presence accentColored:&active];
        [(TGUserInfoCollectionItemView *)[self boundView] setStatus:status active:active];
    }
    [self contentChanged];
}

- (NSString *)currentStatus:(bool *)active
{
    return _automaticallyManageUserPresence ? [self stringForPresence:_user.presence accentColored:active] : _customStatus;
}

- (NSString *)stringForPresence:(TGUserPresence)presence accentColored:(bool *)accentColored
{
    if (presence.online)
    {
        if (accentColored != NULL)
            *accentColored = true;
        return TGLocalized(@"Presence.online");
    }
    if (presence.lastSeen != 0)
        return [TGDateUtils stringForRelativeLastSeen:presence.lastSeen];
    
    return TGLocalized(@"Presence.offline");
}

- (id)avatarView
{
    return [(TGUserInfoCollectionItemView *)[self boundView] avatarView];
}

- (UIView *)walletBalanceView
{
    return [(TGUserInfoCollectionItemView *)[self boundView] walletBalanceView];
}

- (id)visibleAvatarView
{
    if (self.view != nil)
        return [((TGUserInfoCollectionItemView *)self.view) avatarView];
    
    return nil;
}

- (void)setAvatarHidden:(bool)hidden animated:(bool)animated
{
    [((TGUserInfoCollectionItemView *)self.view) setAvatarHidden:hidden animated:animated];
}

- (void)makeNameFieldFirstResponder
{
    [((TGUserInfoCollectionItemView *)self.view) makeNameFieldFirstResponder];
}

- (void)copyUpdatingAvatarToCacheWithUri:(NSString *)uri
{
    if ([self boundView] != nil && _updatingAvatar != nil && uri != nil)
    {
        [[TGRemoteImageView sharedCache] cacheImage:_updatingAvatar withData:nil url:[[NSString alloc] initWithFormat:@"{filter:circle:64x64}%@", uri] availability:TGCacheMemory];
    }
}

- (NSString *)editingFirstName
{
    return _editingFirstName;
}

- (NSString *)editingLastName
{
    return _editingLastName;
}

- (void)setShowCall:(bool)showCall
{
    _showCall = showCall;
    [((TGUserInfoCollectionItemView *)self.view) setShowCall:showCall];
}

- (void)actionStageActionRequested:(NSString *)action options:(id)options
{
    if ([action isEqualToString:@"avatarTapped"] || [action isEqualToString:@"callTapped"] || [action isEqualToString:@"profileMusicTapped"] || [action isEqualToString:@"starsRatingTapped"] || [action isEqualToString:@"walletBalanceTapped"] || [action isEqualToString:@"pinnedGiftTapped"])
    {
        [_interfaceHandle requestAction:action options:options];
    }
    else if ([action isEqualToString:@"editingNameChanged"])
    {
        if ([options[@"field"] isEqualToString:@"firstName"])
            _editingFirstName = options[@"text"];
        else if ([options[@"field"] isEqualToString:@"lastName"])
            _editingLastName = options[@"text"];
        
        [_interfaceHandle requestAction:@"editingNameChanged" options:nil];
    }
}

- (void)setBrandedDetailsTextScale:(CGFloat)brandedDetailsTextScale
{
    _brandedDetailsTextScale = brandedDetailsTextScale > FLT_EPSILON ? brandedDetailsTextScale : 1.0f;
    [(TGUserInfoCollectionItemView *)self.boundView setBrandedDetailsTextScale:_brandedDetailsTextScale];
}

@end
