#import "TGMusicPlayerController.h"
#import "TGOnegramSettings.h"
#import "TGOnegramPeerIdentity.h"
#import "TGTelegraphUserInfoController.h"
#import "TGOnegramActivityLog.h"
#import "TGOnegramRegistrationEstimate.h"
#import "../OnegramRuntime/OGPluginAvailability.h"
#if OG_PLUGINS_AVAILABLE
#import "../OnegramPlugins/OGPluginUI.h"
#import "../OnegramPlugins/OGPluginProfile.h"
#endif

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGLegacyComponentsContext.h"

#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"
#import "../submodules/LegacyComponents/LegacyComponents/SGraphObjectNode.h"

#import "TGDatabase.h"
#import "TGInterfaceManager.h"
#import "TGTelegraph.h"

#import "TGUserInfoCollectionItem.h"
#import "TGUserInfoPhoneCollectionItem.h"
#import "TGUserInfoEditingPhoneCollectionItem.h"
#import "TGUserInfoButtonCollectionItem.h"
#import "TGUserInfoEditingVariantCollectionItem.h"
#import "TGUserInfoAddPhoneCollectionItem.h"
#import "TGUserInfoVariantCollectionItem.h"
#import "TGDisclosureActionCollectionItem.h"
#import "TGSwitchCollectionItem.h"
#import "TGUserInfoUsernameCollectionItem.h"
#import "TGUserInfoCallsCollectionItem.h"
#import "TGProfileActionsCollectionItem.h"
#import "TGProfileActionsCollectionItemView.h"
#import "TGEditProfileController.h"
#import "TGProfileMediaSections.h"
#import "TGStarGift.h"
#import "TGProfileChannelCollectionItem.h"
#import "TGProfileColorController.h"
#import "TGUserExtendedInfo.h"
#import "TGBusinessInfo.h"
#import "TGBusinessLocationViewer.h"
#import "TGUserInfoBusinessHoursCollectionItem.h"
#import "TGUserInfoBusinessLocationCollectionItem.h"
#import "TGHeaderCollectionItem.h"
#import "TGMainTabsController.h"
#import "TGRootController.h"
#import "TGSharedMediaController.h"

#import "TGAppDelegate.h"
#import "TGTelegraph.h"
#import "TGForwardTargetController.h"
#import "TGAlertSoundController.h"
#import "TGPhoneLabelPickerController.h"
#import "TGCreateContactController.h"
#import "TGVCard.h"
#import "TGAddToExistingContactController.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "TGCustomActionSheet.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGRemoteImageView.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGModernGalleryController.h"
#import "TGUserAvatarGalleryModel.h"
#import "TGUserAvatarGalleryItem.h"

#import "TGSynchronizeContactsActor.h"

#import "TGCustomAlertView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMenuView.h"

#import "TGSharedMediaController.h"

#import "TGTelegramNetworking.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGTimerTarget.h"

#import "TGDialogListCompanion.h"

#import "TGUserSignal.h"
#import "TGAccountSignals.h"

#import "TGUserInfoTextCollectionItem.h"
#import "TGOnegramContactStatus.h"
#import "TGUserInfoEditingAboutCollectionItem.h"

#import "TGGroupsInCommonController.h"

#import "TGShareMenu.h"
#import "TGSendMessageSignals.h"
#import <Contacts/Contacts.h>
#import <AddressBook/AddressBook.h>

#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetController.h"

#import "TGLegacyComponentsContext.h"

#import "TGCustomAlertView.h"

#import "TGPresentation.h"
#import "../OnegramUI/Core/OGTheme.h"
#import "../OnegramUI/Core/OGSettingsAppearance.h"
#import "../OnegramUI/Core/OGProfileAppearance.h"

#import "TGMusicPlayer.h"
#import "TGMusicPlayerItem.h"
#import "TGMusicPlayerPlaylist.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGDocumentMediaAttachment.h"
#import "../OnegramRuntime/OGRemoteClock.h"
#import "TGPluginHost.h"
#import "TGPluginMenuSection.h"
#import "TGWalletCard.h"
#import "TGPeerWalletController.h"
#import "TGWalletCardView.h"
#import "TGCopyProtection.h"
#import "TGContactPhotoMenu.h"
#import "TGProfileSignals.h"

static const CGFloat TGTelegraphUserInfoActionsTopSpacing = 12.0f;

@interface TGTelegraphUserInfoController () <TGAlertSoundControllerDelegate, TGUserInfoEditingPhoneCollectionItemDelegate, TGPhoneLabelPickerControllerDelegate, TGCreateContactControllerDelegate, TGAddToExistingContactControllerDelegate
#if OG_PLUGINS_AVAILABLE
, OGPluginUIProfileHost
#endif
>
{
    bool _editing;
    int64_t _ogRegistrationRequestedUserId;
    UIEdgeInsets _defaultPhonesSectionInsets;
    UIEdgeInsets _defaultActionsSectionInsets;
    UIEdgeInsets _defaultSharedMediaSectionInsets;
    
    int64_t _sharedMediaPeerId;
#if OG_PLUGINS_AVAILABLE
    TGPluginMenuSection *_pluginMenuSection;
#endif
    NSDictionary *_sharedMediaOptions;
    bool _withoutActions;
    bool _withoutCompose;
    
    TGUser *_user;
    TGPhonebookContact *_phonebookInfo;
    NSMutableDictionary *_defaultNotificationSettings;
    NSMutableDictionary *_userNotificationSettings;
    int _sharedMediaCount;
    bool _isUserBlocked;
    int _userLink;
    
    bool _supportsCalls;
    bool _callsPrivate;
    
    TGCollectionMenuSection *_notificationSettingsSection;
    TGUserInfoVariantCollectionItem *_normalNotificationsItem;
    TGSwitchCollectionItem *_brandedNotificationsItem;
    TGUserInfoEditingVariantCollectionItem *_notificationsItem;
    TGUserInfoEditingVariantCollectionItem *_soundItem;
    
    TGCollectionMenuSection *_aboutSection;
    TGUserInfoEditingAboutCollectionItem *_editAboutItem;
    
    TGUserInfoButtonCollectionItem *_shareContactItem;
    
    TGCollectionMenuSection *_deleteContactSection;
    TGUserInfoButtonCollectionItem *_deleteContactItem;
    TGUserInfoButtonCollectionItem *_startSecretChatItem;
    TGUserInfoButtonCollectionItem *_copyProtectionItem;
    
    TGCollectionMenuSection *_contactNoteSection;
    TGUserInfoEditingAboutCollectionItem *_contactNoteItem;
    TGCollectionMenuSection *_contactPhotoSection;
    TGUserInfoButtonCollectionItem *_suggestPhotoItem;
    TGUserInfoButtonCollectionItem *_setPhotoItem;
    TGUserInfoButtonCollectionItem *_resetPhotoItem;
    TGContactPhotoMenu *_contactPhotoMenu;
    NSString *_contactNote;
    bool _hasPersonalPhoto;
    SMetaDisposable *_contactNoteDisposable;
    
    TGCollectionMenuSection *_blockUserSection;
    TGUserInfoButtonCollectionItem *_blockUserItem;

    TGCollectionMenuSection *_modernActionsSection;
    TGProfileActionsCollectionItem *_modernActionsItem;

    TGProfileMediaSections *_profileMedia;
    TGUserExtendedInfo *_extendedInfo;
    TGBusinessInfo *_businessInfo;
    TGUserInfoBusinessHoursCollectionItem *_businessHoursItem;
    SMetaDisposable *_extendedInfoDisposable;
    TGCollectionMenuSection *_personalChannelSection;
    TGProfileChannelCollectionItem *_personalChannelItem;
    TGHeaderCollectionItem *_personalChannelHeaderItem;
    
    NSIndexPath *_currentLabelPickerIndexPath;
    id<SDisposable> _profileMusicDisposable;
    
    TGProgressWindow *_progressWindow;
    
    NSTimer *_muteExpirationTimer;
    
    NSString *_about;
    int32_t _groupsInCommonCount;
    id<SDisposable> _updatedCachedDataDisposable;
    id<SDisposable> _cachedDataDisposable;
    SMetaDisposable *_updateAboutDisposable;
    
    bool _checked3dTouch;
    
    NSArray *_callMessages;
    NSArray *_profileMusicDocuments;
    TGDisclosureActionCollectionItem *_profileMusicItem;
    
    TGMenuContainerView *_tooltipContainerView;
    NSTimer *_tooltipTimer;
}

@end

