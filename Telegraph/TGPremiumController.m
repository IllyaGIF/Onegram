#import "TGPremiumController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGAppConfiguration.h"
#import "TGApplication.h"
#import "TGPremiumOption.h"
#import "TGPrivacySignals.h"
#import "TGTLDynamic.h"

#import "TGButtonCollectionItem.h"
#import "TGCheckCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGHeaderCollectionItem.h"

static const CGFloat TGPremiumTopInset = 32.0f;
static const NSUInteger TGPremiumMinimumPerkCount = 4;

static NSDictionary *TGPremiumPerkTitleKeys(void)
{
    return @{
        @"double_limits": @"Premium.DoubledLimits",
        @"more_upload": @"Premium.UploadSize",
        @"faster_download": @"Premium.FasterSpeed",
        @"voice_to_text": @"Premium.VoiceToText",
        @"no_ads": @"Premium.NoAds",
        @"infinite_reactions": @"Premium.InfiniteReactions",
        @"premium_stickers": @"Premium.Stickers",
        @"advanced_chat_management": @"Premium.ChatManagement",
        @"profile_badge": @"Premium.Badge",
        @"animated_userpics": @"Premium.Avatar",
        @"app_icons": @"Premium.AppIcon",
        @"animated_emoji": @"Premium.AnimatedEmoji",
        @"emoji_status": @"Premium.EmojiStatus",
        @"translations": @"Premium.Translation",
        @"stories": @"Premium.Stories",
        @"peer_colors": @"Premium.Colors",
        @"wallpapers": @"Premium.Wallpapers",
        @"saved_tags": @"Premium.MessageTags",
        @"last_seen": @"Premium.LastSeen",
        @"message_privacy": @"Premium.MessagePrivacy",
        @"folder_tags": @"Premium.FolderTags",
        @"business": @"Premium.Business",
        @"effects": @"Premium.MessageEffects",
        @"todo": @"Premium.Todo",
        @"pm_noforwards": @"Premium.CopyProtection",
        @"ai_compose": @"Premium.AiTools",
        @"rich_formatting": @"Premium.RichText"
    };
}

static NSArray *TGPremiumDefaultPerks(void)
{
    return @[@"stories", @"ai_compose", @"rich_formatting", @"more_upload", @"double_limits", @"last_seen", @"voice_to_text", @"faster_download", @"pm_noforwards", @"translations", @"todo", @"animated_emoji", @"emoji_status", @"effects", @"saved_tags", @"peer_colors", @"wallpapers", @"profile_badge", @"message_privacy", @"advanced_chat_management", @"no_ads", @"app_icons", @"infinite_reactions", @"animated_userpics", @"premium_stickers", @"business"];
}

@interface TGPremiumController ()
{
    NSArray *_options;
    TGPremiumOption *_selectedOption;
    NSString *_statusText;
    NSString *_noticeText;
    SMetaDisposable *_promoDisposable;
}

@end

@implementation TGPremiumController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _promoDisposable = [[SMetaDisposable alloc] init];
        self.title = TGLocalized(@"Premium.Title");
        self.navigationItem.backBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Back") style:UIBarButtonItemStylePlain target:nil action:nil];
        _noticeText = TGLocalized(@"Channel.NotificationLoading");
        [self rebuild];
    }
    return self;
}

- (void)dealloc
{
    [_promoDisposable dispose];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self loadPromo];
}

+ (bool)purchaseBlocked
{
    return TGAppConfigurationBool([TGAppConfiguration currentConfiguration], @"premium_purchase_blocked", false);
}

- (void)loadPromo
{
    __weak TGPremiumController *weakSelf = self;
    [_promoDisposable setDisposable:[[[TGTLDynamicRpc requestSignalWithMethod:@"help.getPremiumPromo" parameters:@{}] deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *promo)
    {
        [weakSelf applyPromo:promo];
    } error:^(__unused id error)
    {
        [weakSelf promoFailed];
    } completed:nil]];
}

- (void)applyPromo:(TGTLDynamicObject *)promo
{
    if (![promo isKindOfClass:[TGTLDynamicObject class]])
    {
        [self promoFailed];
        return;
    }
    NSMutableArray *options = [[NSMutableArray alloc] init];
    for (TGTLDynamicObject *serverOption in [promo arrayField:@"period_options"])
        [options addObject:[[TGPremiumOption alloc] initWithServerOption:serverOption]];
    [options sortUsingComparator:^NSComparisonResult(TGPremiumOption *first, TGPremiumOption *second)
    {
        return [@(second.months) compare:@(first.months)];
    }];
    int32_t selectedMonths = _selectedOption.months;
    _options = options;
    _statusText = [promo stringField:@"status_text"];
    _noticeText = nil;
    _selectedOption = nil;
    for (TGPremiumOption *option in options)
    {
        if ([self canSelectOption:option] && (_selectedOption == nil || option.months == selectedMonths))
            _selectedOption = option;
    }
    [self rebuild];
}

- (void)promoFailed
{
    if (_options != nil)
        return;
    _noticeText = TGLocalized(@"Premium.Purchase.ErrorNetwork");
    [self rebuild];
}

