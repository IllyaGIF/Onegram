#import "TGPrivacyRuleController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMediaAvatarMenuMixin.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGForwardedMessageMediaAttachment.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TL/TLMetaScheme.h"
#import "TGLegacyComponentsContext.h"
#import "TGPresentation.h"
#import "TGAppDelegate.h"
#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "TGTLDynamic.h"
#import "TGCallKitAdapter.h"
#import "TGPrivacySignals.h"
#import "TGPrivacyInterface.h"
#import "TGProfileVideoPicker.h"
#import "TGCustomActionSheet.h"
#import "TGPrivacyExceptionsController.h"
#import "TGBirthdayPicker.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGCheckCollectionItem.h"
#import "TGVariantCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGSwitchCollectionItem.h"
#import "TGAppearancePreviewCollectionItem.h"

static NSString *const TGPrivacyGiftUnlimited = @"disallow_unlimited_stargifts";
static NSString *const TGPrivacyGiftLimited = @"disallow_limited_stargifts";
static NSString *const TGPrivacyGiftUnique = @"disallow_unique_stargifts";
static NSString *const TGPrivacyGiftChannel = @"disallow_stargifts_from_channels";
static NSString *const TGPrivacyGiftPremium = @"disallow_premium_gifts";
static NSString *const TGPrivacyHideReadTime = @"hide_read_marks";
static NSString *const TGPrivacyShowGiftButton = @"display_gifts_button";
static const int32_t TGPrivacyPhotoVideoFlag = 1 << 1;
static const CGFloat TGPrivacyPublicPhotoMinimumSide = 160.0f;
static const CGFloat TGPrivacyPublicPhotoQuality = 0.6f;

static NSArray *TGPrivacyGiftTypes(void)
{
    return @[TGPrivacyGiftUnlimited, TGPrivacyGiftLimited, TGPrivacyGiftUnique, TGPrivacyGiftChannel, TGPrivacyGiftPremium];
}

@interface TGPrivacyRuleController ()
{
    TGPrivacyRuleKey _key;
    TGPrivacyRule *_rule;
    TGPrivacyRule *_savedRule;
    TGPrivacyRule *_secondaryRule;
    TGPrivacyRule *_savedSecondaryRule;
    bool _openingExceptions;

    TGTLDynamicObject *_globalSettings;
    bool _hidesReadTime;
    bool _savedHidesReadTime;
    bool _showsGiftButton;
    bool _savedShowsGiftButton;
    NSMutableSet *_disallowedGiftTypes;
    NSSet *_savedDisallowedGiftTypes;

    bool _profileLoaded;
    bool _hasBirthday;
    bool _hasPublicPhoto;
    bool _publicPhotoIsVideo;
    bool _updatingPublicPhoto;

    TGAppearancePreviewCollectionItem *_previewItem;
    TGButtonCollectionItem *_publicPhotoItem;
    TGMediaAvatarMenuMixin *_avatarMixin;

    SDisposableSet *_disposables;
    SMetaDisposable *_photoDisposable;
}

@end

@implementation TGPrivacyRuleController

+ (NSString *)titleForKey:(TGPrivacyRuleKey)key
{
    switch (key)
    {
        case TGPrivacyRuleKeyPhoneNumber: return TGLocalized(@"Privacy.PhoneNumber");
        case TGPrivacyRuleKeyLastSeen: return TGLocalized(@"PrivacySettings.LastSeenTitle");
        case TGPrivacyRuleKeyProfilePhoto: return TGLocalized(@"Privacy.ProfilePhoto");
        case TGPrivacyRuleKeyBio: return TGLocalized(@"Privacy.Bio");
        case TGPrivacyRuleKeyGifts: return TGLocalized(@"Privacy.Gifts");
        case TGPrivacyRuleKeyBirthday: return TGLocalized(@"Privacy.Birthday");
        case TGPrivacyRuleKeySavedMusic: return TGLocalized(@"Privacy.SavedMusic");
        case TGPrivacyRuleKeyForwards: return TGLocalized(@"Privacy.Forwards");
        case TGPrivacyRuleKeyCalls: return TGLocalized(@"Settings.CallSettings");
        case TGPrivacyRuleKeyVoiceMessages: return TGLocalized(@"Privacy.VoiceMessages");
        default: return TGLocalized(@"Privacy.GroupsAndChannels");
    }
}

+ (NSString *)headerForKey:(TGPrivacyRuleKey)key
{
    switch (key)
    {
        case TGPrivacyRuleKeyPhoneNumber: return TGLocalized(@"PrivacyPhoneNumberSettings.WhoCanSeeMyPhoneNumber");
        case TGPrivacyRuleKeyLastSeen: return TGLocalized(@"PrivacyLastSeenSettings.WhoCanSeeMyTimestamp");
        case TGPrivacyRuleKeyProfilePhoto: return TGLocalized(@"Privacy.ProfilePhoto.WhoCanSeeMyPhoto");
        case TGPrivacyRuleKeyBio: return TGLocalized(@"Privacy.Bio.WhoCanSeeMyBio");
        case TGPrivacyRuleKeyGifts: return TGLocalized(@"Privacy.Gifts.WhoCanSeeMyBio");
        case TGPrivacyRuleKeyBirthday: return TGLocalized(@"Privacy.Birthday.WhoCanSeeMyBio");
        case TGPrivacyRuleKeySavedMusic: return TGLocalized(@"Privacy.SavedMusic.WhoCanSeeMyMusic");
        case TGPrivacyRuleKeyForwards: return TGLocalized(@"Privacy.Forwards.WhoCanForward");
        case TGPrivacyRuleKeyCalls: return TGLocalized(@"Privacy.Calls.WhoCanCallMe");
        case TGPrivacyRuleKeyVoiceMessages: return TGLocalized(@"Privacy.VoiceMessages.WhoCanSend");
        default: return TGLocalized(@"Privacy.GroupsAndChannels.WhoCanAddMe");
    }
}