static NSString *TGIOS6UserProfileMusicTitle(TGDocumentMediaAttachment *document)
{
    if (document == nil)
        return nil;

    NSString *title = nil;
    NSString *performer = nil;
    for (id attribute in document.attributes)
    {
        if ([attribute isKindOfClass:[TGDocumentAttributeAudio class]])
        {
            TGDocumentAttributeAudio *audio = (TGDocumentAttributeAudio *)attribute;
            title = [audio.title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            performer = [audio.performer stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            break;
        }
    }

    if (performer.length != 0 && title.length != 0)
        return [NSString stringWithFormat:@"%@ — %@", performer, title];
    if (title.length != 0)
        return title;
    if (performer.length != 0)
        return performer;
    if (document.fileName.length != 0)
        return document.fileName;
    return TGLocalized(@"Profile.Music");
}

static NSString *TGUserInfoStarsRatingNumberString(int64_t value)
{
    static NSNumberFormatter *formatter = nil;
    static NSString *formatterLanguageCode = nil;
    NSString *languageCode = effectiveLocalization().languageCode;
    if (formatter == nil || !TGStringCompare(formatterLanguageCode, languageCode))
    {
        formatter = [[NSNumberFormatter alloc] init];
        formatter.numberStyle = NSNumberFormatterDecimalStyle;
        if (languageCode.length != 0)
            formatter.locale = [[NSLocale alloc] initWithLocaleIdentifier:languageCode];
        formatterLanguageCode = languageCode;
    }
    NSString *result = [formatter stringFromNumber:@(value)];
    return result.length != 0 ? result : [[NSString alloc] initWithFormat:@"%lld", value];
}

@interface TGUserInfoStarsRatingItemView : TGMenuSheetItemView
{
    UILabel *_levelLabel;
    UIView *_trackView;
    UIView *_fillView;
    UILabel *_progressLabel;
    UILabel *_descriptionLabel;
    CGFloat _progress;
}

- (instancetype)initWithInfo:(TGUserExtendedInfo *)info;

@end

@implementation TGUserInfoStarsRatingItemView

- (instancetype)initWithInfo:(TGUserExtendedInfo *)info
{
    self = [super initWithType:TGMenuSheetItemTypeDefault];
    if (self != nil)
    {
        int32_t level = info.starsRatingLevel;
        
        _levelLabel = [[UILabel alloc] init];
        _levelLabel.backgroundColor = [UIColor clearColor];
        _levelLabel.font = TGBoldSystemFontOfSize(17.0f);
        _levelLabel.textAlignment = NSTextAlignmentCenter;
        _levelLabel.textColor = [UIColor blackColor];
        _levelLabel.text = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramRating.Level"), (int)level];
        [self addSubview:_levelLabel];
        
        _progress = 0.0f;
        NSString *progressText = nil;
        if (info.hasStarsRatingNextLevel && info.starsRatingNextLevelStars > info.starsRatingCurrentLevelStars)
        {
            double fraction = (double)(info.starsRatingStars - info.starsRatingCurrentLevelStars) / (double)(info.starsRatingNextLevelStars - info.starsRatingCurrentLevelStars);
            _progress = (CGFloat)MAX(0.0, MIN(1.0, fraction));
            progressText = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramRating.Progress"), TGUserInfoStarsRatingNumberString(info.starsRatingStars), TGUserInfoStarsRatingNumberString(info.starsRatingNextLevelStars), (int)(level + 1)];
        }
        else
        {
            _progress = 1.0f;
            progressText = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramRating.MaxLevel"), TGUserInfoStarsRatingNumberString(info.starsRatingStars)];
        }
        
        _trackView = [[UIView alloc] init];
        _trackView.backgroundColor = UIColorRGB(0xe5e5ea);
        _trackView.layer.cornerRadius = 3.0f;
        _trackView.clipsToBounds = true;
        [self addSubview:_trackView];
        
        _fillView = [[UIView alloc] init];
        _fillView.backgroundColor = TGAccentColor();
        _fillView.layer.cornerRadius = 3.0f;
        [_trackView addSubview:_fillView];
        
        _progressLabel = [[UILabel alloc] init];
        _progressLabel.backgroundColor = [UIColor clearColor];
        _progressLabel.font = TGSystemFontOfSize(13.0f);
        _progressLabel.textAlignment = NSTextAlignmentCenter;
        _progressLabel.textColor = UIColorRGB(0x8f8f8f);
        _progressLabel.numberOfLines = 0;
        _progressLabel.text = progressText;
        [self addSubview:_progressLabel];
        
        NSMutableArray *paragraphs = [[NSMutableArray alloc] init];
        [paragraphs addObject:TGLocalized(level < 0 ? @"OnegramRating.NegativeDescription" : @"OnegramRating.Description")];
        if (info.hasPendingStarsRating && info.pendingStarsRatingDate > 0)
        {
            NSDateFormatter *dateFormatter = [[NSDateFormatter alloc] init];
            NSString *languageCode = effectiveLocalization().languageCode;
            if (languageCode.length != 0)
                dateFormatter.locale = [[NSLocale alloc] initWithLocaleIdentifier:languageCode];
            dateFormatter.dateStyle = NSDateFormatterMediumStyle;
            dateFormatter.timeStyle = NSDateFormatterNoStyle;
            NSString *dateString = [dateFormatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:info.pendingStarsRatingDate]];
            [paragraphs addObject:[[NSString alloc] initWithFormat:TGLocalized(@"OnegramRating.Pending"), dateString, (int)info.pendingStarsRatingLevel]];
        }
        
        _descriptionLabel = [[UILabel alloc] init];
        _descriptionLabel.backgroundColor = [UIColor clearColor];
        _descriptionLabel.font = TGSystemFontOfSize(13.0f);
        _descriptionLabel.textAlignment = NSTextAlignmentCenter;
        _descriptionLabel.textColor = UIColorRGB(0x8f8f8f);
        _descriptionLabel.numberOfLines = 0;
        _descriptionLabel.text = [paragraphs componentsJoinedByString:@"\n\n"];
        [self addSubview:_descriptionLabel];
    }
    return self;
}

- (void)setDark
{
    _levelLabel.textColor = [UIColor whiteColor];
    _trackView.backgroundColor = UIColorRGB(0x3a3a3c);
    _progressLabel.textColor = UIColorRGB(0x777777);
    _descriptionLabel.textColor = UIColorRGB(0x777777);
}

- (void)setPallete:(TGMenuSheetPallete *)pallete
{
    _levelLabel.textColor = pallete.textColor;
    _trackView.backgroundColor = pallete.separatorColor;
    _fillView.backgroundColor = pallete.accentColor;
    _progressLabel.textColor = pallete.secondaryTextColor;
    _descriptionLabel.textColor = pallete.secondaryTextColor;
}

- (CGFloat)textHeight:(UILabel *)label width:(CGFloat)width
{
    if (label.text.length == 0)
        return 0.0f;
    return CGCeil([label.text sizeWithFont:label.font constrainedToSize:CGSizeMake(width, 10000.0f) lineBreakMode:NSLineBreakByWordWrapping].height);
}

- (CGFloat)preferredHeightForWidth:(CGFloat)width screenHeight:(CGFloat)__unused screenHeight
{
    CGFloat textWidth = MAX(0.0f, width - 30.0f * 2.0f);
    CGFloat height = 18.0f;
    height += [self textHeight:_levelLabel width:textWidth];
    height += 12.0f + 6.0f + 8.0f;
    height += [self textHeight:_progressLabel width:textWidth];
    height += 12.0f;
    height += [self textHeight:_descriptionLabel width:textWidth];
    height += 18.0f;
    return height;
}

- (bool)requiresDivider
{
    return true;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGFloat width = self.frame.size.width;
    CGFloat textWidth = MAX(0.0f, width - 30.0f * 2.0f);
    CGFloat offset = 18.0f;
    
    CGFloat levelHeight = [self textHeight:_levelLabel width:textWidth];
    _levelLabel.frame = CGRectMake(30.0f, offset, textWidth, levelHeight);
    offset += levelHeight + 12.0f;
    
    _trackView.frame = CGRectMake(30.0f, offset, textWidth, 6.0f);
    _fillView.frame = CGRectMake(0.0f, 0.0f, CGFloor(textWidth * _progress), 6.0f);
    offset += 6.0f + 8.0f;
    
    CGFloat progressHeight = [self textHeight:_progressLabel width:textWidth];
    _progressLabel.frame = CGRectMake(30.0f, offset, textWidth, progressHeight);
    offset += progressHeight + 12.0f;
    
    _descriptionLabel.frame = CGRectMake(30.0f, offset, textWidth, [self textHeight:_descriptionLabel width:textWidth]);
}

@end

@implementation TGTelegraphUserInfoController

- (instancetype)initWithUid:(int64_t)uid
{
    return [self initWithUid:uid withoutCompose:false];
}

- (instancetype)initWithUid:(int64_t)uid callMessages:(NSArray *)callMessages
{
    _callMessages = callMessages;
    return [self initWithUid:uid withoutCompose:false];
}

- (instancetype)initWithUid:(int64_t)uid withoutCompose:(bool)withoutCompose
{
    _withoutCompose = withoutCompose;
    return [self initWithUid:uid withoutActions:false sharedMediaPeerId:uid sharedMediaOptions:nil];
}

- (instancetype)initWithUid:(int64_t)uid withoutActions:(bool)withoutActions sharedMediaPeerId:(int64_t)sharedMediaPeerId sharedMediaOptions:(NSDictionary *)sharedMediaOptions
{
    self = [super init];
    if (self != nil)
    {
        [self setTitleText:TGLocalized(@"UserInfo.Title")];
        
        _uid = uid;
        _withoutActions = withoutActions;
        _sharedMediaPeerId = sharedMediaPeerId;
        _sharedMediaOptions = sharedMediaOptions;
#if OG_PLUGINS_AVAILABLE
        _pluginMenuSection = [[TGPluginMenuSection alloc] initWithMenuType:OGPluginMenuTypeProfileAction controller:self peerId:sharedMediaPeerId];
#endif
        
        _user = [TGDatabaseInstance() loadUser:_uid];
        _phonebookInfo = _user.phoneNumber.length != 0 ? [TGDatabaseInstance() phonebookContactByPhoneId:phoneMatchHash(_user.phoneNumber)] : nil;
        
        _defaultNotificationSettings = [[NSMutableDictionary alloc] initWithDictionary:@{@"muteUntil": @(0), @"soundId": @(1)}];
        _userNotificationSettings = [[NSMutableDictionary alloc] initWithDictionary:@{}];
        
        _defaultPhonesSectionInsets = self.phonesSection.insets;
        
        [self.userInfoItem setUser:_user animated:false];
        NSString *formattedPhone = _user.phoneNumber.length == 0 ? nil : [TGPhoneUtils formatPhone:_user.phoneNumber forceInternational:true];
        if (![TGPresentation classicTelegramStyle])
            self.userInfoItem.phoneNumber = _uid == TGTelegraphInstance.clientUserId ? TGOnegramOwnPhoneDisplay(formattedPhone) : TGOnegramPhoneDisplay(formattedPhone);
        if (![TGPresentation classicTelegramStyle])
            self.userInfoItem.username = _user.userName.length == 0 ? nil : [NSString stringWithFormat:@"@%@", _user.userName];
        self.userInfoItem.brandedDetailsTextScale = [OGTheme brandedTheme].profileAppearance.detailsTextScale;

        _profileMusicItem = [[TGDisclosureActionCollectionItem alloc] initWithTitle:@"" action:@selector(profileMusicPressed)];
        _profileMusicItem.hideArrow = true;
        _profileMusicItem.brandedProfileMusic = true;
        _profileMusicItem.deselectAutomatically = true;
        
        if (_withoutActions)
        {
            _defaultPhonesSectionInsets.bottom = 0;
            
            UIEdgeInsets actionsSectionInsets = self.actionsSection.insets;
            actionsSectionInsets.bottom = [OGTheme brandedTheme].profileAppearance.withoutActionsBottomInset;
            self.actionsSection.insets = actionsSectionInsets;
        }
        
        [self _updateCalls];
        
        _notificationsItem = [[TGUserInfoEditingVariantCollectionItem alloc] initWithTitle:TGLocalized(@"GroupInfo.Notifications") variant:nil action:@selector(notificationsPressed)];
        _notificationsItem.deselectAutomatically = true;
        _soundItem = [[TGUserInfoEditingVariantCollectionItem alloc] initWithTitle:TGLocalized(@"GroupInfo.Sound") variant:nil action:@selector(soundPressed)];
        _soundItem.deselectAutomatically = [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad;
        _notificationSettingsSection = [[TGCollectionMenuSection alloc] initWithItems:@[
            _notificationsItem,
            _soundItem
        ]];
        
        if (_uid == TGTelegraphInstance.clientUserId)
        {
            _updateAboutDisposable = [[SMetaDisposable alloc] init];
            
            _editAboutItem = [[TGUserInfoEditingAboutCollectionItem alloc] init];
            _editAboutItem.maxLength = 70;
            _editAboutItem.disallowNewLines = true;
            _editAboutItem.placeholder = TGLocalized(@"UserInfo.About.Placeholder");
            _editAboutItem.showRemainingCount = true;
            _editAboutItem.returnKeyType = UIReturnKeyDone;
            __weak TGTelegraphUserInfoController *weakSelf = self;
            _editAboutItem.heightChanged = ^ {
                __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
                if (strongSelf != nil) {
                    [strongSelf.collectionLayout invalidateLayout];
                    [strongSelf.collectionView layoutSubviews];
                }
            };
            _editAboutItem.returned = ^ {
                __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
                if (strongSelf != nil) {
                    [strongSelf donePressed];
                }
            };
            
            _aboutSection = [[TGCollectionMenuSection alloc] initWithItems:@[ _editAboutItem ]];
            
            UIEdgeInsets notificationSettingsInsets = _notificationSettingsSection.insets;
            notificationSettingsInsets.bottom = 0;
            _notificationSettingsSection.insets = notificationSettingsInsets;
        }
        
        [self setupContactEditingItems];
        
        _startSecretChatItem = [[TGUserInfoButtonCollectionItem alloc] initWithTitle:TGLocalized(@"UserInfo.StartSecretChat") action:@selector(startSecretChatPressed)];
        _startSecretChatItem.deselectAutomatically = true;
        _startSecretChatItem.iconName = @"chat-left-quote-fill";
        _startSecretChatItem.titleColor = [TGPresentation brandedIOS6Style] ? [OGTheme brandedTheme].settingsAppearance.titleColor : self.presentation.pallete.collectionMenuAccentColor;
        
        _normalNotificationsItem = [[TGUserInfoVariantCollectionItem alloc] initWithTitle:TGLocalized(@"GroupInfo.Notifications") variant:nil action:@selector(notificationsPressed)];
        _normalNotificationsItem.deselectAutomatically = true;
        _normalNotificationsItem.iconName = @"bell-fill";
        _brandedNotificationsItem = [[TGSwitchCollectionItem alloc] initWithTitle:TGLocalized(@"GroupInfo.Notifications") isOn:true];
        _brandedNotificationsItem.iconName = @"bell-fill";
        _brandedNotificationsItem.brandedUserInfoStyle = true;
        __weak TGTelegraphUserInfoController *weakNotificationsSelf = self;
        _brandedNotificationsItem.toggled = ^(bool value, __unused TGSwitchCollectionItem *item)
        {
            TGTelegraphUserInfoController *strongSelf = weakNotificationsSelf;
            if (strongSelf != nil)
                [strongSelf _commitEnableNotifications:@(value) orMuteFor:0];
        };
        _sharedMediaItem = [[TGUserInfoVariantCollectionItem alloc] initWithTitle:TGLocalized(@"GroupInfo.SharedMedia") variant:nil action:@selector(sharedMediaPressed)];
        _sharedMediaItem.iconName = @"book-fill";
        _groupsInCommonItem = [[TGUserInfoVariantCollectionItem alloc] initWithTitle:TGLocalized(@"UserInfo.GroupsInCommon") variant:@"" action:@selector(groupsInCommonPressed)];
        _groupsInCommonItem.iconName = @"person-lines-fill";
        _sharedMediaSection = [[TGCollectionMenuSection alloc] initWithItems:@[_sharedMediaItem, _normalNotificationsItem]];
        _sharedMediaSection.insets = [TGPresentation brandedIOS6Style] ? [OGTheme brandedTheme].profileAppearance.sharedMediaSectionInsets : UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);
        
        self.actionsSection.insets = [TGPresentation brandedIOS6Style] ? [OGTheme brandedTheme].profileAppearance.compactSectionInsets : UIEdgeInsetsZero;
        
        _deleteContactItem = [[TGUserInfoButtonCollectionItem alloc] initWithTitle:TGLocalized(@"UserInfo.DeleteContact") action:@selector(deleteContactPressed)];
        _deleteContactItem.editing = true;
        _deleteContactItem.deselectAutomatically = true;
        _deleteContactItem.titleColor = self.presentation.pallete.collectionMenuDestructiveColor;
        _deleteContactSection = [[TGCollectionMenuSection alloc] initWithItems:@[_deleteContactItem]];

        _blockUserItem = [[TGUserInfoButtonCollectionItem alloc] initWithTitle:@"" action:@selector(blockUserPressed)];
        _blockUserItem.deselectAutomatically = true;
        _blockUserItem.titleColor = self.presentation.pallete.collectionMenuDestructiveColor;
        if ([TGPresentation brandedIOS6Style])
        {
            OGSettingsAppearance *settingsAppearance = [OGTheme brandedTheme].settingsAppearance;
            _blockUserItem.centeredTitle = settingsAppearance.blockButtonTitleCentered;
            _blockUserItem.showsDisclosureIndicator = settingsAppearance.blockButtonShowsDisclosure;
        }
        _blockUserSection = [[TGCollectionMenuSection alloc] initWithItems:@[_blockUserItem]];
        _blockUserSection.insets = [TGPresentation brandedIOS6Style] ? [OGTheme brandedTheme].profileAppearance.blockSectionInsets : UIEdgeInsetsMake(22.0f, 0.0f, 44.0f, 0.0f);

        _defaultActionsSectionInsets = self.actionsSection.insets;
        _defaultSharedMediaSectionInsets = _sharedMediaSection.insets;

        _modernActionsItem = [[TGProfileActionsCollectionItem alloc] initWithTarget:self];
        _modernActionsSection = [[TGCollectionMenuSection alloc] initWithItems:@[_modernActionsItem]];
        _modernActionsSection.insets = UIEdgeInsetsZero;
        [self setupProfileMediaItems];
        
        _copyProtectionItem = [[TGUserInfoButtonCollectionItem alloc] initWithTitle:[TGCopyProtection toggleTitleForPeerId:_uid] action:@selector(copyProtectionPressed)];
        _copyProtectionItem.deselectAutomatically = true;
        _copyProtectionItem.titleColor = _startSecretChatItem.titleColor;
        
        bool outdated = false;
        _userLink = [TGDatabaseInstance() loadUserLink:_uid outdated:&outdated];
        
        TGCachedUserData *cachedUserData = [TGDatabaseInstance() _userCachedDataSync:_uid];
        _about = cachedUserData.about;
        _businessInfo = cachedUserData.businessInfo;
        _contactNote = cachedUserData.contactNote;
        _hasPersonalPhoto = cachedUserData.hasPersonalPhoto;
        self.userInfoItem.about = _about;
        
        if (_uid == 777000 || _uid == 333000) {
            self.userInfoItem.automaticallyManageUserPresence = false;
        }
        else if (_uid == TGTelegraphInstance.clientUserId)
        {
            self.userInfoItem.automaticallyManageUserPresence = false;
            self.userInfoItem.customStatus = TGLocalized(@"Presence.online");
        }
        
        [self _updatePhonesAndActions];
        [self _updateNotificationSettings:false];
        [self _updateSharedMediaCount];
        [self _updateUserBlocked];
        
        [ActionStageInstance() dispatchOnStageQueue:^
        {
            [ActionStageInstance() watchForPaths:@[
                @"/tg/userdatachanges",
                @"/tg/userpresencechanges",
                @"/as/updateRelativeTimestamps",
                @"/tg/contactlist",
                @"/tg/phonebook",
                @"/tg/blockedUsers",
                @"/tg/calls/enabled",
                [[NSString alloc] initWithFormat:@"/tg/sharedMediaCount/(%" PRIx64 ")", (int64_t)_uid]
            ] watcher:self];
            
            [ActionStageInstance() watchForPath:[NSString stringWithFormat:@"/tg/peerSettings/(%" PRId64 ")", _uid] watcher:self];
            [ActionStageInstance() requestActor:[NSString stringWithFormat:@"/tg/peerSettings/(%" PRId64 ",cachedOnly)", _uid] options:@{@"peerId": @(_uid)} watcher:self];
            [ActionStageInstance() watchForPath:[NSString stringWithFormat:@"/tg/peerSettings/(%" PRId64 ")", TGPeerIdNotificationDefaultsPrivate] watcher:self];
            [ActionStageInstance() requestActor:[NSString stringWithFormat:@"/tg/peerSettings/(%lld,cachedOnly)", TGPeerIdNotificationDefaultsPrivate] options:[NSDictionary dictionaryWithObject:[NSNumber numberWithLongLong:TGPeerIdNotificationDefaultsPrivate] forKey:@"peerId"] watcher:self];
            
            [ActionStageInstance() requestActor:@"/tg/blockedUsers/(cached)" options:nil watcher:self];
        }];
        
        __weak TGTelegraphUserInfoController *weakSelf = self;
        [self _reloadProfileSavedMusic];
        _updatedCachedDataDisposable = [[TGUserSignal updatedUserCachedDataWithUserId:_uid] startWithNext:nil];
        _cachedDataDisposable = [[[TGDatabaseInstance() userCachedData:_uid] deliverOn:[SQueue mainQueue]] startWithNext:^(TGCachedUserData *data) {
            __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
            if (strongSelf != nil) {
                strongSelf->_copyProtectionItem.title = (data.copyProtectedBySelf || data.copyProtectedByPeer) ? TGLocalized(@"PeerInfo.EnableSharing") : TGLocalized(@"PeerInfo.DisableSharing");
                if (!TGStringCompare(strongSelf->_contactNote, data.contactNote) || strongSelf->_hasPersonalPhoto != data.hasPersonalPhoto) {
                    [strongSelf applyContactNote:data.contactNote hasPersonalPhoto:data.hasPersonalPhoto];
                }
                if (strongSelf->_businessInfo != data.businessInfo && ![strongSelf->_businessInfo isEqual:data.businessInfo]) {
                    strongSelf->_businessInfo = data.businessInfo;
                    [strongSelf _updatePhonesAndActions];
                }
                if (!TGStringCompare(strongSelf->_about, data.about) || strongSelf->_groupsInCommonCount != data.groupsInCommonCount || strongSelf->_supportsCalls != data.supportsCalls || strongSelf->_callsPrivate != data.callsPrivate) {
                    bool forceUpdate = !TGStringCompare(strongSelf->_about, data.about) || strongSelf->_supportsCalls != data.supportsCalls;
                    if ((strongSelf->_groupsInCommonCount != 0) != (data.groupsInCommonCount != 0)) {
                        forceUpdate = true;
                    }
                    strongSelf->_about = data.about;
                    strongSelf.userInfoItem.about = data.about;
                    strongSelf->_groupsInCommonCount = data.groupsInCommonCount;
                    [strongSelf->_groupsInCommonItem setVariant:[NSString stringWithFormat:@"%d", data.groupsInCommonCount]];
                    strongSelf->_supportsCalls = data.supportsCalls;
                    strongSelf->_callsPrivate = data.callsPrivate;
                    
                    strongSelf.userInfoItem.showCall = strongSelf->_supportsCalls;
                    
                    if (strongSelf.userInfoItem.showCall)
                    {
                        TGDispatchAfter(0.3, dispatch_get_main_queue(), ^{
                            [strongSelf setupCallTooltip];
                        });
                    }
                    
                    if (forceUpdate) {
                        [strongSelf _updatePhonesAndActions];
                    }
                }
            }
        }];
    }
    return self;
}

- (void)_reloadProfileSavedMusic
{
    __weak TGTelegraphUserInfoController *weakSelf = self;
    _profileMusicDisposable = [[[[TGUserSignal profileSavedMusicWithUserId:_uid] deliverOn:[SQueue mainQueue]] take:1] startWithNext:^(id value)
    {
        TGTelegraphUserInfoController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;

        NSArray *documents = [value isKindOfClass:[NSArray class]] ? value : @[];
        TGDocumentMediaAttachment *oldDocument = strongSelf->_profileMusicDocuments.count != 0 ? strongSelf->_profileMusicDocuments[0] : nil;
        strongSelf->_profileMusicDocuments = documents;
        TGDocumentMediaAttachment *document = documents.count != 0 ? documents[0] : nil;

        if ([TGPresentation brandedIOS6Style])
        {
            strongSelf.userInfoItem.profileMusicDocument = document;
            NSArray *sections = strongSelf.menuSections.sections;
            for (NSUInteger i = 0; i < sections.count; i++)
            {
                TGCollectionMenuSection *section = sections[i];
                NSUInteger musicIndex = [section.items indexOfObject:strongSelf->_profileMusicItem];
                if (musicIndex != NSNotFound)
                {
                    [strongSelf.menuSections beginRecordingChanges];
                    [strongSelf.menuSections deleteItemFromSection:i atIndex:musicIndex];
                    [strongSelf.menuSections commitRecordedChanges:strongSelf.collectionView];
                    break;
                }
            }
            [strongSelf.collectionLayout invalidateLayout];
            [strongSelf.collectionView layoutSubviews];
            return;
        }

        strongSelf.userInfoItem.profileMusicDocument = nil;
        NSArray *sections = strongSelf.menuSections.sections;
        NSUInteger profileSectionIndex = NSNotFound;
        NSUInteger profileItemIndex = NSNotFound;
        for (NSUInteger i = 0; i < sections.count; i++)
        {
            TGCollectionMenuSection *section = sections[i];
            NSUInteger index = [section.items indexOfObject:strongSelf.userInfoItem];
            if (index != NSNotFound)
            {
                profileSectionIndex = i;
                profileItemIndex = index;
                break;
            }
        }

        if (profileSectionIndex != NSNotFound)
        {
            TGCollectionMenuSection *profileSection = sections[profileSectionIndex];
            NSUInteger currentMusicIndex = [profileSection.items indexOfObject:strongSelf->_profileMusicItem];
            bool hadMusic = currentMusicIndex != NSNotFound;
            bool hasMusic = document != nil;

            if (hasMusic)
                [strongSelf _setProfileMusicItemDocument:document];

            if (!hadMusic && hasMusic)
            {
                [strongSelf.menuSections beginRecordingChanges];
                [strongSelf.menuSections insertItem:strongSelf->_profileMusicItem toSection:profileSectionIndex atIndex:MIN(profileItemIndex + 1, profileSection.items.count)];
                [strongSelf.menuSections commitRecordedChanges:strongSelf.collectionView];
                [strongSelf updateModernActionsSectionInsets];
            }
            else if (hadMusic && !hasMusic)
            {
                [strongSelf.menuSections beginRecordingChanges];
                [strongSelf.menuSections deleteItemFromSection:profileSectionIndex atIndex:currentMusicIndex];
                [strongSelf.menuSections commitRecordedChanges:strongSelf.collectionView];
                [strongSelf updateModernActionsSectionInsets];
            }
            else if (hasMusic && oldDocument.documentId != document.documentId)
            {
                [strongSelf _setProfileMusicItemDocument:document];
            }
        }
    }];
}

- (void)_setProfileMusicItemDocument:(TGDocumentMediaAttachment *)document
{
    _profileMusicItem.musicDocument = document;
    _profileMusicItem.title = TGIOS6UserProfileMusicTitle(document);
}

- (void)updateModernActionsSectionInsets
{
    if (_modernActionsSection == nil)
        return;
    bool hasMusic = false;
    for (TGCollectionMenuSection *section in self.menuSections.sections)
    {
        if ([section.items containsObject:self.userInfoItem])
        {
            hasMusic = [section.items containsObject:_profileMusicItem];
            break;
        }
    }
    UIEdgeInsets insets = UIEdgeInsetsMake(hasMusic ? TGTelegraphUserInfoActionsTopSpacing : 0.0f, 0.0f, 0.0f, 0.0f);
    if (UIEdgeInsetsEqualToEdgeInsets(_modernActionsSection.insets, insets))
        return;
    _modernActionsSection.insets = insets;
    [self.collectionLayout invalidateLayout];
}

- (void)profileMusicPressed
{
    TGDocumentMediaAttachment *document = _profileMusicDocuments.count != 0 ? _profileMusicDocuments[0] : nil;
    [self _playProfileMusicDocument:document];
}

- (void)_playProfileMusicDocument:(TGDocumentMediaAttachment *)document
{
    if (document == nil)
        return;

    TGMusicPlayerItem *item = [TGMusicPlayerItem itemWithInstantDocument:document];
    if (item == nil || item.isVoice)
        return;

    __weak TGTelegraphUserInfoController *weakSelf = self;
    [[[[TGTelegraphInstance.musicPlayer playingStatus] take:1] deliverOn:[SQueue mainQueue]] startWithNext:^(TGMusicPlayerStatus *status)
    {
        TGTelegraphUserInfoController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;

        if (status.item != nil && [status.item.key isEqual:item.key])
        {
            if (status.paused)
                [TGTelegraphInstance.musicPlayer controlPlay];
            [TGMusicPlayerController presentFromNavigationController:strongSelf.navigationController presentation:strongSelf.presentation];
            return;
        }

        NSMutableArray *items = [[NSMutableArray alloc] init];
        for (TGDocumentMediaAttachment *track in strongSelf->_profileMusicDocuments)
        {
            TGMusicPlayerItem *trackItem = [TGMusicPlayerItem itemWithInstantDocument:track];
            if (trackItem != nil && !trackItem.isVoice)
                [items addObject:trackItem];
        }
    [_profileMusicDisposable dispose];
        if (items.count == 0)
            [items addObject:item];
        TGMusicPlayerPlaylist *playlist = [[TGMusicPlayerPlaylist alloc] initWithVoice:false items:items itemKeyAliases:@{} markItemAsViewed:nil];
        [TGTelegraphInstance.musicPlayer setPlaylist:[SSignal single:playlist] initialItemKey:item.key metadata:@{ @"profileMusicPeerId": @(strongSelf->_uid), @"profileSavedMusic": @true }];
        [TGMusicPlayerController presentFromNavigationController:strongSelf.navigationController presentation:strongSelf.presentation];
    }];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self name:TGOnegramSettingsDidChangeNotification object:nil];
    [_extendedInfoDisposable dispose];
    [_updatedCachedDataDisposable dispose];
    [_cachedDataDisposable dispose];
    [_updateAboutDisposable dispose];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    
    OGSettingsAppearance *settingsAppearance = [OGTheme brandedTheme].settingsAppearance;
    _startSecretChatItem.titleColor = [TGPresentation brandedIOS6Style] ? settingsAppearance.titleColor : presentation.pallete.collectionMenuAccentColor;
    bool brandedIOS6Style = [TGPresentation brandedIOS6Style];
    _blockUserItem.titleColor = brandedIOS6Style ? settingsAppearance.destructiveColor : presentation.pallete.collectionMenuDestructiveColor;
    _blockUserItem.centeredTitle = brandedIOS6Style && settingsAppearance.blockButtonTitleCentered;
    _blockUserItem.showsDisclosureIndicator = !brandedIOS6Style || settingsAppearance.blockButtonShowsDisclosure;
    _deleteContactItem.titleColor = brandedIOS6Style ? settingsAppearance.destructiveColor : presentation.pallete.collectionMenuDestructiveColor;
}