- (TGPremiumOption *)currentOption
{
    for (TGPremiumOption *option in _options)
    {
        if (option.isCurrent)
            return option;
    }
    return nil;
}

- (bool)canSelectOption:(TGPremiumOption *)option
{
    return option.purchaseUrl.length != 0 && option.months > [self currentOption].months;
}

- (bool)offersPurchase
{
    return _selectedOption != nil && ![TGPremiumController purchaseBlocked] && (![TGPrivacySignals hasPremium] || [self currentOption] != nil);
}

#pragma mark - Interface

- (void)rebuild
{
    while (self.menuSections.sections.count != 0)
        [self.menuSections deleteSection:0];

    NSString *description = [TGPrivacySignals hasPremium] ? TGLocalized(@"Premium.SubscribedDescription") : TGLocalized(@"Premium.Description");
    if ([TGPrivacySignals hasPremium] && [self offersPurchase])
        description = TGLocalized(@"Premium.UpgradeDescription");
    TGCollectionMenuSection *descriptionSection = [[TGCollectionMenuSection alloc] initWithItems:@[[[TGCommentCollectionItem alloc] initWithFormattedText:description]]];
    UIEdgeInsets insets = descriptionSection.insets;
    insets.top = TGPremiumTopInset;
    descriptionSection.insets = insets;
    [self.menuSections addSection:descriptionSection];

    if (_noticeText != nil)
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[[[TGCommentCollectionItem alloc] initWithText:_noticeText]]]];
    else if ([self offersPurchase])
        [self addPurchaseSections];

    NSMutableArray *perkItems = [[NSMutableArray alloc] init];
    [perkItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"Premium.WhatsIncluded")]];
    for (NSString *perk in [TGPremiumController perks])
        [perkItems addObject:[TGPremiumController itemForPerk:perk]];
    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:perkItems]];

    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[
        [[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"Premium.AboutTitle")],
        [[TGCommentCollectionItem alloc] initWithFormattedText:TGLocalized(@"Premium.AboutText")]
    ]]];
    if (_statusText.length != 0)
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[[[TGCommentCollectionItem alloc] initWithText:_statusText]]]];

    [self.collectionView reloadData];
}

- (void)addPurchaseSections
{
    TGPremiumOption *shortestOption = _options.lastObject;
    NSMutableArray *optionItems = [[NSMutableArray alloc] init];
    for (TGPremiumOption *option in _options)
        [optionItems addObject:[self itemForOption:option shortestOption:shortestOption]];
    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:optionItems]];

    TGButtonCollectionItem *purchaseItem = [[TGButtonCollectionItem alloc] initWithTitle:[_selectedOption purchaseTitleForUpgrade:[self currentOption] != nil] action:@selector(purchasePressed)];
    purchaseItem.deselectAutomatically = true;
    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[purchaseItem]]];
}

- (TGCheckCollectionItem *)itemForOption:(TGPremiumOption *)option shortestOption:(TGPremiumOption *)shortestOption
{
    int32_t discount = [option discountPercentComparedToOption:shortestOption];
    NSString *name = discount == 0 ? [option title] : [[option title] stringByAppendingFormat:@" −%d%%", discount];
    NSString *details = option.isCurrent ? TGLocalized(@"Premium.CurrentPlan") : [option monthlyPrice];
    TGCheckCollectionItem *item = [[TGCheckCollectionItem alloc] initWithTitle:[[NSString alloc] initWithFormat:@"%@ • %@", name, details] action:@selector(optionPressed:)];
    item.alignToRight = true;
    item.deselectAutomatically = true;
    item.isChecked = option == _selectedOption;
    item.selectable = [self canSelectOption:option];
    item.userInfo = option;
    return item;
}

- (void)optionPressed:(TGCheckCollectionItem *)item
{
    _selectedOption = item.userInfo;
    [self rebuild];
}

- (void)purchasePressed
{
    [(TGApplication *)[UIApplication sharedApplication] openURL:[NSURL URLWithString:_selectedOption.purchaseUrl] forceNative:false];
}

#pragma mark - Perks

+ (NSArray *)perks
{
    NSArray *order = [TGAppConfiguration currentConfiguration][@"premium_promo_order"];
    if (![order isKindOfClass:[NSArray class]])
        return TGPremiumDefaultPerks();
    NSDictionary *titleKeys = TGPremiumPerkTitleKeys();
    NSMutableArray *perks = [[NSMutableArray alloc] init];
    for (NSString *perk in order)
    {
        if (titleKeys[perk] != nil && ![perks containsObject:perk])
            [perks addObject:perk];
    }
    return perks.count < TGPremiumMinimumPerkCount ? TGPremiumDefaultPerks() : perks;
}

+ (TGCommentCollectionItem *)itemForPerk:(NSString *)perk
{
    NSString *titleKey = TGPremiumPerkTitleKeys()[perk];
    NSString *infoKey = [titleKey stringByAppendingString:@"Info"];
    return [[TGCommentCollectionItem alloc] initWithFormattedText:[[NSString alloc] initWithFormat:@"**%@**\n%@", TGLocalized(titleKey), TGLocalized(infoKey)]];
}

@end