+ (NSString *)helpForKey:(TGPrivacyRuleKey)key
{
    switch (key)
    {
        case TGPrivacyRuleKeyLastSeen: return TGLocalized(@"PrivacyLastSeenSettings.CustomHelp");
        case TGPrivacyRuleKeyProfilePhoto: return TGLocalized(@"Privacy.ProfilePhoto.CustomHelp");
        case TGPrivacyRuleKeyBio: return TGLocalized(@"Privacy.Bio.CustomHelp");
        case TGPrivacyRuleKeyGifts: return TGLocalized(@"Privacy.Gifts.CustomHelp");
        case TGPrivacyRuleKeyBirthday: return TGLocalized(@"Privacy.Birthday.CustomHelp");
        case TGPrivacyRuleKeySavedMusic: return TGLocalized(@"Privacy.SavedMusic.CustomHelp");
        case TGPrivacyRuleKeyForwards: return TGLocalized(@"Privacy.Forwards.CustomHelp");
        case TGPrivacyRuleKeyCalls: return TGLocalized(@"Privacy.Calls.CustomHelp");
        case TGPrivacyRuleKeyVoiceMessages: return TGLocalized(@"Privacy.VoiceMessages.CustomHelp");
        default: return TGLocalized(@"Privacy.GroupsAndChannels.CustomHelp");
    }
}

+ (NSString *)exceptionsTitleForKey:(TGPrivacyRuleKey)key allowed:(bool)allowed
{
    if (key == TGPrivacyRuleKeyPhoneNumber || key == TGPrivacyRuleKeyLastSeen)
        return allowed ? TGLocalized(@"PrivacyLastSeenSettings.AlwaysShareWith.Title") : TGLocalized(@"PrivacyLastSeenSettings.NeverShareWith.Title");
    return [self exceptionsRowTitleForKey:key allowed:allowed];
}

+ (NSString *)exceptionsRowTitleForKey:(TGPrivacyRuleKey)key allowed:(bool)allowed
{
    switch (key)
    {
        case TGPrivacyRuleKeyPhoneNumber:
        case TGPrivacyRuleKeyLastSeen:
        case TGPrivacyRuleKeyProfilePhoto:
        case TGPrivacyRuleKeyBio:
        case TGPrivacyRuleKeyBirthday:
        case TGPrivacyRuleKeySavedMusic:
            return allowed ? TGLocalized(@"PrivacyLastSeenSettings.AlwaysShareWith") : TGLocalized(@"PrivacyLastSeenSettings.NeverShareWith");
        default:
            return allowed ? TGLocalized(@"Privacy.GroupsAndChannels.AlwaysAllow") : TGLocalized(@"Privacy.GroupsAndChannels.NeverAllow");
    }
}

- (instancetype)initWithKey:(TGPrivacyRuleKey)key rule:(TGPrivacyRule *)rule
{
    self = [super init];
    if (self != nil)
    {
        _key = key;
        _rule = rule;
        _savedRule = rule;
        _disallowedGiftTypes = [[NSMutableSet alloc] init];
        _savedDisallowedGiftTypes = [[NSSet alloc] init];
        _disposables = [[SDisposableSet alloc] init];
        _photoDisposable = [[SMetaDisposable alloc] init];

        self.title = [TGPrivacyRuleController titleForKey:key];
        self.navigationItem.backBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Back") style:UIBarButtonItemStylePlain target:nil action:nil];

        if (key == TGPrivacyRuleKeyForwards)
            [self setupPreviewItem];
        [self applyGlobalSettings:[TGPrivacySignals cachedGlobalSettings]];
        [self applySecondaryRule:[TGPrivacySignals cachedRuleForKey:[self secondaryKey]]];
        [self loadRelatedSettings];
        [self rebuild];
    }
    return self;
}

- (void)dealloc
{
    [self save];
    [_disposables dispose];
    [_photoDisposable dispose];
}

- (bool)hasSecondaryKey
{
    return _key == TGPrivacyRuleKeyPhoneNumber || _key == TGPrivacyRuleKeyCalls;
}

- (TGPrivacyRuleKey)secondaryKey
{
    return _key == TGPrivacyRuleKeyCalls ? TGPrivacyRuleKeyCallsP2P : TGPrivacyRuleKeyAddedByPhone;
}

- (bool)usesGlobalSettings
{
    return _key == TGPrivacyRuleKeyLastSeen || _key == TGPrivacyRuleKeyGifts;
}

- (bool)usesProfile
{
    return _key == TGPrivacyRuleKeyProfilePhoto || _key == TGPrivacyRuleKeyBirthday;
}

- (void)loadRelatedSettings
{
    __weak TGPrivacyRuleController *weakSelf = self;
    if ([self hasSecondaryKey] && _secondaryRule == nil)
    {
        [_disposables add:[[[TGPrivacySignals ruleForKey:[self secondaryKey]] deliverOn:[SQueue mainQueue]] startWithNext:^(TGPrivacyRule *rule)
        {
            __strong TGPrivacyRuleController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            [strongSelf applySecondaryRule:rule];
            [strongSelf rebuild];
        }]];
    }
    if ([self usesGlobalSettings] && _globalSettings == nil)
    {
        [_disposables add:[[[TGPrivacySignals globalSettings] deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *settings)
        {
            __strong TGPrivacyRuleController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            [strongSelf applyGlobalSettings:settings];
            [strongSelf rebuild];
        }]];
    }
    if ([self usesProfile])
        [self loadProfile];
}

- (void)loadProfile
{
    __weak TGPrivacyRuleController *weakSelf = self;
    [_disposables add:[[[TGPrivacySignals selfFullUser] deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *fullUser)
    {
        __strong TGPrivacyRuleController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_profileLoaded = true;
        strongSelf->_hasBirthday = [fullUser field:@"birthday"] != nil;
        [strongSelf applyPublicPhoto:[fullUser field:@"fallback_photo"]];
        [strongSelf rebuild];
    }]];
}