- (void)_resetCollectionView
{
    [super _resetCollectionView];
    
    if ([self.collectionView respondsToSelector:@selector(setKeyboardDismissMode:)])
        self.collectionView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    
    [self check3DTouch];
    [self requestExtendedInfoIfNeeded];
}

- (void)willRotateToInterfaceOrientation:(UIInterfaceOrientation)toInterfaceOrientation duration:(NSTimeInterval)duration
{
    [super willRotateToInterfaceOrientation:toInterfaceOrientation duration:duration];
    
    [self tooltipTimerTick];
}

- (void)didRotateFromInterfaceOrientation:(UIInterfaceOrientation)fromInterfaceOrientation
{
    [super didRotateFromInterfaceOrientation:fromInterfaceOrientation];
#if OG_PLUGINS_AVAILABLE
    [OGPluginProfile refreshRowsForController:self];
    [self.collectionView reloadData];
#endif
}

#pragma mark -

- (void)_updateCalls
{
    if (_callMessages != nil)
    {
        NSUInteger callsSectionIndex = [self indexForSection:self.callsSection];
        for (int i = (int)self.callsSection.items.count - 1; i >= 0; i--)
        {
            [self.menuSections deleteItemFromSection:callsSectionIndex atIndex:0];
        }
        
        if (!_editing)
        {
            if (callsSectionIndex != NSNotFound)
            {
                TGUserInfoCallsCollectionItem *callsItem = [[TGUserInfoCallsCollectionItem alloc] init];
                [callsItem setCallMessages:_callMessages];
                [self.menuSections addItemToSection:callsSectionIndex item:callsItem];
            }
        }
    }
}

- (void)_updatePhonesAndActions
{
#if OG_PLUGINS_AVAILABLE
    [OGPluginProfile prepareRowsForController:self];
#endif
    bool isContact = _phonebookInfo != nil;
    if (self.navigationItem.rightBarButtonItem == nil)
    {
        [self setRightBarButtonItem:[TGPresentation navigationBarButtonItemWithTitle:TGLocalized(@"Common.Edit") style:UIBarButtonItemStylePlain target:self action:@selector(editPressed)] animated:false];
    }
    
    NSUInteger usernameSectionIndex = [self indexForSection:self.usernameSection];
    if (usernameSectionIndex != NSNotFound)
    {
        for (int i = (int)self.usernameSection.items.count - 1; i >= 0; i--)
        {
            [self.menuSections deleteItemFromSection:usernameSectionIndex atIndex:0];
        }
        
        for (int j = 0; j < 2; j++) {
            bool processAbout = j == 1;
            bool processUsername = j == 0;
            
                processAbout = !processAbout;
                processUsername = !processUsername;
            
            if (processAbout && !_editing && _about.length != 0 && ![TGPresentation brandedIOS6Style])
            {
                TGUserInfoTextCollectionItem *infoItem = [[TGUserInfoTextCollectionItem alloc] init];
                infoItem.highlightLinks = _user.kind == TGUserKindBot || _user.kind == TGUserKindSmartBot;
                infoItem.title = [self usesModernProfileLayout] ? TGLocalized(@"OnegramProfile.LabelAbout") : TGLocalized(@"Profile.About");
                infoItem.text = _about;
                __weak TGTelegraphUserInfoController *weakSelf = self;
                infoItem.followLink = ^(NSString *link) {
                    TGTelegraphUserInfoController *strongSelf = weakSelf;
                    if (strongSelf != nil) {
                        [strongSelf followLink:link];
                    }
                };
                [self.menuSections addItemToSection:usernameSectionIndex item:infoItem];
            }
            
            if (processUsername && !_editing && _user.userName.length != 0 && ![TGPresentation brandedIOS6Style])
            {
                TGUserInfoUsernameCollectionItem *usernameItem = [[TGUserInfoUsernameCollectionItem alloc] initWithLabel:[self usesModernProfileLayout] ? TGLocalized(@"OnegramProfile.LabelUsername") : TGLocalized(@"Profile.Username") username:[[NSString alloc] initWithFormat:@"@%@", _user.userName]];
                usernameItem.lastInList = ![TGOnegramSettings boolForKey:TGOnegramSettingGeneralShowPeerIds];
                usernameItem.action = @selector(shareUserInfoPressed);
                [self.menuSections addItemToSection:usernameSectionIndex item:usernameItem];
            }
        }

        if (!_editing && _contactNote.length != 0 && [self canEditContactDetails])
        {
            TGUserInfoTextCollectionItem *noteItem = [[TGUserInfoTextCollectionItem alloc] init];
            noteItem.transparent = ![TGPresentation brandedIOS6Style];
            noteItem.title = TGLocalized(@"ContactInfo.Note");
            noteItem.text = _contactNote;
            [self.menuSections addItemToSection:usernameSectionIndex item:noteItem];
        }

        if (!_editing && [self usesModernProfileLayout] && [_extendedInfo birthdayString].length != 0)
        {
            TGUserInfoTextCollectionItem *birthdayItem = [[TGUserInfoTextCollectionItem alloc] init];
            birthdayItem.title = TGLocalized(@"OnegramProfile.Birthday");
            birthdayItem.text = [_extendedInfo birthdayString];
            [self.menuSections addItemToSection:usernameSectionIndex item:birthdayItem];
        }

        if (!_editing && ![TGPresentation brandedIOS6Style] && _user.kind == TGUserKindGeneric && _user.uid != TGTelegraphInstance.clientUserId)
        {
            NSString *contactStatusText = nil;
            switch ([TGOnegramContactStatusStore statusForUserId:_user.uid])
            {
                case TGOnegramContactStatusMutual:
                    contactStatusText = TGLocalized(@"OnegramProfile.ContactMutual");
                    break;
                case TGOnegramContactStatusContact:
                    contactStatusText = TGLocalized(@"OnegramProfile.ContactOneWay");
                    break;
                default:
                    break;
            }
            if (contactStatusText != nil)
            {
                TGUserInfoTextCollectionItem *contactStatusItem = [[TGUserInfoTextCollectionItem alloc] init];
                contactStatusItem.title = TGLocalized(@"OnegramProfile.ContactStatus");
                contactStatusItem.text = contactStatusText;
                [self.menuSections addItemToSection:usernameSectionIndex item:contactStatusItem];
            }
        }

        if (!_editing && ![TGPresentation brandedIOS6Style] && _user.kind == TGUserKindGeneric && _user.uid != TGTelegraphInstance.clientUserId)
        {
            int32_t onlineDate = [TGOnegramActivityLog lastOnlineDateForUserId:_user.uid];
            if (onlineDate > 0 && _user.presence.lastSeen <= 0 && !_user.presence.online)
            {
                TGUserInfoTextCollectionItem *onlineItem = [[TGUserInfoTextCollectionItem alloc] init];
                onlineItem.title = TGLocalized(@"OnegramProfile.LastOnlineLocal");
                NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
                [formatter setDateStyle:NSDateFormatterMediumStyle];
                [formatter setTimeStyle:NSDateFormatterShortStyle];
                onlineItem.text = [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:onlineDate]];
                [self.menuSections addItemToSection:usernameSectionIndex item:onlineItem];
            }
        }

        if (!_editing && ![TGPresentation brandedIOS6Style] && _user.kind == TGUserKindGeneric && [TGOnegramSettings boolForKey:TGOnegramSettingGeneralShowPeerIds])
        {
            NSString *registration = [TGOnegramRegistrationEstimate estimatedRegistrationTextForUserId:_user.uid];
            if (_ogRegistrationRequestedUserId != _user.uid)
            {
                _ogRegistrationRequestedUserId = _user.uid;
                __weak TGTelegraphUserInfoController *weakSelf = self;
                [TGOnegramRegistrationEstimate loadRegistrationTextForUserId:_user.uid completion:^(__unused NSString *text)
                {
                    __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
                    if (strongSelf != nil)
                        [strongSelf _updatePhonesAndActions];
                }];
            }
            if (registration != nil)
            {
                TGUserInfoTextCollectionItem *registrationItem = [[TGUserInfoTextCollectionItem alloc] init];
                registrationItem.title = TGLocalized(@"OnegramProfile.Registration");
                registrationItem.text = registration;
                [self.menuSections addItemToSection:usernameSectionIndex item:registrationItem];
            }
        }

        if (!_editing && ![TGPresentation brandedIOS6Style])
        {
            for (TGCollectionItem *item in [self businessInfoItems])
                [self.menuSections addItemToSection:usernameSectionIndex item:item];
        }

        if (!_editing && [TGOnegramSettings boolForKey:TGOnegramSettingGeneralShowPeerIds] && ![TGPresentation brandedIOS6Style])
        {
            for (TGCollectionItem *item in TGOnegramPeerIdentityItems(_user.uid, _user.photoUrlSmall))
                [self.menuSections addItemToSection:usernameSectionIndex item:item];
        }
    }
    
    NSUInteger phonesSectionIndex = [self indexForSection:self.phonesSection];
    if (phonesSectionIndex == NSNotFound)
        return;
    
    for (int i = (int)self.phonesSection.items.count - 1; i >= 0; i--)
    {
        [self.menuSections deleteItemFromSection:phonesSectionIndex atIndex:0];
    }
    
    NSMutableArray *phoneNumbers = [[NSMutableArray alloc] init];
    
    if (_phonebookInfo != nil)
        [phoneNumbers addObjectsFromArray:_phonebookInfo.phoneNumbers];
    else if (_user.phoneNumber.length != 0)
    {
        TGPhoneNumber *phoneNumber = [[TGPhoneNumber alloc] initWithLabel:TGLocalized(@"UserInfo.GenericPhoneLabel") number:_user.phoneNumber];
        [phoneNumbers addObject:phoneNumber];
    }
    
    int index = -1;
    for (TGPhoneNumber *phoneNumber in phoneNumbers)
    {
        index++;
        
        if (_editing && isContact)
        {
            TGUserInfoEditingPhoneCollectionItem *editingPhoneItem = [[TGUserInfoEditingPhoneCollectionItem alloc] init];
            editingPhoneItem.delegate = self;
            [editingPhoneItem setLabel:phoneNumber.label];
            [editingPhoneItem setPhone:phoneNumber.number];
            [self.menuSections addItemToSection:phonesSectionIndex item:editingPhoneItem];
        }
        else if (![TGPresentation brandedIOS6Style])
        {
            bool hidesOwnPhone = (_user.uid == TGTelegraphInstance.clientUserId && [TGOnegramSettings boolForKey:TGOnegramSettingGeneralHidePhone]) || TGOnegramStreamerMode();
            NSString *formattedPhone = hidesOwnPhone ? TGOnegramOwnPhoneDisplay([TGPhoneUtils formatPhone:phoneNumber.number forceInternational:true]) : [TGPhoneUtils formatPhone:phoneNumber.number forceInternational:false];
            if (formattedPhone.length == 0)
                continue;
            TGUserInfoPhoneCollectionItem *phoneItem = [[TGUserInfoPhoneCollectionItem alloc] initWithLabel:[self profilePhoneLabel:phoneNumber.label singleNumber:phoneNumbers.count == 1] phone:hidesOwnPhone ? nil : phoneNumber.number formattedPhone:formattedPhone phoneColor:_phonebookInfo.phoneNumbers.count > 1 && [[TGPhoneUtils cleanPhone:phoneNumber.number] isEqualToString:[TGPhoneUtils cleanPhone:_user.phoneNumber]] ? ([TGPresentation classicTelegramStyle] ? UIColorRGB(0x347fd4) : self.presentation.pallete.dialogEncryptedColor) : self.presentation.pallete.collectionMenuAccentColor action:hidesOwnPhone ? NULL : @selector(phonePressed:)];
            phoneItem.lastInList = index == (int)_phonebookInfo.phoneNumbers.count - 1;
            [self.menuSections addItemToSection:phonesSectionIndex item:phoneItem];
        }
    }
    
    if (_editing && isContact)
    {
        NSInteger phonesSectionIndex = [self indexForSection:self.phonesSection];
        if (phonesSectionIndex != NSNotFound)
        {
            [self.menuSections insertItem:[[TGUserInfoAddPhoneCollectionItem alloc] initWithAction:@selector(addPhonePressed)] toSection:phonesSectionIndex atIndex:self.phonesSection.items.count];
        }
    }
    
    bool isCurrentUser = (_user.uid == TGTelegraphInstance.clientUserId);
    bool modernLayout = [self usesModernProfileLayout];
    bool telegramActions = [self usesTelegramProfileActions];
    
    if (_editing)
    {
        NSUInteger actionsSectionIndex = [self indexForSection:self.actionsSection];
        if (actionsSectionIndex != NSNotFound)
            [self.menuSections deleteSection:actionsSectionIndex];
        
        NSUInteger sharedMediaSectionIndex = [self indexForSection:_sharedMediaSection];
        if (sharedMediaSectionIndex != NSNotFound)
            [self.menuSections deleteSection:sharedMediaSectionIndex];
        
        NSUInteger notificationSettingsIndex = [self indexForSection:_notificationSettingsSection];
        if (!isCurrentUser)
        {
            if (notificationSettingsIndex == NSNotFound)
            {
                NSUInteger phonesSectionIndex = [self indexForSection:self.phonesSection];
                if (phonesSectionIndex != NSNotFound)
                    [self.menuSections insertSection:_notificationSettingsSection atIndex:phonesSectionIndex + 1];
                
                notificationSettingsIndex = [self indexForSection:_notificationSettingsSection];
            }
        }
            
        NSUInteger aboutSectionIndex = [self indexForSection:_aboutSection];
        if (aboutSectionIndex == NSNotFound)
        {
            NSUInteger aboveSectionIndex = notificationSettingsIndex;
            NSUInteger phoneSectionIndex = [self indexForSection:self.phonesSection];
            if (phoneSectionIndex != NSNotFound)
                aboveSectionIndex = phoneSectionIndex;
            
            if (aboveSectionIndex != NSNotFound)
            {
                _editAboutItem.text = _about;
                
                [self.menuSections insertSection:_aboutSection atIndex:aboveSectionIndex + 1];
            }
        }
        
        if ([self canEditContactDetails] && notificationSettingsIndex != NSNotFound && [self indexForSection:_contactNoteSection] == NSNotFound)
        {
            _contactNoteItem.text = _contactNote ?: @"";
            [self updateContactPhotoItems];
            [self.menuSections insertSection:_contactNoteSection atIndex:notificationSettingsIndex];
            [self.menuSections insertSection:_contactPhotoSection atIndex:notificationSettingsIndex + 1];
            notificationSettingsIndex = [self indexForSection:_notificationSettingsSection];
        }
        
        NSUInteger deleteContactSectionIndex = [self indexForSection:_deleteContactSection];
        if (deleteContactSectionIndex == NSNotFound && isContact)
        {
            NSUInteger aboveSectionIndex = notificationSettingsIndex;
            NSUInteger aboutSectionIndex = [self indexForSection:_aboutSection];
            if (aboutSectionIndex != NSNotFound)
                aboveSectionIndex = aboutSectionIndex;
            
            if (aboveSectionIndex != NSNotFound)
                [self.menuSections insertSection:_deleteContactSection atIndex:aboveSectionIndex + 1];
        }
        
        NSUInteger blockUserSection = [self indexForSection:_blockUserSection];
        if (blockUserSection != NSNotFound)
            [self.menuSections deleteSection:blockUserSection];
    }
    else
    {
        [self.menuSections deleteSectionByReference:_contactNoteSection];
        [self.menuSections deleteSectionByReference:_contactPhotoSection];
        
        if ([TGPresentation brandedIOS6Style] && !isCurrentUser)
        {
            NSUInteger sharedMediaSectionIndex = [self indexForSection:_sharedMediaSection];
            if (sharedMediaSectionIndex != NSNotFound)
                [self.menuSections deleteSection:sharedMediaSectionIndex];

            NSUInteger actionsSectionIndex = [self indexForSection:self.actionsSection];
            if (actionsSectionIndex == NSNotFound)
            {
                NSUInteger phonesSectionIndex = [self indexForSection:self.phonesSection];
                if (phonesSectionIndex != NSNotFound)
                    [self.menuSections insertSection:self.actionsSection atIndex:phonesSectionIndex + 1];
                actionsSectionIndex = [self indexForSection:self.actionsSection];
            }

            if (actionsSectionIndex != NSNotFound)
            {
                for (int i = (int)self.actionsSection.items.count - 1; i >= 0; i--)
                    [self.menuSections deleteItemFromSection:actionsSectionIndex atIndex:0];

                [self.menuSections addItemToSection:actionsSectionIndex item:_brandedNotificationsItem];

                if (!_withoutCompose)
                {
                    TGUserInfoButtonCollectionItem *sendMessageItem = [[TGUserInfoButtonCollectionItem alloc] initWithTitle:TGLocalized(@"UserInfo.SendMessage") action:@selector(sendMessagePressed)];
                    sendMessageItem.iconName = @"chat-left-dots-fill";
                    sendMessageItem.transparent = false;
                    [self.menuSections addItemToSection:actionsSectionIndex item:sendMessageItem];
                }

                _startSecretChatItem.transparent = false;
                [self.menuSections addItemToSection:actionsSectionIndex item:_startSecretChatItem];

                if (_supportsCalls)
                {
                    TGUserInfoButtonCollectionItem *callItem = [[TGUserInfoButtonCollectionItem alloc] initWithTitle:TGLocalized(@"Conversation.Call") action:@selector(callPressed)];
                    callItem.iconName = @"telephone-fill";
                    callItem.deselectAutomatically = true;
                    callItem.transparent = false;
                    [self.menuSections addItemToSection:actionsSectionIndex item:callItem];
                }

                if ([TGCopyProtection isAvailableForUser:_user])
                {
                    _copyProtectionItem.transparent = false;
                    [self.menuSections addItemToSection:actionsSectionIndex item:_copyProtectionItem];
                }

                _sharedMediaItem.transparent = false;
                [self.menuSections addItemToSection:actionsSectionIndex item:_sharedMediaItem];
                if (_groupsInCommonCount != 0)
                {
                    _groupsInCommonItem.transparent = false;
                    [self.menuSections addItemToSection:actionsSectionIndex item:_groupsInCommonItem];
                }
            }

            OGProfileAppearance *profileAppearance = [OGTheme brandedTheme].profileAppearance;
            self.phonesSection.insets = profileAppearance.compactSectionInsets;
            self.usernameSection.insets = profileAppearance.compactSectionInsets;
            self.actionsSection.insets = profileAppearance.actionsSectionInsets;
        }
        else if (!isCurrentUser)
        {
            NSUInteger notificationSettingsIndex = [self indexForSection:_notificationSettingsSection];
            if (notificationSettingsIndex != NSNotFound)
                [self.menuSections deleteSection:notificationSettingsIndex];
        }
        else
        {
            NSUInteger normalNotificationIndex = [_sharedMediaSection indexOfItem:_normalNotificationsItem];
            if (normalNotificationIndex != NSNotFound)
                [_sharedMediaSection deleteItemAtIndex:normalNotificationIndex];
        }

        if (!isCurrentUser && ![TGPresentation brandedIOS6Style])
        {
            NSUInteger normalNotificationIndex = [_sharedMediaSection indexOfItem:_normalNotificationsItem];
            if (modernLayout && normalNotificationIndex != NSNotFound)
                [_sharedMediaSection deleteItemAtIndex:normalNotificationIndex];
            else if (!modernLayout && normalNotificationIndex == NSNotFound)
                [_sharedMediaSection insertItem:_normalNotificationsItem atIndex:MIN((NSUInteger)1, _sharedMediaSection.items.count)];
        }
        
        NSUInteger aboutSectionIndex = [self indexForSection:_aboutSection];
        if (aboutSectionIndex != NSNotFound)
            [self.menuSections deleteSection:aboutSectionIndex];
        
        NSUInteger deleteContactSectionIndex = [self indexForSection:_deleteContactSection];
        if (deleteContactSectionIndex != NSNotFound)
            [self.menuSections deleteSection:deleteContactSectionIndex];
        
        NSUInteger actionsSectionIndex = [self indexForSection:self.actionsSection];
        if (actionsSectionIndex == NSNotFound)
        {
            NSUInteger usernameSectionIndex = [self indexForSection:self.usernameSection];
            if (usernameSectionIndex != NSNotFound)
            {
                NSUInteger usernameSectionIndex = [self indexForSection:self.usernameSection];
                if (usernameSectionIndex != NSNotFound)
                    [self.menuSections insertSection:self.actionsSection atIndex:usernameSectionIndex + 1];
            }
            else
            {
                NSUInteger phonesSectionIndex = [self indexForSection:self.phonesSection];
                if (phonesSectionIndex != NSNotFound)
                    [self.menuSections insertSection:self.actionsSection atIndex:phonesSectionIndex + 1];
            }
            
            actionsSectionIndex = [self indexForSection:self.actionsSection];
        }
        
        NSUInteger sharedMediaSectionIndex = [self indexForSection:_sharedMediaSection];
        if (!([TGPresentation brandedIOS6Style] && !isCurrentUser))
        {
            if (_groupsInCommonCount == 0)
                [_sharedMediaSection deleteItem:_groupsInCommonItem];
            else if ([_sharedMediaSection indexOfItem:_groupsInCommonItem] == NSNotFound)
                [_sharedMediaSection addItem:_groupsInCommonItem];
            if (modernLayout)
                [_sharedMediaSection deleteItem:_sharedMediaItem];
            else if ([_sharedMediaSection indexOfItem:_sharedMediaItem] == NSNotFound)
                [_sharedMediaSection insertItem:_sharedMediaItem atIndex:0];

            if (sharedMediaSectionIndex == NSNotFound)
            {
                if (actionsSectionIndex != NSNotFound)
                    [self.menuSections insertSection:_sharedMediaSection atIndex:actionsSectionIndex + 1];
                sharedMediaSectionIndex = [self indexForSection:_sharedMediaSection];
            }
        }

        NSUInteger blockUserSectionIndex = [self indexForSection:_blockUserSection];
        if (blockUserSectionIndex == NSNotFound && !isCurrentUser)
        {
            NSUInteger insertionIndex = [TGPresentation brandedIOS6Style] ? actionsSectionIndex : sharedMediaSectionIndex;
            if (insertionIndex != NSNotFound)
                [self.menuSections insertSection:_blockUserSection atIndex:insertionIndex + 1];
        }
        
        if (!_withoutActions && !([TGPresentation brandedIOS6Style] && !isCurrentUser))
        {
            if (actionsSectionIndex != NSNotFound)
            {
                for (int i = (int)self.actionsSection.items.count - 1; i >= 0 ; i--)
                {
                    [self.menuSections deleteItemFromSection:actionsSectionIndex atIndex:0];
                }
                
                if (!_withoutCompose && !modernLayout && !telegramActions)
                {
                    TGUserInfoButtonCollectionItem *sendMessageItem = [[TGUserInfoButtonCollectionItem alloc] initWithTitle:TGLocalized(@"UserInfo.SendMessage") action:@selector(sendMessagePressed)];
                    sendMessageItem.iconName = @"chat-left-dots-fill";
                    [self.menuSections addItemToSection:actionsSectionIndex item:sendMessageItem];
                }
                
                if (_phonebookInfo != nil && !modernLayout && !telegramActions)
                {
                    _shareContactItem = [[TGUserInfoButtonCollectionItem alloc] initWithTitle:TGLocalized(@"UserInfo.ShareContact") action:@selector(shareContactPressed)];
                    _shareContactItem.deselectAutomatically = true;
                    
                    [self.menuSections addItemToSection:actionsSectionIndex item:_shareContactItem];
                }
                else if (_phonebookInfo == nil && _user.phoneNumber.length != 0 && !telegramActions)
                {
                    TGUserInfoButtonCollectionItem *addContactItem = [[TGUserInfoButtonCollectionItem alloc] initWithTitle:TGLocalized(@"UserInfo.AddContact") action:@selector(addContactPressed)];
                    addContactItem.deselectAutomatically = true;
                    [self.menuSections addItemToSection:actionsSectionIndex item:addContactItem];
                }
            
                if (_callMessages == nil && (_userLink & TGUserLinkKnown) && !(_userLink & (TGUserLinkForeignHasPhone | TGUserLinkForeignMutual)))
                {
                    TGUserInfoButtonCollectionItem *shareContactInfoItem = [[TGUserInfoButtonCollectionItem alloc] initWithTitle:TGLocalized(@"UserInfo.ShareMyContactInfo") action:@selector(shareMyContactInfoPressed)];
                    shareContactInfoItem.deselectAutomatically = true;
                    [self.menuSections addItemToSection:actionsSectionIndex item:shareContactInfoItem];
                }
                
                if (!isCurrentUser && !telegramActions)
                    [self.menuSections addItemToSection:actionsSectionIndex item:_startSecretChatItem];
                
                if ([TGCopyProtection isAvailableForUser:_user])
                    [self.menuSections addItemToSection:actionsSectionIndex item:_copyProtectionItem];

                if ([TGPresentation brandedIOS6Style] && !isCurrentUser && _supportsCalls)
                {
                    TGUserInfoButtonCollectionItem *callItem = [[TGUserInfoButtonCollectionItem alloc] initWithTitle:TGLocalized(@"Conversation.Call") action:@selector(callPressed)];
                    callItem.iconName = @"telephone-fill";
                    callItem.deselectAutomatically = true;
                    [self.menuSections addItemToSection:actionsSectionIndex item:callItem];
                }
            }
        }
    }
    
    if (![TGPresentation brandedIOS6Style])
    {
        self.actionsSection.insets = (modernLayout || telegramActions) && self.actionsSection.items.count == 0 ? UIEdgeInsetsZero : _defaultActionsSectionInsets;
        if (telegramActions && self.actionsSection.items.count != 0)
        {
            UIEdgeInsets actionsSectionInsets = self.actionsSection.insets;
            actionsSectionInsets.top += 10.0f;
            self.actionsSection.insets = actionsSectionInsets;
        }
        _sharedMediaSection.insets = modernLayout && _sharedMediaSection.items.count == 0 ? UIEdgeInsetsZero : _defaultSharedMediaSectionInsets;
    }

    [self _updateModernActionsSection];
    
    UIEdgeInsets phonesSectionInsets = _defaultPhonesSectionInsets;
    if ([TGPresentation classicTelegramStyle])
    {
        if (self.phonesSection.items.count == 0)
            phonesSectionInsets = UIEdgeInsetsZero;
        self.usernameSection.insets = UIEdgeInsetsMake(0.0f, 0.0f, self.usernameSection.items.count != 0 ? 10.0f : 0.0f, 0.0f);
    }
    else if (_editing)
        phonesSectionInsets.top += [TGPresentation brandedIOS6Style] ? [OGTheme brandedTheme].profileAppearance.editingPhonesTopOffset : 32.0f;
    self.phonesSection.insets = phonesSectionInsets;
    