- (void)applyPublicPhoto:(id)photo
{
    _hasPublicPhoto = [photo isKindOfClass:[TLPhoto$photo class]];
    _publicPhotoIsVideo = _hasPublicPhoto && (((TLPhoto$photo *)photo).flags & TGPrivacyPhotoVideoFlag) != 0;
}

- (void)applySecondaryRule:(TGPrivacyRule *)rule
{
    if (rule == nil || ![self hasSecondaryKey])
        return;
    _secondaryRule = _key == TGPrivacyRuleKeyCalls ? [TGPrivacySignals ruleHonoringLocalPeerToPeerMode:rule] : rule;
    _savedSecondaryRule = rule;
}

- (void)applyGlobalSettings:(TGTLDynamicObject *)settings
{
    if (settings == nil || ![self usesGlobalSettings])
        return;
    _globalSettings = settings;
    _hidesReadTime = [settings flag:TGPrivacyHideReadTime];
    _savedHidesReadTime = _hidesReadTime;
    _showsGiftButton = [settings flag:TGPrivacyShowGiftButton];
    _savedShowsGiftButton = _showsGiftButton;
    [_disallowedGiftTypes removeAllObjects];
    TGTLDynamicObject *disallowedGifts = [settings objectField:@"disallowed_gifts"];
    for (NSString *type in TGPrivacyGiftTypes())
    {
        if ([disallowedGifts flag:type])
            [_disallowedGiftTypes addObject:type];
    }
    _savedDisallowedGiftTypes = [_disallowedGiftTypes copy];
}

- (void)viewWillAppear:(BOOL)animated
{
    _openingExceptions = false;
    [super viewWillAppear:animated];
    [_previewItem updateWallpaper];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    if (!_openingExceptions)
        [self save];
}

- (void)save
{
    if (![_rule isEqual:_savedRule])
    {
        _savedRule = _rule;
        [[[TGPrivacySignals setRule:_rule forKey:_key] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
        {
            [TGPrivacyInterface presentSaveError];
        } completed:nil];
    }
    bool updatesPeerToPeer = _key == TGPrivacyRuleKeyCalls;
    bool replacesLocalPeerToPeerMode = updatesPeerToPeer && [TGPrivacySignals hasLocalPeerToPeerMode];
    if (_secondaryRule != nil && (replacesLocalPeerToPeerMode || ![_secondaryRule isEqual:_savedSecondaryRule]))
    {
        _savedSecondaryRule = _secondaryRule;
        [[[TGPrivacySignals setRule:_secondaryRule forKey:[self secondaryKey]] deliverOn:[SQueue mainQueue]] startWithNext:^(__unused id next)
        {
            if (updatesPeerToPeer)
                [TGPrivacySignals resetLocalPeerToPeerMode];
        } error:^(__unused id error)
        {
            [TGPrivacyInterface presentSaveError];
        } completed:nil];
    }
    [self saveGlobalSettings];
}

- (void)saveGlobalSettings
{
    if (_globalSettings == nil)
        return;
    bool readTimeChanged = _hidesReadTime != _savedHidesReadTime;
    bool giftsChanged = _showsGiftButton != _savedShowsGiftButton || ![_disallowedGiftTypes isEqualToSet:_savedDisallowedGiftTypes];
    if (!readTimeChanged && !giftsChanged)
        return;
    bool hidesReadTime = _hidesReadTime;
    NSSet *disallowedGiftTypes = [_disallowedGiftTypes copy];
    bool showsGiftButton = _showsGiftButton && disallowedGiftTypes.count != TGPrivacyGiftTypes().count;
    _savedHidesReadTime = _hidesReadTime;
    _savedShowsGiftButton = _showsGiftButton;
    _savedDisallowedGiftTypes = disallowedGiftTypes;
    [[[TGPrivacySignals updateGlobalSettings:^(NSMutableDictionary *fields)
    {
        if (readTimeChanged)
        {
            [fields removeObjectForKey:TGPrivacyHideReadTime];
            if (hidesReadTime)
                fields[TGPrivacyHideReadTime] = @true;
        }
        if (giftsChanged)
        {
            [fields removeObjectForKey:TGPrivacyShowGiftButton];
            if (showsGiftButton)
                fields[TGPrivacyShowGiftButton] = @true;
            NSMutableDictionary *giftFields = [[NSMutableDictionary alloc] init];
            for (NSString *type in disallowedGiftTypes)
                giftFields[type] = @true;
            fields[@"disallowed_gifts"] = [TGTLDynamicObject objectWithConstructor:@"disallowedGiftsSettings" fields:giftFields];
        }
    }] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        [TGPrivacyInterface presentSaveError];
    } completed:nil];
}

- (bool)hasPremium
{
    return [TGPrivacySignals hasPremium];
}

- (bool)audienceIsLocked
{
    return _key == TGPrivacyRuleKeyVoiceMessages && ![self hasPremium];
}

- (bool)audienceIsDisabled
{
    return _key == TGPrivacyRuleKeyGifts && [_disallowedGiftTypes containsObject:TGPrivacyGiftUnlimited] && [_disallowedGiftTypes containsObject:TGPrivacyGiftLimited] && [_disallowedGiftTypes containsObject:TGPrivacyGiftUnique];
}

- (TGPrivacyAudience)displayedAudience
{
    return [self audienceIsLocked] ? TGPrivacyAudienceEverybody : _rule.audience;
}

- (bool)restrictsSomebody
{
    return _rule.audience != TGPrivacyAudienceEverybody || _rule.disallowedPeerIds.count != 0;
}

- (NSString *)publicLink
{
    NSString *phoneNumber = [TGDatabaseInstance() loadUser:TGTelegraphInstance.clientUserId].phoneNumber;
    NSMutableString *digits = [[NSMutableString alloc] init];
    for (NSUInteger i = 0; i < phoneNumber.length; i++)
    {
        unichar character = [phoneNumber characterAtIndex:i];
        if (character >= '0' && character <= '9')
            [digits appendFormat:@"%C", character];
    }
    return digits.length == 0 ? nil : [@"+" stringByAppendingString:digits];
}

- (TGCommentCollectionItem *)publicLinkComment
{
    NSString *publicLink = [self publicLink];
    if (publicLink == nil)
        return [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"PrivacyPhoneNumberSettings.CustomHelp")];
    TGCommentCollectionItem *item = [[TGCommentCollectionItem alloc] initWithFormattedText:[[NSString alloc] initWithFormat:TGLocalized(@"PrivacyPhoneNumberSettings.CustomPublicLink"), publicLink]];
    item.action = ^
    {
        [[UIPasteboard generalPasteboard] setString:[@"https://t.me/" stringByAppendingString:publicLink]];
        [TGPrivacyInterface presentNotice:TGLocalized(@"Conversation.LinkCopied")];
    };
    return item;
}

- (TGCollectionItem *)itemWithTitle:(NSString *)title checked:(bool)checked action:(SEL)action
{
    TGCheckCollectionItem *item = [[TGCheckCollectionItem alloc] initWithTitle:title action:action];
    item.alignToRight = true;
    item.isChecked = checked;
    item.deselectAutomatically = true;
    return item;
}

- (TGCollectionItem *)audienceItemWithTitle:(NSString *)title audience:(TGPrivacyAudience)audience action:(SEL)action
{
    bool disabled = [self audienceIsDisabled];
    bool locked = [self audienceIsLocked] && audience != TGPrivacyAudienceEverybody;
    if (!locked && !disabled)
        return [self itemWithTitle:title checked:[self displayedAudience] == audience action:action];

    TGVariantCollectionItem *item = [[TGVariantCollectionItem alloc] initWithTitle:title variant:@"" action:locked ? @selector(lockedAudiencePressed) : NULL];
    item.hideArrow = true;
    item.deselectAutomatically = true;
    if (locked)
        item.variantIcon = [TGPrivacyInterface lockIconWithColor:self.presentation.pallete.collectionMenuVariantColor];
    if (disabled)
    {
        item.titleColor = self.presentation.pallete.collectionMenuVariantColor;
        item.enabled = false;
    }
    return item;
}

- (TGCommentCollectionItem *)audienceComment
{
    if (_key == TGPrivacyRuleKeyPhoneNumber)
        return _rule.audience == TGPrivacyAudienceNobody ? nil : [self publicLinkComment];
    if ([self audienceIsLocked])
    {
        TGCommentCollectionItem *item = [[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"Privacy.VoiceMessages.NonPremiumHelp")];
        item.action = ^
        {
            [TGPrivacyInterface openPremiumInformation];
        };
        return item;
    }
    return [[TGCommentCollectionItem alloc] initWithText:[TGPrivacyRuleController helpForKey:_key]];
}

- (NSArray *)exceptionItemsForRule:(TGPrivacyRule *)rule key:(TGPrivacyRuleKey)key allowedAction:(SEL)allowedAction disallowedAction:(SEL)disallowedAction
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"GroupInfo.Permissions.Exceptions")]];
    if (rule.audience != TGPrivacyAudienceNobody)
        [items addObject:[[TGVariantCollectionItem alloc] initWithTitle:[TGPrivacyRuleController exceptionsRowTitleForKey:key allowed:false] variant:[rule disallowedSummary] action:disallowedAction]];
    if (rule.audience != TGPrivacyAudienceEverybody)
        [items addObject:[[TGVariantCollectionItem alloc] initWithTitle:[TGPrivacyRuleController exceptionsRowTitleForKey:key allowed:true] variant:[rule allowedSummary] action:allowedAction]];

    NSString *comment = TGLocalized(@"PrivacyLastSeenSettings.CustomShareSettingsHelp");
    if (key == TGPrivacyRuleKeyProfilePhoto)
    {
        if (rule.audience == TGPrivacyAudienceNobody)
            comment = TGLocalized(@"Privacy.ProfilePhoto.CustomOverrideAddInfo");
        else if (rule.audience == TGPrivacyAudienceContacts)
            comment = TGLocalized(@"Privacy.ProfilePhoto.CustomOverrideBothInfo");
        else
            comment = TGLocalized(@"Privacy.ProfilePhoto.CustomOverrideInfo");
    }
    [items addObject:[[TGCommentCollectionItem alloc] initWithText:comment]];
    return items;
}

- (TGSwitchCollectionItem *)switchItemWithTitle:(NSString *)title isOn:(bool)isOn toggled:(void (^)(TGPrivacyRuleController *controller, bool value))toggled
{
    __weak TGPrivacyRuleController *weakSelf = self;
    TGSwitchCollectionItem *item = [[TGSwitchCollectionItem alloc] initWithTitle:title isOn:isOn];
    item.toggled = ^(bool value, __unused TGSwitchCollectionItem *switchItem)
    {
        __strong TGPrivacyRuleController *strongSelf = weakSelf;
        if (strongSelf != nil)
            toggled(strongSelf, value);
    };
    return item;
}