#if OG_PLUGINS_AVAILABLE
    [_pluginMenuSection updateVisible:!_editing beforeSection:nil];
    [OGPluginProfile refreshRowsForController:self];
#endif
    [self.collectionView reloadData];
}

- (NSString *)profilePhoneLabel:(NSString *)label singleNumber:(bool)singleNumber
{
    if (![self usesModernProfileLayout])
        return label;
    if (singleNumber || label.length == 0)
        return TGLocalized(@"OnegramProfile.LabelPhone");
    return [[[label substringToIndex:1] uppercaseString] stringByAppendingString:[label substringFromIndex:1]];
}

- (bool)usesModernProfileLayout
{
    return !_editing && ![TGPresentation brandedIOS6Style] && TGOnegramModernInterfaceEnabled();
}

- (bool)notificationsMuted
{
    NSNumber *muteUntil = _userNotificationSettings[@"muteUntil"];
    if (muteUntil == nil)
        muteUntil = _defaultNotificationSettings[@"muteUntil"];
    return muteUntil.intValue > OGRemoteClockTime();
}

- (bool)usesTelegramProfileActions
{
    return !_editing && [TGPresentation classicTelegramStyle];
}

- (NSArray *)telegramProfileActions
{
    if (_withoutActions)
        return @[];

    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if (!_withoutCompose)
        [actions addObject:[[TGProfileAction alloc] initWithTitle:TGLocalized(@"UserInfo.SendMessage") icon:TGProfileActionIconMessage action:@selector(sendMessagePressed)]];
    if (_phonebookInfo != nil)
        [actions addObject:[[TGProfileAction alloc] initWithTitle:TGLocalized(@"UserInfo.ShareContact") icon:TGProfileActionIconShare action:@selector(shareContactPressed)]];
    else if (_user.phoneNumber.length != 0)
        [actions addObject:[[TGProfileAction alloc] initWithTitle:TGLocalized(@"UserInfo.AddContact") icon:TGProfileActionIconAddMember action:@selector(addContactPressed)]];
    if (_user.uid != TGTelegraphInstance.clientUserId)
        [actions addObject:[[TGProfileAction alloc] initWithTitle:TGLocalized(@"UserInfo.StartSecretChat") icon:TGProfileActionIconMessage action:@selector(startSecretChatPressed)]];
    return actions;
}

- (NSArray *)modernProfileActions
{
    if ([self usesTelegramProfileActions])
        return [self telegramProfileActions];
    if (![self usesModernProfileLayout] || _withoutActions)
        return @[];

    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if (_user.uid == TGTelegraphInstance.clientUserId)
    {
        [actions addObject:[[TGProfileAction alloc] initWithTitle:TGLocalized(@"OnegramProfile.Action.SetPhoto") icon:TGProfileActionIconCamera action:@selector(setOwnPhotoPressed)]];
        [actions addObject:[[TGProfileAction alloc] initWithTitle:TGLocalized(@"OnegramProfile.Action.Edit") icon:TGProfileActionIconEdit action:@selector(editOwnProfilePressed)]];
        [actions addObject:[[TGProfileAction alloc] initWithTitle:TGLocalized(@"OnegramProfile.Action.Settings") icon:TGProfileActionIconSettings action:@selector(openSettingsPressed)]];
        return actions;
    }
    else
    {
        if (!_withoutCompose)
            [actions addObject:[[TGProfileAction alloc] initWithTitle:TGLocalized(@"OnegramProfile.Action.Message") icon:TGProfileActionIconMessage action:@selector(sendMessagePressed)]];
        if (_supportsCalls)
            [actions addObject:[[TGProfileAction alloc] initWithTitle:TGLocalized(@"OnegramProfile.Action.Call") icon:TGProfileActionIconCall action:@selector(callPressed)]];
        if ([self notificationsMuted])
            [actions addObject:[[TGProfileAction alloc] initWithTitle:TGLocalized(@"OnegramProfile.Action.Unmute") icon:TGProfileActionIconUnmute action:@selector(unmuteNotificationsPressed)]];
        else
            [actions addObject:[[TGProfileAction alloc] initWithTitle:TGLocalized(@"OnegramProfile.Action.Mute") icon:TGProfileActionIconMute action:@selector(notificationsPressed)]];
    }
    if (_user.userName.length != 0)
        [actions addObject:[[TGProfileAction alloc] initWithTitle:TGLocalized(@"OnegramProfile.Action.Share") icon:TGProfileActionIconShare action:@selector(shareUserInfoPressed)]];
    else if (_phonebookInfo != nil)
        [actions addObject:[[TGProfileAction alloc] initWithTitle:TGLocalized(@"OnegramProfile.Action.Share") icon:TGProfileActionIconShare action:@selector(shareContactPressed)]];
    return actions;
}

- (void)_updateModernActionsSection
{
    NSArray *actions = [self modernProfileActions];
    _modernActionsItem.actions = actions;

    NSUInteger sectionIndex = [self indexForSection:_modernActionsSection];
    if (actions.count != 0 && sectionIndex == NSNotFound)
    {
        NSUInteger insertionIndex = 1;
        NSUInteger actionsSectionIndex = [self indexForSection:self.actionsSection];
        if ([self usesTelegramProfileActions] && actionsSectionIndex != NSNotFound)
            insertionIndex = actionsSectionIndex;
        [self.menuSections insertSection:_modernActionsSection atIndex:MIN(insertionIndex, self.menuSections.sections.count)];
    }
    else if (actions.count == 0 && sectionIndex != NSNotFound)
        [self.menuSections deleteSection:sectionIndex];

    [self updatePersonalChannelSection];
    [self updateProfileMediaSections];
}

- (void)updatePersonalChannelSection
{
    TGConversation *channel = [self usesModernProfileLayout] ? _extendedInfo.personalChannel : nil;
    NSUInteger channelSectionIndex = [self indexForSection:_personalChannelSection];
    if (channel == nil)
    {
        if (channelSectionIndex != NSNotFound)
            [self.menuSections deleteSection:channelSectionIndex];
        return;
    }
    _personalChannelItem.channel = channel;
    int32_t subscribersCount = _extendedInfo.personalChannelSubscribersCount;
    [_personalChannelHeaderItem setBadgeText:subscribersCount > 0 ? [effectiveLocalization() getPluralized:@"Conversation.StatusSubscribers" count:subscribersCount] : nil];
    if (channelSectionIndex == NSNotFound)
    {
        NSUInteger anchorIndex = [self indexForSection:_modernActionsSection];
        if (anchorIndex == NSNotFound)
            anchorIndex = 0;
        [self.menuSections insertSection:_personalChannelSection atIndex:MIN(anchorIndex + 1, self.menuSections.sections.count)];
    }
}