- (void)rebuild
{
    while (self.menuSections.sections.count != 0)
        [self.menuSections deleteSection:0];

    NSMutableArray *sections = [[NSMutableArray alloc] init];
    if (_key == TGPrivacyRuleKeyBirthday && _profileLoaded && !_hasBirthday)
        [sections addObject:@[[self birthdaySetupItem]]];
    if (_previewItem != nil)
        [sections addObject:[self previewItems]];
    if (_key == TGPrivacyRuleKeyGifts && _globalSettings != nil)
        [sections addObject:[self giftButtonItems]];

    NSMutableArray *audienceItems = [[NSMutableArray alloc] init];
    [audienceItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:[TGPrivacyRuleController headerForKey:_key]]];
    [audienceItems addObject:[self audienceItemWithTitle:TGLocalized(@"PrivacySettings.LastSeenEverybody") audience:TGPrivacyAudienceEverybody action:@selector(everybodyPressed)]];
    [audienceItems addObject:[self audienceItemWithTitle:TGLocalized(@"PrivacySettings.LastSeenContacts") audience:TGPrivacyAudienceContacts action:@selector(contactsPressed)]];
    [audienceItems addObject:[self audienceItemWithTitle:TGLocalized(@"PrivacySettings.LastSeenNobody") audience:TGPrivacyAudienceNobody action:@selector(nobodyPressed)]];
    TGCommentCollectionItem *audienceComment = [self audienceComment];
    if (audienceComment != nil)
        [audienceItems addObject:audienceComment];
    [sections addObject:audienceItems];

    if (_key == TGPrivacyRuleKeyPhoneNumber && _secondaryRule != nil)
        [sections addObject:[self discoveryItems]];
    if (![self audienceIsLocked] && ![self audienceIsDisabled])
        [sections addObject:[self exceptionItemsForRule:_rule key:_key allowedAction:@selector(allowedPressed) disallowedAction:@selector(disallowedPressed)]];
    if (_key == TGPrivacyRuleKeyProfilePhoto && _profileLoaded && [self restrictsSomebody])
        [sections addObject:[self publicPhotoItems]];
    if (_key == TGPrivacyRuleKeyCalls)
        [self addCallSectionsToArray:sections];
    if (_key == TGPrivacyRuleKeyLastSeen && _globalSettings != nil && [self restrictsSomebody])
        [self addReadTimeSectionsToArray:sections];
    if (_key == TGPrivacyRuleKeyGifts && _globalSettings != nil)
        [sections addObject:[self giftTypeItems]];

    for (NSArray *items in sections)
    {
        TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
        if (items == sections[0])
        {
            UIEdgeInsets insets = section.insets;
            insets.top = 32.0f;
            section.insets = insets;
        }
        [self.menuSections addSection:section];
    }
    [self.collectionView reloadData];
}

- (void)setRule:(TGPrivacyRule *)rule
{
    _rule = rule;
    if (_previewItem != nil)
        _previewItem.messages = @[[self previewMessage]];
    [self rebuild];
}

- (void)selectAudience:(TGPrivacyAudience)audience
{
    if (_rule.audience != audience)
        [self setRule:[_rule ruleWithAudience:audience]];
}

- (void)everybodyPressed
{
    if (![self audienceIsLocked])
        [self selectAudience:TGPrivacyAudienceEverybody];
}

- (void)contactsPressed
{
    [self selectAudience:TGPrivacyAudienceContacts];
}

- (void)nobodyPressed
{
    [self selectAudience:TGPrivacyAudienceNobody];
}

- (void)lockedAudiencePressed
{
    [TGPrivacyInterface presentPremiumRequiredWithText:TGLocalized(@"Privacy.Messages.PremiumToast.Text")];
}

- (TGPrivacyPeersCategory)allowedCategory
{
    if (_key == TGPrivacyRuleKeyInvites)
        return TGPrivacyPeersCategoryPremium;
    if (_key == TGPrivacyRuleKeyGifts)
        return TGPrivacyPeersCategoryBots;
    return TGPrivacyPeersCategoryNone;
}

- (void)allowedPressed
{
    _openingExceptions = true;
    TGPrivacyPeersCategory category = [self allowedCategory];
    bool categorySelected = category == TGPrivacyPeersCategoryPremium ? _rule.allowsPremium : (category == TGPrivacyPeersCategoryBots && _rule.allowsBots);
    __weak TGPrivacyRuleController *weakSelf = self;
    [TGPrivacyExceptionsController openFromController:self title:[TGPrivacyRuleController exceptionsTitleForKey:_key allowed:true] peerIds:_rule.allowedPeerIds category:category categorySelected:categorySelected changed:^(NSArray *peerIds, bool selected)
    {
        __strong TGPrivacyRuleController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        bool allowsPremium = category == TGPrivacyPeersCategoryPremium ? selected : strongSelf->_rule.allowsPremium;
        bool allowsBots = category == TGPrivacyPeersCategoryBots ? selected : strongSelf->_rule.allowsBots;
        [strongSelf setRule:[strongSelf->_rule ruleWithAllowedPeerIds:peerIds allowsPremium:allowsPremium allowsBots:allowsBots]];
    }];
}

- (void)disallowedPressed
{
    _openingExceptions = true;
    __weak TGPrivacyRuleController *weakSelf = self;
    [TGPrivacyExceptionsController openFromController:self title:[TGPrivacyRuleController exceptionsTitleForKey:_key allowed:false] peerIds:_rule.disallowedPeerIds category:TGPrivacyPeersCategoryNone categorySelected:false changed:^(NSArray *peerIds, __unused bool selected)
    {
        __strong TGPrivacyRuleController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf setRule:[strongSelf->_rule ruleWithDisallowedPeerIds:peerIds]];
    }];
}

#pragma mark - Phone number

- (NSArray *)discoveryItems
{
    bool everybody = _secondaryRule.audience == TGPrivacyAudienceEverybody;
    TGCommentCollectionItem *comment = everybody ? [self publicLinkComment] : [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"PrivacyPhoneNumberSettings.CustomDisabledHelp")];
    return @[
        [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"PrivacyPhoneNumberSettings.DiscoveryHeader")],
        [self itemWithTitle:TGLocalized(@"PrivacySettings.LastSeenEverybody") checked:everybody action:@selector(discoveryEverybodyPressed)],
        [self itemWithTitle:TGLocalized(@"PrivacySettings.LastSeenContacts") checked:!everybody action:@selector(discoveryContactsPressed)],
        comment
    ];
}

- (void)discoveryEverybodyPressed
{
    [self selectSecondaryAudience:TGPrivacyAudienceEverybody];
}

- (void)discoveryContactsPressed
{
    [self selectSecondaryAudience:TGPrivacyAudienceContacts];
}

- (void)selectSecondaryAudience:(TGPrivacyAudience)audience
{
    if (_secondaryRule == nil || _secondaryRule.audience == audience)
        return;
    _secondaryRule = [_secondaryRule ruleWithAudience:audience];
    [self rebuild];
}

#pragma mark - Calls

- (void)addCallSectionsToArray:(NSMutableArray *)sections
{
    if (_secondaryRule != nil)
    {
        [sections addObject:@[
            [[TGHeaderCollectionItem alloc] initWithTitle:[TGLocalized(@"Privacy.Calls.P2P") uppercaseString]],
            [self itemWithTitle:TGLocalized(@"Privacy.Calls.P2PAlways") checked:_secondaryRule.audience == TGPrivacyAudienceEverybody action:@selector(peerToPeerAlwaysPressed)],
            [self itemWithTitle:TGLocalized(@"Privacy.Calls.P2PContacts") checked:_secondaryRule.audience == TGPrivacyAudienceContacts action:@selector(peerToPeerContactsPressed)],
            [self itemWithTitle:TGLocalized(@"Privacy.Calls.P2PNever") checked:_secondaryRule.audience == TGPrivacyAudienceNobody action:@selector(peerToPeerNeverPressed)],
            [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"Privacy.Calls.P2PHelp")]
        ]];
        [sections addObject:[self exceptionItemsForRule:_secondaryRule key:TGPrivacyRuleKeyCallsP2P allowedAction:@selector(peerToPeerAllowedPressed) disallowedAction:@selector(peerToPeerDisallowedPressed)]];
    }
    if ([TGCallKitAdapter callKitAvailable])
    {
        TGSwitchCollectionItem *integrationItem = [self switchItemWithTitle:TGLocalized(@"Privacy.Calls.Integration") isOn:!TGAppDelegateInstance.callsDisableCallKit toggled:^(__unused TGPrivacyRuleController *controller, bool value)
        {
            TGAppDelegateInstance.callsDisableCallKit = !value;
            [TGAppDelegateInstance saveSettings];
        }];
        [sections addObject:@[integrationItem, [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"Privacy.Calls.IntegrationHelp")]]];
    }
}

- (void)peerToPeerAlwaysPressed
{
    [self selectSecondaryAudience:TGPrivacyAudienceEverybody];
}

- (void)peerToPeerContactsPressed
{
    [self selectSecondaryAudience:TGPrivacyAudienceContacts];
}

- (void)peerToPeerNeverPressed
{
    [self selectSecondaryAudience:TGPrivacyAudienceNobody];
}

- (void)openPeerToPeerExceptionsAllowed:(bool)allowed
{
    _openingExceptions = true;
    __weak TGPrivacyRuleController *weakSelf = self;
    [TGPrivacyExceptionsController openFromController:self title:[TGPrivacyRuleController exceptionsTitleForKey:TGPrivacyRuleKeyCallsP2P allowed:allowed] peerIds:allowed ? _secondaryRule.allowedPeerIds : _secondaryRule.disallowedPeerIds category:TGPrivacyPeersCategoryNone categorySelected:false changed:^(NSArray *peerIds, __unused bool selected)
    {
        __strong TGPrivacyRuleController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        TGPrivacyRule *rule = strongSelf->_secondaryRule;
        strongSelf->_secondaryRule = allowed ? [rule ruleWithAllowedPeerIds:peerIds allowsPremium:rule.allowsPremium allowsBots:rule.allowsBots] : [rule ruleWithDisallowedPeerIds:peerIds];
        [strongSelf rebuild];
    }];
}

- (void)peerToPeerAllowedPressed
{
    [self openPeerToPeerExceptionsAllowed:true];
}

- (void)peerToPeerDisallowedPressed
{
    [self openPeerToPeerExceptionsAllowed:false];
}

#pragma mark - Last seen

- (void)addReadTimeSectionsToArray:(NSMutableArray *)sections
{
    TGSwitchCollectionItem *readTimeItem = [self switchItemWithTitle:TGLocalized(@"Settings.Privacy.ReadTime") isOn:_hidesReadTime toggled:^(TGPrivacyRuleController *controller, bool value)
    {
        controller->_hidesReadTime = value;
    }];
    [sections addObject:@[readTimeItem, [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"Settings.Privacy.ReadTimeFooter")]]];

    bool hasPremium = [self hasPremium];
    TGButtonCollectionItem *premiumItem = [[TGButtonCollectionItem alloc] initWithTitle:hasPremium ? TGLocalized(@"Settings.Privacy.ReadTimePremiumActive") : TGLocalized(@"Settings.Privacy.ReadTimePremium") action:@selector(premiumPressed)];
    premiumItem.deselectAutomatically = true;
    NSString *premiumComment = hasPremium ? TGLocalized(@"Settings.Privacy.ReadTimePremiumActiveFooter") : TGLocalized(@"Settings.Privacy.ReadTimePremiumFooter");
    [sections addObject:@[premiumItem, [[TGCommentCollectionItem alloc] initWithText:premiumComment]]];
}

- (void)premiumPressed
{
    [TGPrivacyInterface openPremiumInformation];
}

#pragma mark - Gifts

- (NSArray *)giftButtonItems
{
    TGSwitchCollectionItem *item = [self switchItemWithTitle:TGLocalized(@"Privacy.Gifts.ShowGiftButton") isOn:_showsGiftButton && _disallowedGiftTypes.count != TGPrivacyGiftTypes().count toggled:^(TGPrivacyRuleController *controller, bool value)
    {
        controller->_showsGiftButton = value;
    }];
    item.isEnabled = _disallowedGiftTypes.count != TGPrivacyGiftTypes().count;
    [self lockGiftSwitch:item];
    return @[item, [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"Privacy.Gifts.ShowGiftButtonInfo")]];
}

- (void)lockGiftSwitch:(TGSwitchCollectionItem *)item
{
    if ([self hasPremium])
        return;
    item.isRestricted = true;
    item.restrictedPressed = ^(__unused TGSwitchCollectionItem *switchItem)
    {
        [TGPrivacyInterface presentPremiumRequiredWithText:TGLocalized(@"Privacy.Gifts.PremiumToast.Text")];
    };
}