- (bool)canEditContactDetails
{
    return _user.kind == TGUserKindGeneric && _uid != TGTelegraphInstance.clientUserId && [TGDatabaseInstance() uidIsRemoteContact:_uid];
}

- (void)setupContactEditingItems
{
    _contactNoteDisposable = [[SMetaDisposable alloc] init];
    _contactNoteItem = [[TGUserInfoEditingAboutCollectionItem alloc] init];
    _contactNoteItem.maxLength = [TGProfileSignals contactNoteLengthLimit];
    _contactNoteItem.placeholder = TGLocalized(@"AddContact.NotePlaceholder");
    _contactNoteItem.showRemainingCount = true;
    __weak TGTelegraphUserInfoController *weakSelf = self;
    _contactNoteItem.heightChanged = ^
    {
        __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf.collectionLayout invalidateLayout];
        [strongSelf.collectionView layoutSubviews];
    };
    _contactNoteSection = [[TGCollectionMenuSection alloc] initWithItems:@[_contactNoteItem]];
    
    _suggestPhotoItem = [self contactPhotoItemWithAction:@selector(suggestPhotoPressed)];
    _setPhotoItem = [self contactPhotoItemWithAction:@selector(setContactPhotoPressed)];
    _resetPhotoItem = [self contactPhotoItemWithAction:@selector(resetContactPhotoPressed)];
    _resetPhotoItem.title = TGLocalized(@"UserInfo.ResetCustomPhoto");
    _contactPhotoSection = [[TGCollectionMenuSection alloc] initWithItems:@[_suggestPhotoItem, _setPhotoItem]];
}

- (TGUserInfoButtonCollectionItem *)contactPhotoItemWithAction:(SEL)action
{
    TGUserInfoButtonCollectionItem *item = [[TGUserInfoButtonCollectionItem alloc] initWithTitle:@"" action:action];
    item.editing = true;
    item.deselectAutomatically = true;
    return item;
}

- (void)updateContactPhotoItems
{
    NSString *name = _user.displayFirstName ?: @"";
    _suggestPhotoItem.title = [[NSString alloc] initWithFormat:TGLocalized(@"UserInfo.SuggestPhoto"), name];
    _setPhotoItem.title = [[NSString alloc] initWithFormat:TGLocalized(_hasPersonalPhoto ? @"UserInfo.ChangeCustomPhoto" : @"UserInfo.SetCustomPhoto"), name];
    [_contactPhotoSection replaceItems:_hasPersonalPhoto ? @[_suggestPhotoItem, _setPhotoItem, _resetPhotoItem] : @[_suggestPhotoItem, _setPhotoItem]];
}

- (void)applyContactNote:(NSString *)note hasPersonalPhoto:(bool)hasPersonalPhoto
{
    _contactNote = note;
    _hasPersonalPhoto = hasPersonalPhoto;
    if (!_editing)
    {
        [self _updatePhonesAndActions];
        return;
    }
    [self updateContactPhotoItems];
    if ([self indexForSection:_contactPhotoSection] != NSNotFound)
        [self.collectionView reloadData];
}

- (void)saveContactNote
{
    if ([self indexForSection:_contactNoteSection] == NSNotFound)
        return;
    NSString *note = [_contactNoteItem.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    if ([note isEqualToString:_contactNote ?: @""])
        return;
    _contactNote = note;
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.2];
    [_contactNoteDisposable setDisposable:[[[[TGProfileSignals updateNote:note forUserId:_uid] deliverOn:[SQueue mainQueue]] onDispose:^
    {
        [progressWindow dismiss:true];
    }] startWithNext:nil error:^(__unused id error)
    {
        [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Login.UnknownError") message:nil cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

- (void)presentContactPhotoMenuForSuggestion:(bool)suggestion fromItem:(TGUserInfoButtonCollectionItem *)item
{
    _contactPhotoMenu = [[TGContactPhotoMenu alloc] initWithParentController:self user:_user];
    __weak TGTelegraphUserInfoController *weakSelf = self;
    [_contactPhotoMenu presentForSuggestion:suggestion sourceRect:^CGRect
    {
        __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
        UIView *itemView = item.view;
        return itemView == nil ? CGRectZero : [itemView convertRect:itemView.bounds toView:strongSelf.view];
    }];
}

- (void)suggestPhotoPressed
{
    [self presentContactPhotoMenuForSuggestion:true fromItem:_suggestPhotoItem];
}

- (void)setContactPhotoPressed
{
    [self presentContactPhotoMenuForSuggestion:false fromItem:_setPhotoItem];
}

- (void)resetContactPhotoPressed
{
    _contactPhotoMenu = [[TGContactPhotoMenu alloc] initWithParentController:self user:_user];
    [_contactPhotoMenu presentResetConfirmation];
}

- (NSArray *)businessInfoItems
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    TGBusinessWorkHours *workHours = _businessInfo.workHours;
    if (workHours == nil)
        _businessHoursItem = nil;
    else
    {
        if (![_businessHoursItem.workHours isEqual:workHours])
        {
            _businessHoursItem = [[TGUserInfoBusinessHoursCollectionItem alloc] initWithWorkHours:workHours];
            __weak TGTelegraphUserInfoController *weakSelf = self;
            _businessHoursItem.layoutChanged = ^
            {
                __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
                if (strongSelf == nil)
                    return;
                [strongSelf.collectionLayout invalidateLayout];
                [strongSelf.collectionView layoutSubviews];
            };
        }
        [items addObject:_businessHoursItem];
    }
    if (_businessInfo.location != nil)
    {
        TGUserInfoBusinessLocationCollectionItem *locationItem = [[TGUserInfoBusinessLocationCollectionItem alloc] init];
        locationItem.location = _businessInfo.location;
        locationItem.action = @selector(businessLocationPressed);
        [items addObject:locationItem];
    }
    return items;
}

- (void)businessLocationPressed
{
    [TGBusinessLocationViewer presentLocation:_businessInfo.location user:_user fromController:self presentation:self.presentation];
}

- (void)requestExtendedInfoIfNeeded
{
    if (_extendedInfoDisposable != nil || _uid == 0)
        return;
    _extendedInfoDisposable = [[SMetaDisposable alloc] init];
    __weak TGTelegraphUserInfoController *weakSelf = self;
    [_extendedInfoDisposable setDisposable:[[[TGUserExtendedInfo extendedInfoForUserId:_uid] deliverOn:[SQueue mainQueue]] startWithNext:^(TGUserExtendedInfo *info)
    {
        __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf applyExtendedInfo:info];
    } error:^(__unused id error)
    {
        __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
        if (strongSelf != nil)
            strongSelf->_extendedInfoDisposable = nil;
    } completed:nil]];
}

- (void)applyExtendedInfo:(TGUserExtendedInfo *)info
{
    TGWalletCard *previousWalletCard = _extendedInfo.walletCard;
    _extendedInfo = info;
    if (info.walletCard != nil && info.walletCard != previousWalletCard)
        [TGWalletCardView prepareForStickers:info.walletCard.stickers backgroundGift:info.walletCard.backgroundGift];
    self.userInfoItem.modernHeaderColor = [self usesModernProfileLayout] ? TGUserProfileColor(info.profileColor) : nil;
    self.userInfoItem.starsRatingLevel = info.hasStarsRating ? @(info.starsRatingLevel) : nil;
    NSNumber *walletBalance = info.walletCard != nil ? @(info.walletCard.balance) : nil;
    bool walletVisibilityChanged = (walletBalance == nil) != (self.userInfoItem.walletBalance == nil);
    self.userInfoItem.walletBalance = walletBalance;
    [self _updatePhonesAndActions];
    if (walletVisibilityChanged)
    {
        [self.collectionLayout invalidateLayout];
        [self.collectionView layoutSubviews];
    }
}

- (void)presentWalletFromView:(UIView *)sourceView
{
    TGWalletCard *walletCard = _extendedInfo.walletCard;
    if (walletCard == nil || _user == nil)
        return;
    [self.view endEditing:true];
    [TGPeerWalletController presentWithUser:_user walletCard:walletCard isSelf:[self isOwnProfile] sourceView:sourceView parentController:self];
}

- (void)presentStarsRatingInfo
{
    if (_extendedInfo == nil || !_extendedInfo.hasStarsRating)
        return;
    
    [self.view endEditing:true];
    
    TGMenuSheetController *controller = [[TGMenuSheetController alloc] initWithContext:[TGLegacyComponentsContext shared] dark:false];
    controller.dismissesByOutsideTap = true;
    controller.hasSwipeGesture = true;
    controller.narrowInLandscape = true;
    
    __weak TGMenuSheetController *weakController = controller;
    TGMenuSheetTitleItemView *titleItem = [[TGMenuSheetTitleItemView alloc] initWithTitle:TGLocalized(@"OnegramRating.Title") subtitle:nil];
    TGUserInfoStarsRatingItemView *ratingItem = [[TGUserInfoStarsRatingItemView alloc] initWithInfo:_extendedInfo];
    TGMenuSheetButtonItemView *closeItem = [[TGMenuSheetButtonItemView alloc] initWithTitle:TGLocalized(@"Common.Close") type:TGMenuSheetButtonTypeCancel action:^
    {
        __strong TGMenuSheetController *strongController = weakController;
        if (strongController != nil)
            [strongController dismissAnimated:true];
    }];
    [controller setItemViews:@[titleItem, ratingItem, closeItem]];
    
    __weak TGTelegraphUserInfoController *weakSelf = self;
    controller.sourceRect = ^CGRect
    {
        __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return CGRectZero;
        UIView *headerView = strongSelf.userInfoItem.view;
        if (headerView == nil)
            return CGRectZero;
        return [headerView convertRect:headerView.bounds toView:strongSelf.view];
    };
    [controller presentInViewController:self sourceView:self.view animated:true];
}

- (void)openPersonalChannel:(TGConversation *)channel
{
    if (channel == nil)
        return;
    [[TGInterfaceManager instance] navigateToConversationWithId:channel.conversationId conversation:channel performActions:nil atMessage:nil clearStack:false openKeyboard:false canOpenKeyboardWhileInTransition:false navigationController:(TGNavigationController *)self.navigationController selectChat:false animated:true];
}

- (void)setOwnPhotoPressed
{
    TGEditProfileController *controller = [[TGEditProfileController alloc] init];
    controller.presentsPhotoPickerOnAppear = true;
    [self.navigationController pushViewController:controller animated:true];
}

- (void)openSettingsPressed
{
    if (_settingsRequested != nil)
    {
        _settingsRequested();
        return;
    }
    TGMainTabsController *mainTabsController = TGAppDelegateInstance.rootController.mainTabsController;
    if (self.navigationController.topViewController != mainTabsController)
        [self.navigationController popToViewController:mainTabsController animated:false];
    [mainTabsController setSelectedIndex:TGMainTabsSettingsLogicalIndex];
}

- (void)ownProfileMorePressed
{
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramProfile.ChangeColor") action:@"color"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramProfile.ChangeName") action:@"name"]];
    if (_user.userName.length != 0)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramProfile.CopyLink") action:@"link"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(TGTelegraphUserInfoController *controller, NSString *action)
    {
        if ([action isEqualToString:@"color"])
            [controller changeProfileColorPressed];
        else if ([action isEqualToString:@"name"])
            [controller editOwnProfilePressed];
        else if ([action isEqualToString:@"link"])
            [controller copyOwnLinkPressed];
    } target:self] showInView:self.view];
}

- (void)changeProfileColorPressed
{
    TGProfileColorController *controller = [[TGProfileColorController alloc] initWithProfileColor:_extendedInfo == nil ? -1 : _extendedInfo.profileColor nameColor:_extendedInfo == nil ? -1 : _extendedInfo.nameColor];
    __weak TGTelegraphUserInfoController *weakSelf = self;
    controller.colorsChanged = ^(int32_t profileColor, __unused int32_t nameColor)
    {
        __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf.userInfoItem.modernHeaderColor = TGUserProfileColor(profileColor);
        [strongSelf->_extendedInfoDisposable dispose];
        strongSelf->_extendedInfoDisposable = nil;
        [strongSelf requestExtendedInfoIfNeeded];
    };
    [self.navigationController pushViewController:controller animated:true];
}

- (void)copyOwnLinkPressed
{
    if (_user.userName.length == 0)
        return;
    [[UIPasteboard generalPasteboard] setString:[[NSString alloc] initWithFormat:@"https://t.me/%@", _user.userName]];
    [[[TGProgressWindow alloc] init] dismissWithSuccess];
}

- (void)onegramSettingsChanged:(NSNotification *)notification
{
    NSString *changedKey = notification.userInfo[TGOnegramSettingsChangedKey];
    if (![changedKey isEqual:TGOnegramSettingGeneralHidePhone] && ![changedKey isEqual:TGOnegramSettingGeneralStreamerMode] && ![changedKey isEqual:TGOnegramSettingGeneralStreamerAuto])
        return;
    if ([changedKey isEqual:TGOnegramSettingGeneralHidePhone] && _uid != TGTelegraphInstance.clientUserId)
        return;
    NSString *formattedPhone = _user.phoneNumber.length == 0 ? nil : [TGPhoneUtils formatPhone:_user.phoneNumber forceInternational:true];
    if (![TGPresentation classicTelegramStyle])
        self.userInfoItem.phoneNumber = _uid == TGTelegraphInstance.clientUserId ? TGOnegramOwnPhoneDisplay(formattedPhone) : TGOnegramPhoneDisplay(formattedPhone);
    [self _updatePhonesAndActions];
}

- (bool)isOwnProfile
{
    return _uid == TGTelegraphInstance.clientUserId;
}

- (bool)canReceiveGifts
{
    return ![self isOwnProfile] && _user.kind != TGUserKindBot && _user.kind != TGUserKindSmartBot && _uid != 777000;
}

- (void)setupProfileMediaItems
{
    _profileMedia = [[TGProfileMediaSections alloc] initWithPeerId:_uid parentController:self];
    __weak TGTelegraphUserInfoController *weakSelf = self;
    _profileMedia.heightChanged = ^
    {
        __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf.collectionLayout invalidateLayout];
        [strongSelf.collectionView layoutSubviews];
    };
    _profileMedia.mediaPressed = ^
    {
        __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
        [strongSelf sharedMediaPressed];
    };

    _personalChannelItem = [[TGProfileChannelCollectionItem alloc] init];
    _personalChannelItem.pressed = ^(TGConversation *channel)
    {
        __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
        [strongSelf openPersonalChannel:channel];
    };
    _personalChannelHeaderItem = [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"OnegramProfile.Channel")];
    _personalChannelSection = [[TGCollectionMenuSection alloc] initWithItems:@[
        _personalChannelHeaderItem,
        _personalChannelItem
    ]];
    _personalChannelSection.insets = UIEdgeInsetsMake(22.0f, 0.0f, 0.0f, 0.0f);

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onegramSettingsChanged:) name:TGOnegramSettingsDidChangeNotification object:nil];
    _profileMedia.contentChanged = ^
    {
        __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
        if (strongSelf != nil && [strongSelf updateProfileMediaSections])
            [strongSelf.collectionView reloadData];
    };
    _profileMedia.storyRingChanged = ^(TGStoryRingState state)
    {
        __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
        if (strongSelf != nil)
            strongSelf.userInfoItem.storyRingState = [strongSelf usesModernProfileLayout] ? state : TGStoryRingStateNone;
    };
    _profileMedia.pinnedGiftsChanged = ^(NSArray *pinnedGifts)
    {
        __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
        if (strongSelf != nil && [strongSelf usesModernProfileLayout])
            strongSelf.userInfoItem.pinnedGifts = pinnedGifts;
    };
}

- (bool)updateProfileMediaSections
{
    if ([self usesModernProfileLayout])
        [self requestExtendedInfoIfNeeded];
    _profileMedia.canPostStories = [self isOwnProfile];
    _profileMedia.canReceiveGifts = [self canReceiveGifts];
    _profileMedia.showsMediaTab = ![self isOwnProfile];
    _profileMedia.canManageGifts = [self isOwnProfile];
    _profileMedia.loadsActiveStories = _user.kind != TGUserKindBot && _user.kind != TGUserKindSmartBot;

    NSUInteger anchorIndex = NSNotFound;
    TGCollectionMenuSection *anchorCandidates[] = {_sharedMediaSection, self.actionsSection, self.usernameSection, self.phonesSection, _modernActionsSection};
    for (size_t i = 0; i < sizeof(anchorCandidates) / sizeof(anchorCandidates[0]); i++)
    {
        if (anchorCandidates[i] == nil)
            continue;
        anchorIndex = [self indexForSection:anchorCandidates[i]];
        if (anchorIndex != NSNotFound)
            break;
    }
    if (anchorIndex == NSNotFound)
        anchorIndex = 0;
    bool enabled = [self usesModernProfileLayout] && !_withoutActions;
#if OG_PLUGINS_AVAILABLE
    enabled = enabled && ![OGPluginProfile isSectionHidden:@"shared_media" forController:self];
#endif
    bool changed = [_profileMedia updateSectionsEnabled:enabled afterSectionIndex:anchorIndex];
    self.userInfoItem.storyRingState = [self usesModernProfileLayout] ? [_profileMedia storyRingState] : TGStoryRingStateNone;
    self.userInfoItem.pinnedGifts = enabled ? _profileMedia.pinnedGifts : nil;
    return changed;
}

- (void)postStoryPressed
{
    [_profileMedia postStory];
}

- (void)setOwnProfileTab:(bool)ownProfileTab
{
    _ownProfileTab = ownProfileTab;
    if (ownProfileTab)
    {
        [self setTitleText:TGLocalized(@"OnegramProfile.TabTitle")];
        UIImage *moreImage = TGProfileActionGlyphImage(TGProfileActionIconMore, (self.presentation ?: TGPresentation.current).navigationBarPallete.tintColor);
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithImage:moreImage style:UIBarButtonItemStylePlain target:self action:@selector(ownProfileMorePressed)] animated:false];
    }
    else
    {
        [self setTitleText:TGLocalized(@"UserInfo.Title")];
        [self setRightBarButtonItem:[TGPresentation navigationBarButtonItemWithTitle:TGLocalized(@"Common.Edit") style:UIBarButtonItemStylePlain target:self action:@selector(editPressed)] animated:false];
    }
}

- (void)editOwnProfilePressed
{
    [self.navigationController pushViewController:[[TGEditProfileController alloc] init] animated:true];
}

- (void)unmuteNotificationsPressed
{
    [self _commitEnableNotifications:@true orMuteFor:0];
}