- (NSArray *)giftTypeItems
{
    NSDictionary *titles = @{
        TGPrivacyGiftUnlimited: TGLocalized(@"Privacy.Gifts.AcceptedTypes.Unlimited"),
        TGPrivacyGiftLimited: TGLocalized(@"Privacy.Gifts.AcceptedTypes.Limited"),
        TGPrivacyGiftUnique: TGLocalized(@"Privacy.Gifts.AcceptedTypes.Unique"),
        TGPrivacyGiftChannel: TGLocalized(@"Privacy.Gifts.AcceptedTypes.Channel"),
        TGPrivacyGiftPremium: TGLocalized(@"Privacy.Gifts.AcceptedTypes.Premium")
    };
    NSMutableArray *items = [[NSMutableArray alloc] init];
    [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"Privacy.Gifts.AcceptedTypes")]];
    for (NSString *type in TGPrivacyGiftTypes())
    {
        TGSwitchCollectionItem *item = [self switchItemWithTitle:titles[type] isOn:![_disallowedGiftTypes containsObject:type] toggled:^(TGPrivacyRuleController *controller, bool value)
        {
            [controller setGiftType:type accepted:value];
        }];
        [self lockGiftSwitch:item];
        [items addObject:item];
    }
    [items addObject:[[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"Privacy.Gifts.AcceptedTypes.Info")]];
    return items;
}

- (void)setGiftType:(NSString *)type accepted:(bool)accepted
{
    bool audienceWasDisabled = [self audienceIsDisabled];
    bool everythingWasDisallowed = _disallowedGiftTypes.count == TGPrivacyGiftTypes().count;
    if (accepted)
        [_disallowedGiftTypes removeObject:type];
    else
        [_disallowedGiftTypes addObject:type];
    bool everythingIsDisallowed = _disallowedGiftTypes.count == TGPrivacyGiftTypes().count;
    if (audienceWasDisabled != [self audienceIsDisabled] || everythingWasDisallowed != everythingIsDisallowed)
        [self rebuild];
}

#pragma mark - Forwards

- (void)setupPreviewItem
{
    __weak TGPrivacyRuleController *weakSelf = self;
    _previewItem = [[TGAppearancePreviewCollectionItem alloc] init];
    _previewItem.heightChanged = ^
    {
        __strong TGPrivacyRuleController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf.collectionLayout invalidateLayout];
    };
    _previewItem.messages = @[[self previewMessage]];
}

- (TGMessage *)previewMessage
{
    TGForwardedMessageMediaAttachment *forward = [[TGForwardedMessageMediaAttachment alloc] init];
    forward.forwardName = [TGDatabaseInstance() loadUser:TGTelegraphInstance.clientUserId].displayName;
    forward.forwardDate = 60 * (60 * 18 + 20);

    TGMessage *message = [[TGMessage alloc] init];
    message.mid = 1;
    message.fromUid = 1;
    message.text = TGLocalized(@"Privacy.Forwards.PreviewMessageText");
    message.date = 60 * (60 * 18 + 20);
    message.mediaAttachments = @[forward];
    return message;
}

- (NSArray *)previewItems
{
    NSString *comment = TGLocalized(@"Privacy.Forwards.NeverLink");
    if (_rule.audience == TGPrivacyAudienceEverybody)
        comment = TGLocalized(@"Privacy.Forwards.AlwaysLink");
    else if (_rule.audience == TGPrivacyAudienceContacts)
        comment = TGLocalized(@"Privacy.Forwards.LinkIfAllowed");
    return @[
        [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"Privacy.Forwards.Preview")],
        _previewItem,
        [[TGCommentCollectionItem alloc] initWithText:comment]
    ];
}

#pragma mark - Birthday

- (TGCommentCollectionItem *)birthdaySetupItem
{
    __weak TGPrivacyRuleController *weakSelf = self;
    TGCommentCollectionItem *item = [[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"Privacy.Birthday.Setup")];
    item.action = ^
    {
        [TGBirthdayPicker presentWithCompletion:^(int32_t day, int32_t month, int32_t year)
        {
            __strong TGPrivacyRuleController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf saveBirthdayWithDay:day month:month year:year];
        }];
    };
    return item;
}

- (void)saveBirthdayWithDay:(int32_t)day month:(int32_t)month year:(int32_t)year
{
    __weak TGPrivacyRuleController *weakSelf = self;
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.2];
    [_disposables add:[[[TGPrivacySignals setBirthdayWithDay:day month:month year:year] deliverOn:[SQueue mainQueue]] startWithNext:^(__unused id next)
    {
        [progressWindow dismissWithSuccess];
        __strong TGPrivacyRuleController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_hasBirthday = true;
        [strongSelf rebuild];
    } error:^(__unused id error)
    {
        [progressWindow dismiss:true];
        [TGPrivacyInterface presentSaveError];
    } completed:nil]];
}

#pragma mark - Public photo

- (NSString *)removePublicPhotoTitle
{
    return _publicPhotoIsVideo ? TGLocalized(@"Privacy.ProfilePhoto.RemovePublicVideo") : TGLocalized(@"Privacy.ProfilePhoto.RemovePublicPhoto");
}

- (NSArray *)publicPhotoItems
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    _publicPhotoItem = [[TGButtonCollectionItem alloc] initWithTitle:_hasPublicPhoto ? TGLocalized(@"Privacy.ProfilePhoto.UpdatePublicPhoto") : TGLocalized(@"Privacy.ProfilePhoto.SetPublicPhoto") action:@selector(choosePublicPhotoPressed)];
    _publicPhotoItem.deselectAutomatically = true;
    _publicPhotoItem.enabled = !_updatingPublicPhoto;
    [items addObject:_publicPhotoItem];
    if (_hasPublicPhoto)
    {
        TGButtonCollectionItem *removeItem = [[TGButtonCollectionItem alloc] initWithTitle:[self removePublicPhotoTitle] action:@selector(removePublicPhotoPressed)];
        removeItem.titleColor = self.presentation.pallete.collectionMenuDestructiveColor;
        removeItem.deselectAutomatically = true;
        removeItem.enabled = !_updatingPublicPhoto;
        [items addObject:removeItem];
    }
    [items addObject:[[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"Privacy.ProfilePhoto.PublicPhotoInfo")]];
    return items;
}

- (CGRect)publicPhotoSourceRect
{
    UIView *itemView = (UIView *)[_publicPhotoItem boundView];
    return itemView == nil ? CGRectZero : [itemView convertRect:itemView.bounds toView:self.view];
}

- (void)choosePublicPhotoPressed
{
    if (_updatingPublicPhoto)
        return;
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.ChoosePhoto") action:@"photo"]];
    if ([TGProfileVideoPicker isAvailableForSource:UIImagePickerControllerSourceTypePhotoLibrary])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Message.Video") action:@"video"]];
    if ([TGProfileVideoPicker isAvailableForSource:UIImagePickerControllerSourceTypeCamera])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"VoiceOver.Camera.RecordVideo") action:@"record"]];
    if (actions.count == 1)
    {
        [self choosePublicPhoto];
        return;
    }
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    TGCustomActionSheet *actionSheet = [[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(TGPrivacyRuleController *target, NSString *action)
    {
        if ([action isEqualToString:@"photo"])
            [target choosePublicPhoto];
        else if ([action isEqualToString:@"video"])
            [target choosePublicVideoFromSource:UIImagePickerControllerSourceTypePhotoLibrary];
        else if ([action isEqualToString:@"record"])
            [target choosePublicVideoFromSource:UIImagePickerControllerSourceTypeCamera];
    } target:self];
    if (TGIsPad())
        [actionSheet showFromRect:[self publicPhotoSourceRect] inView:self.view animated:true];
    else
        [actionSheet showInView:self.view];
}

- (void)choosePublicVideoFromSource:(UIImagePickerControllerSourceType)source
{
    __weak TGPrivacyRuleController *weakSelf = self;
    [TGProfileVideoPicker presentFromController:self source:source sourceRect:[self publicPhotoSourceRect] completion:^(AVAsset *asset, TGVideoEditAdjustments *adjustments)
    {
        [weakSelf updatePublicPhotoWithSignal:[TGPrivacySignals setPublicVideoWithAsset:asset adjustments:adjustments] hasPhoto:true isVideo:true];
    }];
}

- (void)choosePublicPhoto
{
    __weak TGPrivacyRuleController *weakSelf = self;
    _avatarMixin = [[TGMediaAvatarMenuMixin alloc] initWithContext:[TGLegacyComponentsContext shared] parentController:self hasDeleteButton:false personalPhoto:true saveEditedPhotos:TGAppDelegateInstance.saveEditedPhotos saveCapturedMedia:TGAppDelegateInstance.saveCapturedMedia];
    _avatarMixin.didFinishWithImage = ^(UIImage *image)
    {
        __strong TGPrivacyRuleController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_avatarMixin = nil;
        [strongSelf uploadPublicPhoto:image];
    };
    _avatarMixin.didDismiss = ^
    {
        __strong TGPrivacyRuleController *strongSelf = weakSelf;
        if (strongSelf != nil)
            strongSelf->_avatarMixin = nil;
    };
    _avatarMixin.sourceRect = ^CGRect
    {
        __strong TGPrivacyRuleController *strongSelf = weakSelf;
        return strongSelf == nil ? CGRectZero : [strongSelf publicPhotoSourceRect];
    };
    [_avatarMixin present];
}

- (void)uploadPublicPhoto:(UIImage *)image
{
    if (image == nil)
        return;
    if (MIN(image.size.width, image.size.height) < TGPrivacyPublicPhotoMinimumSide)
        image = TGScaleImageToPixelSize(image, CGSizeMake(TGPrivacyPublicPhotoMinimumSide, TGPrivacyPublicPhotoMinimumSide));
    NSData *imageData = UIImageJPEGRepresentation(image, TGPrivacyPublicPhotoQuality);
    if (imageData != nil)
        [self updatePublicPhotoWithSignal:[TGPrivacySignals setPublicPhotoWithImageData:imageData] hasPhoto:true isVideo:false];
}

- (void)removePublicPhotoPressed
{
    if (_updatingPublicPhoto)
        return;
    __weak TGPrivacyRuleController *weakSelf = self;
    [TGPrivacyInterface confirmWithTitle:nil text:[self removePublicPhotoTitle] action:TGLocalized(@"Common.Delete") destructive:true completion:^
    {
        __strong TGPrivacyRuleController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf updatePublicPhotoWithSignal:[TGPrivacySignals removePublicPhoto] hasPhoto:false isVideo:false];
    }];
}

- (void)updatePublicPhotoWithSignal:(SSignal *)signal hasPhoto:(bool)hasPhoto isVideo:(bool)isVideo
{
    __weak TGPrivacyRuleController *weakSelf = self;
    _updatingPublicPhoto = true;
    [self rebuild];
    [_photoDisposable setDisposable:[[signal deliverOn:[SQueue mainQueue]] startWithNext:^(__unused id next)
    {
        __strong TGPrivacyRuleController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_updatingPublicPhoto = false;
        strongSelf->_hasPublicPhoto = hasPhoto;
        strongSelf->_publicPhotoIsVideo = isVideo;
        [strongSelf rebuild];
        if (hasPhoto)
            [TGPrivacyInterface presentNotice:isVideo ? TGLocalized(@"Privacy.ProfilePhoto.PublicVideoSuccess") : TGLocalized(@"Privacy.ProfilePhoto.PublicPhotoSuccess")];
    } error:^(__unused id error)
    {
        __strong TGPrivacyRuleController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_updatingPublicPhoto = false;
        [strongSelf rebuild];
        [TGPrivacyInterface presentSaveError];
    } completed:nil]];
}

@end