- (CGRect)shareSourceRectForSelector:(SEL)selector
{
    UIView *sourceView = [_modernActionsItem sourceViewForActionWithSelector:selector];
    if (sourceView == nil)
        sourceView = _shareContactItem.view;
    if (sourceView == nil)
        return CGRectZero;
    return [sourceView convertRect:sourceView.bounds toView:self.view];
}

- (void)_updateNotificationSettings:(bool)__unused animated
{
    [_muteExpirationTimer invalidate];
    _muteExpirationTimer = nil;
    
    NSString *variant = TGLocalized(@"UserInfo.NotificationsEnabled");
    NSNumber *muteUntil = _userNotificationSettings[@"muteUntil"];
    
    bool usesDefault = false;
    if (muteUntil == nil) {
        muteUntil = _defaultNotificationSettings[@"muteUntil"];
        usesDefault = true;
    }
    
    if (muteUntil.intValue <= OGRemoteClockTime())
    {
        variant = usesDefault ? TGLocalized(@"UserInfo.NotificationsDefaultEnabled") : TGLocalized(@"UserInfo.NotificationsEnabled");
    }
    else
    {
        int muteExpiration = muteUntil.intValue - (int)OGRemoteClockTime();
        if (muteExpiration >= 7 * 24 * 60 * 60)
            variant = usesDefault ? TGLocalized(@"UserInfo.NotificationsDefaultDisabled"): TGLocalized(@"UserInfo.NotificationsDisabled");
        else
        {
            variant = [TGStringUtils stringForRemainingMuteInterval:muteExpiration];
            
            _muteExpirationTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(updateMuteExpiration) interval:2.0 repeat:true];
        }
    }
    
    [_notificationsItem setVariant:variant];
    [_normalNotificationsItem setVariant:variant];
    _normalNotificationsItem.iconName = muteUntil.intValue <= OGRemoteClockTime() ? @"bell-fill" : @"bell-slash-fill";
    [_brandedNotificationsItem setIsOn:muteUntil.intValue <= OGRemoteClockTime() animated:false];
    _modernActionsItem.actions = [self modernProfileActions];

    bool isDefault = false;
    NSNumber *privateSoundId = _userNotificationSettings[@"soundId"];
    if (privateSoundId == nil) {
        privateSoundId = _defaultNotificationSettings[@"soundId"];
        isDefault = true;
    }
    
    NSString *soundName = [TGAlertSoundController soundNameFromId:privateSoundId.intValue];
    _soundItem.variant = isDefault ? [NSString stringWithFormat:TGLocalized(@"UserInfo.NotificationsDefaultSound"), soundName] : soundName;
}

- (void)updateMuteExpiration
{
    NSString *variant = TGLocalized(@"UserInfo.NotificationsEnabled");
    NSNumber *muteUntil = _userNotificationSettings[@"muteUntil"];
    if (muteUntil == nil)
        muteUntil = _defaultNotificationSettings[@"muteUntil"];
    
    if (muteUntil.intValue <= OGRemoteClockTime())
    {
        variant = TGLocalized(@"UserInfo.NotificationsEnabled");
    }
    else
    {
        int muteExpiration = muteUntil.intValue - (int)OGRemoteClockTime();
        variant = [TGStringUtils stringForRemainingMuteInterval:muteExpiration];
    }
    
    if (!TGStringCompare(_normalNotificationsItem.variant, variant))
    {
        [_notificationsItem setVariant:variant];
        [_normalNotificationsItem setVariant:variant];
        _normalNotificationsItem.iconName = muteUntil.intValue <= OGRemoteClockTime() ? @"bell-fill" : @"bell-slash-fill";
        _modernActionsItem.actions = [self modernProfileActions];
    }
}

- (void)_updateSharedMediaCount
{
    _sharedMediaItem.variant = @"";
}

- (void)_updateUserBlocked
{
    if (_isUserBlocked)
        _blockUserItem.title = TGLocalized(@"Conversation.UnblockUser");
    else
        _blockUserItem.title = TGLocalized(@"Conversation.BlockUser");
}

#pragma mark -

- (void)editPressed
{
    if (!_editing)
    {
        _editing = true;

        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)] animated:true];
        [self setRightBarButtonItem:[TGPresentation navigationBarButtonItemWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)] animated:true];
        
        [self animateCollectionCrossfade];
        
        [self enterEditingMode:false];
        [self _updateCalls];
        [self _updatePhonesAndActions];
        if (_phonebookInfo != nil)
            [self.userInfoItem setEditing:true animated:false];
        
        [self tooltipTimerTick];
    }
}


static UIView *_findBackArrow(UIView *view)
{
    Class backArrowClass = NSClassFromString(TGEncodeText(@"`VJObwjhbujpoCbsCbdlJoejdbupsWjfx", -1));
    
    if ([view isKindOfClass:backArrowClass])
        return view;
    
    for (UIView *subview in view.subviews)
    {
        UIView *result = _findBackArrow(subview);
        if (result != nil)
            return result;
    }
    
    return nil;
}

- (void)cancelPressed
{
    _editing = false;
    
    [self setLeftBarButtonItem:nil animated:true];
    [self setRightBarButtonItem:[TGPresentation navigationBarButtonItemWithTitle:TGLocalized(@"Common.Edit") style:UIBarButtonItemStylePlain target:self action:@selector(editPressed)] animated:true];
    
    if (iosMajorVersion() >= 7)
    {
        UIView *backArrow = _findBackArrow(self.navigationController.navigationBar);
        backArrow.alpha = 0.0f;
        [UIView animateWithDuration:0.3 delay:0.17 options:0 animations:^
        {
            backArrow.alpha = 1.0f;
        } completion:nil];
    }
    
    [self animateCollectionCrossfade];
    
    [self leaveEditingMode:false];
    [self _updateCalls];
    [self _updatePhonesAndActions];
    [self.userInfoItem setEditing:false animated:false];
    
    if (iosMajorVersion() >= 7)
    {
        UIView *backArrow = _findBackArrow(self.navigationController.navigationBar);
        backArrow.alpha = 0.0f;
        [UIView animateWithDuration:0.2 delay:0.17 options:0 animations:^
        {
            backArrow.alpha = 1.0f;
        } completion:nil];
    }
}

- (void)donePressed
{
    if (_editing)
    {
        [self.view endEditing:true];
        [self saveContactNote];
        
        bool isContact = _phonebookInfo != nil;
        
        if (isContact)
        {
            _phonebookInfo = [_phonebookInfo copy];
            
            if (!TGStringCompare(self.userInfoItem.editingFirstName, _user.firstName) || !(TGStringCompare(self.userInfoItem.editingLastName, _user.lastName)))
            {
                _user = [_user copy];
                _user.phonebookFirstName = self.userInfoItem.editingFirstName;
                _user.phonebookLastName = self.userInfoItem.editingLastName;
                
                [self.userInfoItem setUser:_user animated:false];
                
                [self changeContactFirstName:self.userInfoItem.editingFirstName lastName:self.userInfoItem.editingLastName];
            }
            
            if (_uid == TGTelegraphInstance.clientUserId)
            {
                NSString *text = [_editAboutItem.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                if (![text isEqualToString:_about])
                {
                    _about = text;
                    
                    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
                    [progressWindow showWithDelay:0.2];
                    
                    [_updateAboutDisposable setDisposable:[[[[TGAccountSignals updateAbout:text] deliverOn:[SQueue mainQueue]] onDispose:^{
                        [progressWindow dismiss:true];
                    }] startWithNext:nil error:^(__unused id error) {
                        [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Login.UnknownError") message:nil cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
                    } completed:nil]];
                }
            }
            
            if ([self havePhoneChanges])
            {
                NSString *cleanMainPhone = nil;
                if (_user.phoneNumber.length != 0)
                    cleanMainPhone = [TGPhoneUtils cleanInternationalPhone:_user.phoneNumber forceInternational:false];
                
                bool removedMainPhone = cleanMainPhone == nil ? false : true;
                
                NSMutableArray *newPhoneNumbers = [[NSMutableArray alloc] init];
                for (id item in self.phonesSection.items)
                {
                    if ([item isKindOfClass:[TGUserInfoEditingPhoneCollectionItem class]])
                    {
                        TGUserInfoEditingPhoneCollectionItem *phoneItem = item;
                        if (phoneItem.phone.length != 0)
                        {
                            if (cleanMainPhone != nil && [[TGPhoneUtils cleanInternationalPhone:phoneItem.phone forceInternational:false] isEqualToString:cleanMainPhone])
                                removedMainPhone = false;
                            [newPhoneNumbers addObject:[[TGPhoneNumber alloc] initWithLabel:phoneItem.label number:phoneItem.phone]];
                        }
                    }
                }
                
                _phonebookInfo.phoneNumbers = newPhoneNumbers;
                
                [self changePhoneNumbers:newPhoneNumbers removedMainPhone:removedMainPhone];
                
                if (removedMainPhone)
                {
                    self.view.userInteractionEnabled = false;
                    return;
                }
            }
        }
        
        _editing = false;
        
        [self setLeftBarButtonItem:nil animated:true];
        [self setRightBarButtonItem:[TGPresentation navigationBarButtonItemWithTitle:TGLocalized(@"Common.Edit") style:UIBarButtonItemStylePlain target:self action:@selector(editPressed)] animated:true];
        
        if (iosMajorVersion() >= 7)
        {
            UIView *backArrow = _findBackArrow(self.navigationController.navigationBar);
            backArrow.alpha = 0.0f;
            [UIView animateWithDuration:0.3 delay:0.17 options:0 animations:^
            {
                backArrow.alpha = 1.0f;
            } completion:nil];
        }
        
        if (isContact)
            [self.userInfoItem setEditing:false animated:false];
        
        [self animateCollectionCrossfade];

        [self leaveEditingMode:false];
        [self _updateCalls];
        [self _updatePhonesAndActions];
    }
}

- (bool)havePhoneChanges
{
    NSMutableArray *currentPhones = [[NSMutableArray alloc] init];
    for (id item in self.phonesSection.items)
    {
        if ([item isKindOfClass:[TGUserInfoEditingPhoneCollectionItem class]])
        {
            TGUserInfoEditingPhoneCollectionItem *phoneItem = item;
            [currentPhones addObject:[[TGPhoneNumber alloc] initWithLabel:phoneItem.label number:phoneItem.phone]];
        }
    }
    
    if (currentPhones.count != _phonebookInfo.phoneNumbers.count)
        return true;
    
    for (int i = 0; i < (int)currentPhones.count; i++)
    {
        TGPhoneNumber *phoneNumber1 = currentPhones[i];
        TGPhoneNumber *phoneNumber2 = _phonebookInfo.phoneNumbers[i];
        
        if (![phoneNumber1 isEqualToPhoneNumber:phoneNumber2])
            return true;
    }
    
    return false;
}

- (void)phonePressed:(id)item
{
    for (TGUserInfoPhoneCollectionItem *phoneItem in self.phonesSection.items)
    {
        if (item == phoneItem)
        {
            NSString *phone = [TGPhoneUtils formatPhoneUrl:phoneItem.phone];
            NSURL *url = [NSURL URLWithString:phone];
            if (url == nil) {
                phone = [TGPhoneUtils cleanInternationalPhone:phone forceInternational:[phone hasPrefix:@"+"]];
                url = [NSURL URLWithString:phone];
            }
        
            
            TGMenuSheetController *controller = [[TGMenuSheetController alloc] initWithContext:[TGLegacyComponentsContext shared] dark:false];
            controller.dismissesByOutsideTap = true;
            controller.hasSwipeGesture = true;
            
            __weak TGMenuSheetController *weakController = controller;
            __weak TGTelegraphUserInfoController *weakSelf = self;
            TGMenuSheetButtonItemView *cancelItem = [[TGMenuSheetButtonItemView alloc] initWithTitle:TGLocalized(@"Common.Cancel") type:TGMenuSheetButtonTypeCancel action:^
            {
                __strong TGMenuSheetController *strongController = weakController;
                if (strongController != nil)
                    [strongController dismissAnimated:true];
            }];
            
            TGMenuSheetTitleItemView *titleItem = [[TGMenuSheetTitleItemView alloc] initWithTitle:nil subtitle:[TGPhoneUtils formatPhone:phoneItem.phone forceInternational:false]];
        
            if (_supportsCalls)
            {
                TGMenuSheetButtonItemView *telegramItem = [[TGMenuSheetButtonItemView alloc] initWithTitle:TGLocalized(@"UserInfo.TelegramCall") type:TGMenuSheetButtonTypeDefault action:^
                {
                    __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
                    if (strongSelf != nil)
                        [strongSelf callPressed];
                    
                    __strong TGMenuSheetController *strongController = weakController;
                    if (strongController != nil)
                        [strongController dismissAnimated:true];
                }];
                
                TGMenuSheetButtonItemView *phoneItem = [[TGMenuSheetButtonItemView alloc] initWithTitle:TGLocalized(@"UserInfo.PhoneCall") type:TGMenuSheetButtonTypeDefault action:^
                {
                    [TGAppDelegateInstance performPhoneCall:[NSURL URLWithString:[[NSString alloc] initWithFormat:@"tel:%@", phone]]];
                    __strong TGMenuSheetController *strongController = weakController;
                    if (strongController != nil)
                        [strongController dismissAnimated:true];
                }];
                
                [controller setItemViews:@[ titleItem, telegramItem, phoneItem, cancelItem ]];
            }
            else
            {
                TGMenuSheetButtonItemView *phoneItem = [[TGMenuSheetButtonItemView alloc] initWithTitle:TGLocalized(@"Conversation.Call") type:TGMenuSheetButtonTypeDefault action:^
                {
                    [TGAppDelegateInstance performPhoneCall:[NSURL URLWithString:[[NSString alloc] initWithFormat:@"tel:%@", phone]]];
                    __strong TGMenuSheetController *strongController = weakController;
                    if (strongController != nil)
                        [strongController dismissAnimated:true];
                }];
            
                [controller setItemViews:@[ titleItem, phoneItem, cancelItem ]];
            }
            
            controller.sourceRect = ^CGRect
            {
                __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
                if (strongSelf == nil)
                    return CGRectZero;
                
                return [strongSelf sourceRectForPhoneItem:item];
            };
            [controller presentInViewController:self sourceView:self.view animated:true];
            
            break;
        }
    }
}

- (CGRect)sourceRectForPhoneItem:(TGUserInfoPhoneCollectionItem *)phoneItem
{
    for (TGUserInfoPhoneCollectionItem *item in self.phonesSection.items)
    {
        if (item == phoneItem)
        {
            if (item.view != nil)
                return [item.view convertRect:item.view.bounds toView:self.view];
                
            return CGRectZero;
        }
    }
    
    return CGRectZero;
}

- (void)copyProtectionPressed
{
    __weak TGTelegraphUserInfoController *weakSelf = self;
    [TGCopyProtection presentToggleForUser:_user completion:^
    {
        __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
        [strongSelf sendMessagePressed];
    }];
}

- (void)sendMessagePressed
{
    [[TGInterfaceManager instance] navigateToConversationWithId:_uid conversation:nil];
}

- (void)setupCallTooltip
{
    bool displayed = [[[NSUserDefaults standardUserDefaults] objectForKey:@"TG_displayedProfileCallTooltip_v0"] boolValue];
    if (displayed)
        return;
    
    if (_tooltipContainerView != nil || [self usesModernProfileLayout])
        return;
    
    _tooltipTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(tooltipTimerTick) interval:3.5 repeat:false];
    
    _tooltipContainerView = [[TGMenuContainerView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, self.view.frame.size.width, self.view.frame.size.height)];
    _tooltipContainerView.menuView.forceArrowOnTop = true;
    [self.view addSubview:_tooltipContainerView];
    
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    [actions addObject:[[NSDictionary alloc] initWithObjectsAndKeys:TGLocalized(@"UserInfo.TapToCall"), @"title", nil]];
    
    [_tooltipContainerView.menuView setButtonsAndActions:actions watcherHandle:self.actionHandle];
    [_tooltipContainerView.menuView sizeToFit];
    _tooltipContainerView.menuView.buttonHighlightDisabled = true;
    
    CGRect frame = [self.view convertRect:self.userInfoItem.boundView.bounds fromView:self.userInfoItem.boundView];
    frame.origin.x = self.view.frame.size.width - 57.0f;
    frame.origin.y += 130.0f;
    frame.size.width = 44.0f;
    frame.size.height = 44.0f;
    [_tooltipContainerView showMenuFromRect:frame animated:false];
    
    [[NSUserDefaults standardUserDefaults] setObject:@true forKey:@"TG_displayedProfileCallTooltip_v0"];
}

- (void)tooltipTimerTick
{
    [_tooltipTimer invalidate];
    _tooltipTimer = nil;
    
    [_tooltipContainerView hideMenu];
}

- (void)callPressed
{
    if (_callsPrivate)
    {
        [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Call.ConnectionErrorTitle") message:[NSString stringWithFormat:TGLocalized(@"Call.PrivacyErrorMessage"), _user.displayFirstName] cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    }
    else
    {
        [[TGInterfaceManager instance] presentCallOptionsForPeerId:_uid inView:self.view];
    }
}

- (void)notificationsPressed
{
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    
    bool defaultEnabled = [_defaultNotificationSettings[@"muteUntil"] intValue] <= OGRemoteClockTime();
    NSString *defaultTitle = defaultEnabled ? TGLocalized(@"UserInfo.NotificationsDefaultEnabled") : TGLocalized(@"UserInfo.NotificationsDefaultDisabled");
    
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:defaultTitle action:@"default"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"UserInfo.NotificationsEnable") action:@"enable"]];
    
    NSArray *muteIntervals = @[
        @(1 * 60 * 60),
        @(8 * 60 * 60),
        @(2 * 24 * 60 * 60),
    ];
    
    for (NSNumber *nMuteInterval in muteIntervals)
    {
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:[TGStringUtils stringForMuteInterval:[nMuteInterval intValue]] action:[[NSString alloc] initWithFormat:@"%@", nMuteInterval]]];
    }
    
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"UserInfo.NotificationsDisable") action:@"disable"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(TGTelegraphUserInfoController *controller, NSString *action)
    {
        if ([action isEqualToString:@"enable"])
            [controller _commitEnableNotifications:@true orMuteFor:0];
        else if ([action isEqualToString:@"default"])
            [controller _commitEnableNotifications:nil orMuteFor:0];
        else if ([action isEqualToString:@"disable"])
            [controller _commitEnableNotifications:@false orMuteFor:0];
        else if (![action isEqualToString:@"cancel"])
            [controller _commitEnableNotifications:@false orMuteFor:[action intValue]];
    } target:self] showInView:self.view];
}

- (void)_commitEnableNotifications:(NSNumber *)enable orMuteFor:(int)muteFor
{
    NSNumber *muteUntil = nil;
    if (muteFor == 0)
    {
        if (enable)
            muteUntil = enable.boolValue ? @0: @(INT_MAX);
    }
    else
    {
        muteUntil = @((int)(OGRemoteClockTime() + muteFor));
    }
    
    if (!TGObjectCompare(muteUntil, _userNotificationSettings[@"muteUntil"]))
    {
        if (muteUntil)
            _userNotificationSettings[@"muteUntil"] = muteUntil;
        else
            [_userNotificationSettings removeObjectForKey:@"muteUntil"];
        
        if (muteUntil == nil)
            muteUntil = @(INT32_MIN);
        
        static int actionId = 0;
        [ActionStageInstance() requestActor:[NSString stringWithFormat:@"/tg/changePeerSettings/(%" PRId64 ")/(userInfoControllerMute%d)", _uid, actionId++] options:@{
            @"peerId": @(_uid),
            @"muteUntil": muteUntil
        } watcher:TGTelegraphInstance];
        [self _updateNotificationSettings:false];
    }
}

- (void)soundPressed
{
    TGAlertSoundController *alertSoundController = [[TGAlertSoundController alloc] initWithTitle:TGLocalized(@"GroupInfo.Sound") soundInfoList:[self _soundInfoListForSelectedSoundId:_userNotificationSettings[@"soundId"]] defaultId:_defaultNotificationSettings[@"soundId"]];
    alertSoundController.currentSoundId = _userNotificationSettings[@"soundId"];
    alertSoundController.delegate = self;
    
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[alertSoundController] navigationBarClass:[TGWhiteNavigationBar class]];
    
    if ([self inPopover])
    {
        navigationController.modalPresentationStyle = UIModalPresentationCurrentContext;
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleChildInPopover;
    }
    else if ([self inFormSheet])
    {
        navigationController.modalPresentationStyle = UIModalPresentationCurrentContext;
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
    }
    
    [self presentViewController:navigationController animated:true completion:nil];
}

- (void)alertSoundController:(TGAlertSoundController *)__unused alertSoundController didFinishPickingWithSoundInfo:(NSDictionary *)soundInfo
{
    if (!TGObjectCompare(soundInfo[@"soundId"], _userNotificationSettings[@"soundId"]))
    {
        int soundId = 0;
        if (soundInfo[@"soundId"] != nil)
        {
            _userNotificationSettings[@"soundId"] = soundInfo[@"soundId"];
            soundId = [soundInfo[@"soundId"] intValue];
        }
        else
        {
            [_userNotificationSettings removeObjectForKey:@"soundId"];
            soundId = INT32_MIN;
        }
        [self _updateNotificationSettings:false];

        static int actionId = 0;
        [ActionStageInstance() requestActor:[NSString stringWithFormat:@"/tg/changePeerSettings/(%" PRId64 ")/(userInfoControllerSound%d)", _uid, actionId++] options:@{
            @"peerId": @(_uid),
            @"soundId": @(soundId)
        } watcher:TGTelegraphInstance];
    }
}

- (NSArray *)_soundInfoListForSelectedSoundId:(NSNumber *)selectedSoundId
{
    NSMutableArray *infoList = [[NSMutableArray alloc] init];
    
    int index = -1;
    for (NSString *soundName in [TGAppDelegateInstance modernAlertSoundTitles])
    {
        index++;
        
        int soundId = 0;
        
        if (index == 1)
            soundId = 1;
        else if (index == 0)
            soundId = 0;
        else
            soundId = index + 100 - 1;
        
        NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];
        dict[@"title"] = soundName;
        if (selectedSoundId != nil)
            dict[@"selected"] = @(selectedSoundId.intValue == soundId);
        dict[@"soundName"] = [[NSString alloc] initWithFormat:@"%d", soundId];
        dict[@"soundId"] = @(soundId);
        dict[@"groupId"] = @(0);
        [infoList addObject:dict];
    }
    
    index = -1;
    for (NSString *soundName in [TGAppDelegateInstance classicAlertSoundTitles])
    {
        index++;
        
        int soundId = index + 2;
        
        NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];
        dict[@"title"] = soundName;
        if (selectedSoundId != nil)
            dict[@"selected"] = @(selectedSoundId.intValue == soundId);
        dict[@"soundName"] =  [[NSString alloc] initWithFormat:@"%d", soundId];
        dict[@"soundId"] = @(soundId);
        dict[@"groupId"] = @(1);
        [infoList addObject:dict];
    }
    
    return infoList;
}

- (void)shareContactPressed
{
    TGContactMediaAttachment *contact = [[TGContactMediaAttachment alloc] init];
    contact.uid = _user.uid;
    contact.firstName = _user.firstName;
    contact.lastName = _user.lastName;
    contact.phoneNumber = _user.formattedPhoneNumber;
    
    id externalShareItem = [SSignal single:[self _externalShareItemForUser:_user]];
    
    __weak TGTelegraphUserInfoController *weakSelf = self;
    CGRect (^sourceRect)(void) = ^CGRect
    {
        __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return CGRectZero;
        
        return [strongSelf shareSourceRectForSelector:@selector(shareContactPressed)];
    };
    
    [TGShareMenu presentInParentController:self menuController:nil buttonTitle:nil buttonAction:nil shareAction:^(NSArray *peerIds, NSString *caption)
    {
        [[TGShareSignals shareContact:contact toPeerIds:peerIds caption:caption] startWithNext:nil];
        
        [[[TGProgressWindow alloc] init] dismissWithSuccess];
    } externalShareItemSignal:externalShareItem sourceView:self.view sourceRect:sourceRect barButtonItem:nil];
}

- (id)_externalShareItemForUser:(TGUser *)user
{
    NSData *contactData = nil;
    NSString *filename = nil;
    
    if (iosMajorVersion() >= 9)
    {
        CNMutableContact *contact = [[CNMutableContact alloc] init];
        contact.givenName = user.firstName;
        contact.familyName = user.lastName;
        
        CNPhoneNumber *phoneNumber = [CNPhoneNumber phoneNumberWithStringValue:_user.formattedPhoneNumber];
        CNLabeledValue *phoneValue = [CNLabeledValue labeledValueWithLabel:nil value:phoneNumber];
        contact.phoneNumbers = @[ phoneValue ];
        
        NSError *error;
        contactData = [CNContactVCardSerialization dataWithContacts:@[ contact ] error:&error];
        
        if (error != nil)
            return nil;
        
        filename = [CNContactFormatter stringFromContact:contact style:CNContactFormatterStyleFullName];
    }
    else
    {
        ABRecordRef contact = ABPersonCreate();
        
        ABMutableMultiValueRef phoneNumberMultiValue  = ABMultiValueCreateMutable(kABMultiStringPropertyType);
        ABMultiValueAddValueAndLabel(phoneNumberMultiValue, (__bridge CFTypeRef)(user.formattedPhoneNumber), kABPersonPhoneMobileLabel, NULL);
        
        CFErrorRef error = NULL;
        if (user.firstName.length > 0)
            ABRecordSetValue(contact, kABPersonFirstNameProperty, (__bridge CFTypeRef)(user.firstName), &error);
        if (user.lastName.length > 0)
            ABRecordSetValue(contact, kABPersonLastNameProperty, (__bridge CFTypeRef)(user.lastName), &error);
        
        ABRecordSetValue(contact, kABPersonPhoneProperty, phoneNumberMultiValue, &error);
        
        if (error != NULL) {
            if (contact != NULL)
                CFRelease(contact);
            
            if (phoneNumberMultiValue != NULL)
                CFRelease(phoneNumberMultiValue);
            
            return nil;
        }
        contactData = TGVCardDataFromPerson(contact);
        if (phoneNumberMultiValue != NULL)
            CFRelease(phoneNumberMultiValue);
        if (contact != NULL)
            CFRelease(contact);
        
        filename = user.displayName;
    }
    
    if (contactData.length == 0)
        return nil;
    
    NSURL *tempDirectory = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.vcf", filename]]];
    
    if ([contactData writeToURL:tempDirectory atomically:true])
        return tempDirectory;
    
    return nil;
}

- (void)addContactPressed
{
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:@[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"UserInfo.CreateNewContact") action:@"createNew"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"UserInfo.AddToExisting") action:@"addToExisting"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
    ] actionBlock:^(TGTelegraphUserInfoController *controller, NSString *action)
    {
        if ([action isEqualToString:@"createNew"])
            [controller _commitCreateNewContact];
        else if ([action isEqualToString:@"addToExisting"])
            [controller _commitAddToExistingContact];
    } target:self] showInView:self.view];
}

- (void)shareMyContactInfoPressed
{
    if (_shareVCard)
        _shareVCard();
}

- (void)_commitCreateNewContact
{
    TGCreateContactController *createContactController = [[TGCreateContactController alloc] initWithUid:_uid firstName:_user.firstName lastName:_user.lastName phoneNumber:_user.phoneNumber attachment:nil];
    createContactController.delegate = self;
    
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[createContactController] navigationBarClass:[TGWhiteNavigationBar class]];
    
    if ([self inPopover])
    {
        navigationController.modalPresentationStyle = UIModalPresentationCurrentContext;
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleChildInPopover;
    }
    else if ([self inFormSheet])
    {
        navigationController.modalPresentationStyle = UIModalPresentationCurrentContext;
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
    }
    
    [self presentViewController:navigationController animated:true completion:nil];
}

- (void)_commitAddToExistingContact
{
    TGAddToExistingContactController *addToExistingController = [[TGAddToExistingContactController alloc] initWithUid:_uid phoneNumber:_user.phoneNumber attachment:nil];
    addToExistingController.presentation = self.presentation;
    addToExistingController.delegate = self;
    
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[addToExistingController] navigationBarClass:[TGWhiteNavigationBar class]];
    
    if ([self inPopover])
    {
        navigationController.modalPresentationStyle = UIModalPresentationCurrentContext;
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleChildInPopover;
    }
    else if ([self inFormSheet])
    {
        navigationController.modalPresentationStyle = UIModalPresentationCurrentContext;
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
    }
    
    [self presentViewController:navigationController animated:true completion:nil];
}

- (void)addToExistingContactControllerDidFinish:(TGAddToExistingContactController *)__unused addToExistingContactController
{
    [self dismissViewControllerAnimated:true completion:nil];
}

- (void)createContactControllerDidFinish:(TGCreateContactController *)__unused createContactController
{
    [self dismissViewControllerAnimated:true completion:nil];
}

- (void)addPhonePressed
{
    if (_editing)
    {
        NSMutableArray *possibleLabels = [[NSMutableArray alloc] initWithArray:[TGSynchronizeContactsManager phoneLabels]];
        
        for (id item in self.phonesSection.items)
        {
            if ([item isKindOfClass:[TGUserInfoEditingPhoneCollectionItem class]])
            {
                TGUserInfoEditingPhoneCollectionItem *phoneItem = item;
                if (phoneItem.label != nil)
                    [possibleLabels removeObject:phoneItem.label];
            }
        }
        
        TGUserInfoEditingPhoneCollectionItem *phoneItem = [[TGUserInfoEditingPhoneCollectionItem alloc] init];
        phoneItem.delegate = self;
        phoneItem.label = possibleLabels.count != 0 ? [possibleLabels firstObject] : [[TGSynchronizeContactsManager phoneLabels] lastObject];
        
        NSUInteger phonesSectionIndex = [self indexForSection:self.phonesSection];
        if (phonesSectionIndex != NSNotFound)
        {
            [self.menuSections beginRecordingChanges];
            [self.menuSections insertItem:phoneItem toSection:phonesSectionIndex atIndex:MAX(0, (NSInteger)self.phonesSection.items.count - 1)];
            [self.menuSections commitRecordedChanges:self.collectionView];
            
            [phoneItem makePhoneFieldFirstResponder];
        }
    }
}

- (void)editingPhoneItemRequestedDelete:(TGUserInfoEditingPhoneCollectionItem *)editingPhoneItem
{
    if (_editing)
    {
        NSIndexPath *indexPath = [self indexPathForItem:editingPhoneItem];
        if (indexPath != nil)
        {
            [self.menuSections beginRecordingChanges];
            [self.menuSections deleteItemFromSection:indexPath.section atIndex:indexPath.item];
            [self.menuSections commitRecordedChanges:self.collectionView];
        }
    }
}

- (void)editingPhoneItemRequestedLabelSelection:(TGUserInfoEditingPhoneCollectionItem *)editingPhoneItem
{
    if (_editing)
    {
        NSIndexPath *indexPath = [self indexPathForItem:editingPhoneItem];
        if (indexPath != nil)
        {
            _currentLabelPickerIndexPath = indexPath;
            
            TGPhoneLabelPickerController *labelController = [[TGPhoneLabelPickerController alloc] initWithSelectedLabel:editingPhoneItem.label];
            labelController.delegate = self;
            
            TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[labelController] navigationBarClass:[TGWhiteNavigationBar class]];
            
            if ([self inPopover])
            {
                navigationController.modalPresentationStyle = UIModalPresentationCurrentContext;
                navigationController.presentationStyle = TGNavigationControllerPresentationStyleChildInPopover;
            }
            else if ([self inFormSheet])
            {
                navigationController.modalPresentationStyle = UIModalPresentationCurrentContext;
                navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
            }
            
            [self presentViewController:navigationController animated:true completion:nil];
        }
    }
}

- (void)phoneLabelPickerController:(TGPhoneLabelPickerController *)__unused phoneLabelPickerController didFinishWithLabel:(NSString *)label
{
    if (_editing)
    {
        TGUserInfoEditingPhoneCollectionItem *phoneItem = self.phonesSection.items[_currentLabelPickerIndexPath.item];
        phoneItem.label = label;
    }
    
    _currentLabelPickerIndexPath = nil;
}

- (void)startSecretChatPressed
{
    int64_t peerId = [TGDatabaseInstance() activeEncryptedPeerIdForUserId:_uid];
    
    if (peerId == 0)
    {
        _progressWindow = [[TGProgressWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
        [_progressWindow show:true];
        
        static int actionId = 0;
        [ActionStageInstance() requestActor:[[NSString alloc] initWithFormat:@"/tg/encrypted/createChat/(profile%d)", actionId++] options:@{@"uid": @(_uid)} flags:0 watcher:self];
    }
    else
    {
        [[TGInterfaceManager instance] navigateToConversationWithId:peerId conversation:nil];
    }
}

- (void)sharedMediaPressed
{
    [self.navigationController pushViewController:[[TGSharedMediaController alloc] initWithPeerId:_sharedMediaPeerId accessHash:0 important:true] animated:true];
}

- (void)deleteContactPressed
{
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:@[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"UserInfo.DeleteContact") action:@"deleteContact" type:TGActionSheetActionTypeDestructive],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
    ] actionBlock:^(TGTelegraphUserInfoController *controller, NSString *action)
    {
        if ([action isEqualToString:@"deleteContact"])
            [controller _commitDeleteContact];
    } target:self] showInView:self.view];
}

- (void)blockUserPressed
{
    __weak TGTelegraphUserInfoController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:nil message:[NSString stringWithFormat:self->_isUserBlocked ? TGLocalized(@"UserInfo.UnblockConfirmation") : TGLocalized(@"UserInfo.BlockConfirmation"), _user.displayFirstName] cancelButtonTitle:TGLocalized(@"Common.No") okButtonTitle:TGLocalized(@"Common.Yes") completionBlock:^(bool okButtonPressed) {
        if (okButtonPressed) {
            __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
            if (strongSelf != nil) {
                strongSelf->_isUserBlocked = !strongSelf->_isUserBlocked;
                
                static int actionId = 0;
                [ActionStageInstance() requestActor:[[NSString alloc] initWithFormat:@"/tg/changePeerBlockedStatus/(userInfo%d)", actionId++] options:@{@"peerId": @(strongSelf->_uid), @"block": @(strongSelf->_isUserBlocked)} watcher:TGTelegraphInstance];
                
                [strongSelf _updateUserBlocked];
            }
        }
    }];
}

- (void)_commitDeleteContact
{
    self.view.userInteractionEnabled = false;
    
    int nativeId = _phonebookInfo.nativeId;
    
    [ActionStageInstance() dispatchOnStageQueue:^
    {
        if ([TGSynchronizeContactsManager instance].phonebookAccessStatus != TGPhonebookAccessStatusEnabled)
        {
            TGDispatchOnMainThread(^
            {
                self.view.userInteractionEnabled = true;
                
                [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Contacts.AccessDeniedError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
            });
        }
        else
        {
            [ActionStageInstance() removeWatcher:self fromPath:@"/tg/userdatachanges"];
            [ActionStageInstance() removeWatcher:self fromPath:@"/tg/contactlist"];
            [ActionStageInstance() removeWatcher:self fromPath:@"/tg/phonebook"];
            
            static int actionId = 0;
            [ActionStageInstance() requestActor:[NSString stringWithFormat:@"/tg/synchronizeContacts/(break%lld,%d,breakLinkLocal)", _uid, actionId++] options:[NSDictionary dictionaryWithObjectsAndKeys:[[NSNumber alloc] initWithLongLong:_uid], @"uid", [[NSNumber alloc] initWithInt:nativeId], @"nativeId", nil] watcher:self];
        }
    }];
}

- (void)changeContactFirstName:(NSString *)firstName lastName:(NSString *)lastName
{
    self.view.userInteractionEnabled = false;
    
    int nativeId = _phonebookInfo.nativeId;
    
    [ActionStageInstance() dispatchOnStageQueue:^
    {
        if ([TGSynchronizeContactsManager instance].phonebookAccessStatus != TGPhonebookAccessStatusEnabled)
        {
            TGDispatchOnMainThread(^
            {
                self.view.userInteractionEnabled = true;
                
                [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Contacts.AccessDeniedError") cancelButtonTitle:TGLocalized(@"OK") okButtonTitle:nil completionBlock:nil];
            });
        }
        else
        {
            static int actionId = 0;
            [ActionStageInstance() requestActor:[NSString stringWithFormat:@"/tg/synchronizeContacts/(%lld,%d,changeNameLocal)", _uid, actionId++] options:[NSDictionary dictionaryWithObjectsAndKeys:[[NSNumber alloc] initWithLongLong:_uid], @"uid", firstName == nil ? @"" : firstName, @"firstName", lastName == nil ? @"" : lastName, @"lastName", [[NSNumber alloc] initWithInt:nativeId],  @"nativeId", nil] watcher:self];
        }
    }];
}

- (void)changePhoneNumbers:(NSArray *)phoneNumbers removedMainPhone:(bool)removedMainPhone
{
    self.view.userInteractionEnabled = false;
    
    [ActionStageInstance() dispatchOnStageQueue:^
    {
        if ([TGSynchronizeContactsManager instance].phonebookAccessStatus != TGPhonebookAccessStatusEnabled)
        {
            TGDispatchOnMainThread(^
            {
                self.view.userInteractionEnabled = true;
                
                [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Contacts.AccessDeniedError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
            });
        }
        else
        {
            TGDispatchOnMainThread(^
            {
                self.view.userInteractionEnabled = true;
            });
            
            static int actionId = 0;
            
            NSMutableDictionary *options = [[NSMutableDictionary alloc] init];
            [options setObject:[[NSNumber alloc] initWithLongLong:_uid] forKey:@"uid"];
            [options setObject:[[NSNumber alloc] initWithInt:_phonebookInfo.nativeId] forKey:@"nativeId"];
            if (phoneNumbers != nil)
                [options setObject:phoneNumbers forKey:@"phones"];
            
            if (removedMainPhone)
                [options setObject:[[NSNumber alloc] initWithBool:true] forKey:@"removedMainPhone"];
            
            [ActionStageInstance() requestActor:[NSString stringWithFormat:@"/tg/synchronizeContacts/(%s,%d,changePhonesLocal)", removedMainPhone ? "removedMainPhone" : "", actionId++] options:options watcher:self];
        }
    }];
}

- (TGModernGalleryController *)createAvatarGalleryControllerForPreviewMode:(bool)previewMode
{
    TGUser *user = [TGDatabaseInstance() loadUser:_uid];
    
    if (user.photoUrlSmall.length != 0 || user.photoFullUrlSmall.length != 0)
    {
        TGRemoteImageView *avatarView = [self.userInfoItem visibleAvatarView];
        
        NSString *smallUrl = user.photoFullUrlSmall.length != 0 ? user.photoFullUrlSmall : user.photoUrlSmall;
        NSString *bigUrl = user.photoFullUrlBig.length != 0 ? user.photoFullUrlBig : user.photoUrlBig;
        NSString *legacyUrl = bigUrl.length != 0 ? bigUrl : smallUrl;
        NSString *legacyThumbnailUrl = smallUrl.length != 0 ? smallUrl : legacyUrl;
        
        if (user != nil && legacyUrl.length != 0 && avatarView.currentImage != nil)
        {
            TGModernGalleryController *modernGallery = [[TGModernGalleryController alloc] initWithContext:[TGLegacyComponentsContext shared]];
            modernGallery.previewMode = previewMode;
            if (previewMode)
                modernGallery.showInterface = false;
            
            modernGallery.model = [[TGUserAvatarGalleryModel alloc] initWithPeerId:_uid currentAvatarLegacyThumbnailImageUri:legacyThumbnailUrl currentAvatarLegacyImageUri:legacyUrl currentAvatarImageSize:CGSizeMake(640.0f, 640.0f)];
            
            __weak TGTelegraphUserInfoController *weakSelf = self;
            __weak TGModernGalleryController *weakGallery = modernGallery;
            
            modernGallery.itemFocused = ^(id<TGModernGalleryItem> item)
            {
                __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
                __strong TGModernGalleryController *strongGallery = weakGallery;
                if (strongSelf != nil)
                {
                    if (strongGallery.previewMode)
                        return;
                    
                    if ([item isKindOfClass:[TGUserAvatarGalleryItem class]])
                    {
                        if (((TGUserAvatarGalleryItem *)item).isCurrent)
                        {
                            ((UIView *)strongSelf.userInfoItem.visibleAvatarView).hidden = true;
                        }
                        else
                            ((UIView *)strongSelf.userInfoItem.visibleAvatarView).hidden = false;
                    }
                }
            };
            
            modernGallery.beginTransitionIn = ^UIView *(id<TGModernGalleryItem> item, __unused TGModernGalleryItemView *itemView)
            {
                __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
                __strong TGModernGalleryController *strongGallery = weakGallery;
                if (strongSelf != nil)
                {
                    if (strongGallery.previewMode)
                        return nil;
                    
                    if ([item isKindOfClass:[TGUserAvatarGalleryItem class]])
                    {
                        if (((TGUserAvatarGalleryItem *)item).isCurrent)
                        {
                            return strongSelf.userInfoItem.visibleAvatarView;
                        }
                    }
                }
                
                return nil;
            };
            
            modernGallery.beginTransitionOut = ^UIView *(id<TGModernGalleryItem> item, __unused TGModernGalleryItemView *itemView)
            {
                __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
                if (strongSelf != nil)
                {
                    if ([item isKindOfClass:[TGUserAvatarGalleryItem class]])
                    {
                        if (((TGUserAvatarGalleryItem *)item).isCurrent)
                        {
                            return strongSelf.userInfoItem.visibleAvatarView;
                        }
                    }
                }
                
                return nil;
            };
            
            modernGallery.completedTransitionOut = ^
            {
                __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
                if (strongSelf != nil)
                {
                    ((UIView *)strongSelf.userInfoItem.visibleAvatarView).hidden = false;
                }
            };
            
            if (!previewMode)
            {
                TGOverlayControllerWindow *controllerWindow = [[TGOverlayControllerWindow alloc] initWithManager:[[TGLegacyComponentsContext shared] makeOverlayWindowManager] parentController:self contentController:modernGallery];
                controllerWindow.hidden = false;
            }
            else
            {
                CGFloat side = MIN(self.view.frame.size.width, self.view.frame.size.height);
                modernGallery.preferredContentSize = CGSizeMake(side, side);
            }
            
            return modernGallery;
        }
    }
    
    return nil;
}

- (void)actionStageActionRequested:(NSString *)action options:(id)options
{
    if ([action isEqualToString:@"willForwardMessages"])
    {
        [self dismissViewControllerAnimated:true completion:nil];
    }
    else if ([action isEqualToString:@"editingNameChanged"])
    {
        if (_editing)
        {
            self.navigationItem.rightBarButtonItem.enabled = self.userInfoItem.editingFirstName.length != 0 || self.userInfoItem.editingLastName.length != 0;
        }
    }
    if ([action isEqualToString:@"avatarTapped"])
    {
        if ([self usesModernProfileLayout] && [_profileMedia hasActiveStories])
            [_profileMedia openActiveStories];
        else
            [self createAvatarGalleryControllerForPreviewMode:false];
    }
    else if ([action isEqualToString:@"callTapped"])
    {
        [self callPressed];
    }
    else if ([action isEqualToString:@"starsRatingTapped"])
    {
        [self presentStarsRatingInfo];
    }
    else if ([action isEqualToString:@"walletBalanceTapped"])
    {
        [self presentWalletFromView:[options isKindOfClass:[UIView class]] ? options : nil];
    }
    else if ([action isEqualToString:@"pinnedGiftTapped"])
    {
        if ([options isKindOfClass:[TGSavedStarGift class]])
            [_profileMedia openSavedGift:options];
    }
    else if ([action isEqualToString:@"profileMusicTapped"])
    {
        [self _playProfileMusicDocument:[options isKindOfClass:[TGDocumentMediaAttachment class]] ? options : nil];
    }
    else if ([action isEqualToString:@"menuAction"])
    {
        [_tooltipTimer invalidate];
        _tooltipTimer = nil;
        
        [_tooltipContainerView hideMenu];
    }
    
    [super actionStageActionRequested:action options:options];
}

#pragma mark -

- (void)actionStageResourceDispatched:(NSString *)path resource:(id)resource arguments:(id)arguments
{
    if ([path isEqualToString:@"/tg/userdatachanges"] || [path isEqualToString:@"/tg/userpresencechanges"])
    {
        NSArray *users = ((SGraphObjectNode *)resource).object;
        for (TGUser *user in users)
        {
            if (user.uid == _uid)
            {
                TGDispatchOnMainThread(^
                {
                    int difference = [_user differenceFromUser:user];
                    _user = user;
                    
                    if (difference & (TGUserFieldFirstName | TGUserFieldLastName | TGUserFieldPhonebookFirstName | TGUserFieldPhonebookLastName | TGUserFieldPresenceOnline | TGUserFieldUsername))
                    {
                        [self.userInfoItem setUser:_user animated:true];
                    }
                    
                    if (difference & (TGUserFieldPhoneNumber | TGUserFieldUsername))
                        [self _updatePhonesAndActions];
                });
                
                break;
            }
        }
    }
    else if ([path isEqualToString:@"/tg/contactlist"] || [path isEqualToString:@"/tg/phonebook"])
    {
        TGDispatchOnMainThread(^
        {
            TGPhonebookContact *phonebookInfo = _user.phoneNumber.length != 0 ? [TGDatabaseInstance() phonebookContactByPhoneId:phoneMatchHash(_user.phoneNumber)] : nil;
            
            if ((phonebookInfo != nil) != (_phonebookInfo != nil) || (_phonebookInfo != nil && ![_phonebookInfo isEqualToPhonebookContact:phonebookInfo]))
            {
                _phonebookInfo = phonebookInfo;
                
                if (!_editing)
                    [self _updatePhonesAndActions];
            }
        });
    }
    else if ([path isEqualToString:@"/as/updateRelativeTimestamps"])
    {
        TGDispatchOnMainThread(^
        {
            [self.userInfoItem updateTimestamp];
        });
    }
    else if ([path hasPrefix:[NSString stringWithFormat:@"/tg/peerSettings/(%" PRId64 "", _uid]])
    {
        [self actorCompleted:ASStatusSuccess path:path result:resource];
    }
    else if ([path isEqualToString:[[NSString alloc] initWithFormat:@"/tg/sharedMediaCount/(%" PRIx64 ")", (int64_t)_uid]])
    {
        TGDispatchOnMainThread(^
        {
            _sharedMediaCount = [resource intValue];
            [self _updateSharedMediaCount];
        });
    }
    else if ([path hasPrefix:@"/tg/blockedUsers/"])
    {
        [self actorCompleted:ASStatusSuccess path:path result:resource];
    }
    else if ([path hasPrefix:@"/tg/userLink/"])
    {
        int userLink = [(NSNumber *)((SGraphObjectNode *)resource).object intValue];
        TGDispatchOnMainThread(^
        {
            if (userLink != _userLink)
            {
                _userLink = userLink;
                [self _updatePhonesAndActions];
            }
        });
    }
    else if ([path isEqualToString:@"/tg/calls/enabled"])
    {
        bool enabled = [((SGraphObjectNode *)resource).object boolValue];
        
        TGDispatchOnMainThread(^
        {
            if (enabled)
            {
                [self _reloadProfileSavedMusic];
            }
            else
            {
                _supportsCalls = false;
                self.userInfoItem.showCall = false;
            }
        });
    }
    
    [super actionStageResourceDispatched:path resource:resource arguments:arguments];
}

- (void)actorCompleted:(int)status path:(NSString *)path result:(id)result
{
    if ([path hasPrefix:[NSString stringWithFormat:@"/tg/peerSettings/(%" PRId64 "", _uid]])
    {
        TGDispatchOnMainThread(^
        {
            _userNotificationSettings = [((SGraphObjectNode *)result).object mutableCopy];
            [self _updateNotificationSettings:false];
        });
    }
    else if ([path hasPrefix:[NSString stringWithFormat:@"/tg/peerSettings/(%" PRId64 "", TGPeerIdNotificationDefaultsPrivate]])
    {
        TGDispatchOnMainThread(^
        {
            _defaultNotificationSettings = [((SGraphObjectNode *)result).object mutableCopy];
            [self _updateNotificationSettings:false];
        });
    }
    else if ([path hasPrefix:@"/tg/encrypted/createChat/"])
    {
        TGDispatchOnMainThread(^
        {
            [_progressWindow dismiss:true];
            _progressWindow = nil;
            
            if (status == ASStatusSuccess)
            {
                TGConversation *conversation = result[@"conversation"];
                [[TGInterfaceManager instance] navigateToConversationWithId:conversation.conversationId conversation:nil];
            }
            else
            {
                [TGCustomAlertView presentAlertWithTitle:nil message:status == -2 ? [[NSString alloc] initWithFormat:TGLocalized(@"Login.UnknownError"), _user.displayFirstName, _user.displayFirstName] : TGLocalized(@"Profile.CreateEncryptedChatError") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
            }
        });
    }
    else if ([path hasSuffix:@"changeNameLocal)"])
    {
        TGDispatchOnMainThread(^
        {
            self.view.userInteractionEnabled = true;
        });
    }
    else if ([path hasSuffix:@"breakLinkLocal)"])
    {
        TGDispatchOnMainThread(^
        {
            self.view.userInteractionEnabled = true;
            [self dismissSelf];
        });
    }
    else if ([path hasSuffix:@"changePhonesLocal)"])
    {
        TGDispatchOnMainThread(^
        {
            self.view.userInteractionEnabled = true;
        });
        
        if ([path hasPrefix:@"/tg/synchronizeContacts/(removedMainPhone"])
        {
            [ActionStageInstance() removeWatcher:self];
            
            TGDispatchOnMainThread(^
            {
                self.view.userInteractionEnabled = true;
                [self dismissSelf];
            });
        }
    }
    else if ([path hasPrefix:@"/tg/blockedUsers/"])
    {
        TGDispatchOnMainThread(^
        {
            id blockedResult = ((SGraphObjectNode *)result).object;
            
            bool blocked = false;
            
            if ([blockedResult respondsToSelector:@selector(boolValue)])
                blocked = [blockedResult boolValue];
            else if ([blockedResult isKindOfClass:[NSArray class]])
            {
                for (TGUser *user in blockedResult)
                {
                    if (user.uid == _uid)
                    {
                        blocked = true;
                        break;
                    }
                }
            }
            
            _isUserBlocked = blocked;
            [self _updateUserBlocked];
        });
    }
    
    [super actorCompleted:status path:path result:result];
}

- (void)dismissSelf
{
    if ([self inPopover])
        [[self popoverController] dismissPopoverAnimated:true];
    else
        [self.navigationController popViewControllerAnimated:true];
}

- (void)followLink:(NSString *)link {
    if ([link hasPrefix:@"mention://"])
    {
        NSString *domain = [link substringFromIndex:@"mention://".length];
        [ActionStageInstance() requestActor:[[NSString alloc] initWithFormat:@"/resolveDomain/(%@,profile)", domain] options:@{@"domain": domain, @"profile": @true} flags:0 watcher:TGTelegraphInstance];
    }
    else if ([link hasPrefix:@"hashtag://"])
    {
        NSString *hashtag = [link substringFromIndex:@"hashtag://".length];
        [[TGInterfaceManager instance] displayHashtagOverview:[@"#" stringByAppendingString:hashtag] conversationId:_uid];
    }
    else if ([link hasPrefix:@"cashtag://"])
    {
        NSString *cashtag = [link substringFromIndex:@"cashtag://".length];
        [[TGInterfaceManager instance] displayHashtagOverview:[@"$" stringByAppendingString:cashtag] conversationId:_uid];
    }
    else {
        @try {
            NSURL *url = [NSURL URLWithString:link];
            if (url != nil) {
                [[UIApplication sharedApplication] openURL:url];
            }
        } @catch (NSException *e) {
        }
    }
}

- (void)shareUserInfoPressed
{
    NSString *linkString = [NSString stringWithFormat:@"https://t.me/%@", _user.userName];
    
    __weak TGTelegraphUserInfoController *weakSelf = self;
    CGRect (^sourceRect)(void) = ^CGRect
    {
        __strong TGTelegraphUserInfoController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return CGRectZero;
        
        return [strongSelf shareSourceRectForSelector:@selector(shareUserInfoPressed)];
    };
    
    [TGShareMenu presentInParentController:self menuController:nil buttonTitle:TGLocalized(@"ShareMenu.CopyShareLink") buttonAction:^
    {
        [[UIPasteboard generalPasteboard] setString:linkString];
    } shareAction:^(NSArray *peerIds, NSString *caption)
    {
        [[TGShareSignals shareText:linkString toPeerIds:peerIds caption:caption] startWithNext:nil];
        
        [[[TGProgressWindow alloc] init] dismissWithSuccess];
    } externalShareItemSignal:[SSignal single:[NSURL URLWithString:linkString]] sourceView:self.view sourceRect:sourceRect barButtonItem:nil];
}

- (void)check3DTouch
{
    if (_checked3dTouch)
        return;
    
    _checked3dTouch = true;
    if (iosMajorVersion() >= 9)
    {
        if (iosMajorVersion() >= 9 && self.traitCollection.forceTouchCapability == UIForceTouchCapabilityAvailable)
        {
            [self registerForPreviewingWithDelegate:(id)self sourceView:self.userInfoItem.avatarView];
        }
    }
}

- (UIViewController *)previewingContext:(id<UIViewControllerPreviewing>)previewingContext viewControllerForLocation:(CGPoint)__unused location
{
    if (_user.photoUrlSmall.length != 0)
    {
        previewingContext.sourceRect = previewingContext.sourceView.bounds;
        return [self createAvatarGalleryControllerForPreviewMode:true];
    }
    
    return nil;
}

- (void)previewingContext:(id<UIViewControllerPreviewing>)__unused previewingContext commitViewController:(UIViewController *)viewControllerToCommit
{
    if ([viewControllerToCommit isKindOfClass:[TGModernGalleryController class]])
    {
        TGModernGalleryController *controller = (TGModernGalleryController *)viewControllerToCommit;
        controller.previewMode = false;
        
        TGOverlayControllerWindow *controllerWindow = [[TGOverlayControllerWindow alloc] initWithManager:[[TGLegacyComponentsContext shared] makeOverlayWindowManager] parentController:self contentController:controller];
        controllerWindow.hidden = false;
    }
}

- (void)groupsInCommonPressed {
    [self.navigationController pushViewController:[[TGGroupsInCommonController alloc] initWithUserId:_uid] animated:true];
}

#if OG_PLUGINS_AVAILABLE

- (int64_t)pluginUIProfilePeerId
{
    return _uid;
}

- (UIView *)pluginUIOverlayContainer
{
    return self.view;
}

#endif

@end
