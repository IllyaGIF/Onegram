#import "TGMessagesPrivacyController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"
#import "TGTLDynamic.h"
#import "TGAppConfiguration.h"
#import "TGPrivacySignals.h"
#import "TGPrivacyInterface.h"
#import "TGPrivacyExceptionsController.h"
#import "TGPaidMessagesSignals.h"
#import "TGPaidMessagesSettingsController.h"
#import "TGPaidMessagesFreeLinkMenu.h"

#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGCheckCollectionItem.h"
#import "TGVariantCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGOnegramSliderCollectionItem.h"

static NSString *const TGMessagesPrivacyPremiumField = @"new_noncontact_peers_require_premium";
static NSString *const TGMessagesPrivacyStarsField = @"noncontact_peers_paid_stars";
static const int64_t TGMessagesPrivacyDefaultPrice = 400;
static const double TGMessagesPrivacyDefaultUsdRate = 1200.0;

typedef enum {
    TGMessagesPrivacyEverybody = 0,
    TGMessagesPrivacyContactsAndPremium = 1,
    TGMessagesPrivacyPaid = 2
} TGMessagesPrivacyMode;

@interface TGMessagesPrivacyController ()
{
    TGMessagesPrivacyMode _mode;
    TGMessagesPrivacyMode _savedMode;
    int64_t _stars;
    int64_t _savedStars;
    bool _openingExceptions;
    NSArray *_priceSteps;
    TGPrivacyRule *_exceptions;

    TGOnegramSliderCollectionItem *_priceItem;
    TGCommentCollectionItem *_priceCommentItem;
    TGButtonCollectionItem *_freeLinkItem;
    TGPaidMessagesFreeLinkMenu *_freeLinkMenu;
    SMetaDisposable *_exceptionsDisposable;
}

@end

@implementation TGMessagesPrivacyController

+ (TGMessagesPrivacyMode)modeForGlobalSettings:(TGTLDynamicObject *)settings
{
    if ([settings int64Field:TGMessagesPrivacyStarsField] > 0)
        return TGMessagesPrivacyPaid;
    return [settings flag:TGMessagesPrivacyPremiumField] ? TGMessagesPrivacyContactsAndPremium : TGMessagesPrivacyEverybody;
}

+ (bool)canRestrict
{
    return [TGPrivacySignals hasPremium] || TGAppConfigurationBool([TGAppConfiguration currentConfiguration], @"new_noncontact_peers_require_premium_without_ownpremium", false);
}

+ (NSString *)summaryForGlobalSettings:(TGTLDynamicObject *)settings
{
    TGMessagesPrivacyMode mode = [self modeForGlobalSettings:settings];
    if (mode == TGMessagesPrivacyEverybody || ![self canRestrict])
        return TGLocalized(@"Settings.Privacy.Messages.ValueEveryone");
    return mode == TGMessagesPrivacyPaid ? TGLocalized(@"Settings.Privacy.Messages.ValuePaid") : TGLocalized(@"Settings.Privacy.Messages.ValueContactsAndPremium");
}

- (instancetype)initWithGlobalSettings:(TGTLDynamicObject *)settings
{
    self = [super init];
    if (self != nil)
    {
        self.title = TGLocalized(@"Privacy.Messages.Title");
        self.navigationItem.backBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Back") style:UIBarButtonItemStylePlain target:nil action:nil];

        _exceptionsDisposable = [[SMetaDisposable alloc] init];
        _mode = [TGMessagesPrivacyController canRestrict] ? [TGMessagesPrivacyController modeForGlobalSettings:settings] : TGMessagesPrivacyEverybody;
        _savedMode = _mode;
        int64_t maximumPrice = MAX((int64_t)1, [TGPaidMessagesSignals maxStarsPerMessage]);
        int64_t savedPrice = [settings int64Field:TGMessagesPrivacyStarsField];
        _savedStars = savedPrice;
        _stars = MIN(savedPrice > 0 ? savedPrice : TGMessagesPrivacyDefaultPrice, maximumPrice);
        _priceSteps = TGPaidMessagesPriceSteps(maximumPrice, false, _stars);

        [self setupPriceItems];
        [self loadExceptions];
        [self rebuild];
    }
    return self;
}

- (void)dealloc
{
    [_exceptionsDisposable dispose];
    [self save];
}

- (bool)hasPremium
{
    return [TGPrivacySignals hasPremium];
}

- (void)setupPriceItems
{
    __weak TGMessagesPrivacyController *weakSelf = self;
    NSUInteger index = [_priceSteps indexOfObject:@(_stars)];
    _priceItem = [[TGOnegramSliderCollectionItem alloc] initWithTitle:TGLocalized(@"PaidMessages.Settings.Price") minimumValue:0 maximumValue:(NSInteger)_priceSteps.count - 1 value:index == NSNotFound ? 0 : (NSInteger)index];
    _priceItem.valueFormatter = ^NSString *(NSInteger value)
    {
        __strong TGMessagesPrivacyController *strongSelf = weakSelf;
        return strongSelf == nil ? @"" : [TGPaidMessagesSignals starsString:[strongSelf priceAtIndex:value]];
    };
    void (^updatePrice)(NSInteger) = ^(NSInteger value)
    {
        __strong TGMessagesPrivacyController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_stars = [strongSelf priceAtIndex:value];
        [strongSelf updatePriceComment];
    };
    _priceItem.valueChanged = updatePrice;
    _priceItem.valueCommitted = updatePrice;
    _priceCommentItem = [[TGCommentCollectionItem alloc] initWithText:@""];
    [self updatePriceComment];
}

- (int64_t)priceAtIndex:(NSInteger)index
{
    NSInteger clamped = MAX((NSInteger)0, MIN(index, (NSInteger)_priceSteps.count - 1));
    return [_priceSteps[(NSUInteger)clamped] longLongValue];
}

- (void)updatePriceComment
{
    int32_t permille = [TGPaidMessagesSignals commissionPermille];
    double centsPerThousand = TGAppConfigurationDouble([TGAppConfiguration currentConfiguration], @"stars_usd_withdraw_rate_x1000", TGMessagesPrivacyDefaultUsdRate);
    double dollars = _stars * centsPerThousand / 1000.0 / 100.0;
    NSString *price = [[NSString alloc] initWithFormat:@"~$%.2f", dollars];
    _priceCommentItem.text = [[NSString alloc] initWithFormat:TGLocalized(@"Privacy.Messages.MessagePriceInfo"), [[NSString alloc] initWithFormat:@"%d", (int)(permille / 10)], price];
}

- (void)loadExceptions
{
    _exceptions = [TGPrivacySignals cachedRuleForKey:TGPrivacyRuleKeyNoPaidMessages];
    if (_exceptions != nil)
        return;
    __weak TGMessagesPrivacyController *weakSelf = self;
    [_exceptionsDisposable setDisposable:[[[TGPrivacySignals ruleForKey:TGPrivacyRuleKeyNoPaidMessages] deliverOn:[SQueue mainQueue]] startWithNext:^(TGPrivacyRule *rule)
    {
        __strong TGMessagesPrivacyController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_exceptions = rule;
        [strongSelf rebuild];
    }]];
}

- (TGCollectionItem *)itemForMode:(TGMessagesPrivacyMode)mode title:(NSString *)title action:(SEL)action locked:(bool)locked lockedAction:(SEL)lockedAction
{
    if (locked)
    {
        TGVariantCollectionItem *item = [[TGVariantCollectionItem alloc] initWithTitle:title variant:@"" action:lockedAction];
        item.hideArrow = true;
        item.deselectAutomatically = true;
        item.variantIcon = [TGPrivacyInterface lockIconWithColor:self.presentation.pallete.collectionMenuVariantColor];
        return item;
    }
    TGCheckCollectionItem *item = [[TGCheckCollectionItem alloc] initWithTitle:title action:action];
    item.alignToRight = true;
    item.isChecked = _mode == mode;
    item.deselectAutomatically = true;
    return item;
}

- (void)rebuild
{
    while (self.menuSections.sections.count != 0)
        [self.menuSections deleteSection:0];

    NSMutableArray *items = [[NSMutableArray alloc] init];
    [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"Privacy.Messages.SectionTitle")]];
    [items addObject:[self itemForMode:TGMessagesPrivacyEverybody title:TGLocalized(@"Privacy.Messages.ValueEveryone") action:@selector(everybodyPressed) locked:false lockedAction:NULL]];
    [items addObject:[self itemForMode:TGMessagesPrivacyContactsAndPremium title:TGLocalized(@"Privacy.Messages.ValueContactsAndPremium") action:@selector(contactsAndPremiumPressed) locked:![TGMessagesPrivacyController canRestrict] lockedAction:@selector(lockedPressed)]];
    if (TGAppConfigurationBool([TGAppConfiguration currentConfiguration], @"stars_paid_messages_available", false) || _savedMode == TGMessagesPrivacyPaid)
    {
        bool locked = ![self hasPremium] && _mode != TGMessagesPrivacyPaid;
        [items addObject:[self itemForMode:TGMessagesPrivacyPaid title:TGLocalized(@"Privacy.Messages.ChargeForMessages") action:@selector(paidPressed) locked:locked lockedAction:@selector(paidPressed)]];
    }

    if (_mode == TGMessagesPrivacyPaid)
        [items addObject:[[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"Privacy.Messages.ChargeForMessagesInfo")]];
    else
    {
        NSString *text = [[NSString alloc] initWithFormat:@"%@\n\n%@", TGLocalized(@"Privacy.Messages.SectionFooter"), TGLocalized(@"Privacy.Messages.PremiumInfoFooter")];
        TGCommentCollectionItem *commentItem = [[TGCommentCollectionItem alloc] initWithFormattedText:text];
        commentItem.action = ^
        {
            [TGPrivacyInterface openPremiumInformation];
        };
        [items addObject:commentItem];
    }
    TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
    UIEdgeInsets insets = section.insets;
    insets.top = 32.0f;
    section.insets = insets;
    [self.menuSections addSection:section];

    if (_mode == TGMessagesPrivacyPaid)
        [self addPaidSections];
    [self.collectionView reloadData];
}

- (void)addPaidSections
{
    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"Privacy.Messages.MessagePrice")], _priceItem, _priceCommentItem]]];
    if (![self hasPremium])
        return;

    if (_exceptions != nil)
    {
        TGVariantCollectionItem *exceptionsItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"Privacy.Messages.RemoveFee") variant:[_exceptions allowedSummary] action:@selector(exceptionsPressed)];
        [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"Privacy.Messages.RemoveFeeHeader")], exceptionsItem, [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"Privacy.Messages.RemoveFeeInfo")]]]];
    }

    _freeLinkItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"PaidMessages.Settings.FreeLink") action:@selector(freeLinkPressed)];
    _freeLinkItem.deselectAutomatically = true;
    [self.menuSections addSection:[[TGCollectionMenuSection alloc] initWithItems:@[_freeLinkItem, [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"PaidMessages.Settings.FreeLinkInfo")]]]];
}

- (void)selectMode:(TGMessagesPrivacyMode)mode
{
    if (_mode == mode)
        return;
    _mode = mode;
    [self rebuild];
}

- (void)everybodyPressed
{
    [self selectMode:TGMessagesPrivacyEverybody];
}

- (void)contactsAndPremiumPressed
{
    [self selectMode:TGMessagesPrivacyContactsAndPremium];
}

- (void)paidPressed
{
    [self selectMode:TGMessagesPrivacyPaid];
}

- (void)lockedPressed
{
    [TGPrivacyInterface presentPremiumRequiredWithText:TGLocalized(@"Privacy.Messages.PremiumToast.Text")];
}

- (void)exceptionsPressed
{
    _openingExceptions = true;
    __weak TGMessagesPrivacyController *weakSelf = self;
    [TGPrivacyExceptionsController openFromController:self title:TGLocalized(@"Privacy.Messages.Exceptions.Title") peerIds:_exceptions.allowedPeerIds category:TGPrivacyPeersCategoryNone categorySelected:false changed:^(NSArray *peerIds, __unused bool selected)
    {
        __strong TGMessagesPrivacyController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf saveExceptions:peerIds];
    }];
}

- (void)saveExceptions:(NSArray *)peerIds
{
    _exceptions = [[TGPrivacyRule alloc] initWithAudience:TGPrivacyAudienceContacts allowedPeerIds:peerIds disallowedPeerIds:nil allowsPremium:false allowsBots:false allowsCloseFriends:false];
    [self rebuild];
    [[[TGPrivacySignals setRule:_exceptions forKey:TGPrivacyRuleKeyNoPaidMessages] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        [TGPrivacyInterface presentSaveError];
    } completed:nil];
}

- (void)freeLinkPressed
{
    __weak TGMessagesPrivacyController *weakSelf = self;
    _freeLinkMenu = [[TGPaidMessagesFreeLinkMenu alloc] initWithParentController:self sourceRect:^CGRect
    {
        __strong TGMessagesPrivacyController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return CGRectZero;
        UIView *itemView = (UIView *)[strongSelf->_freeLinkItem boundView];
        return itemView == nil ? CGRectZero : [itemView convertRect:itemView.bounds toView:strongSelf.view];
    }];
    [_freeLinkMenu present];
}

- (void)viewWillAppear:(BOOL)animated
{
    _openingExceptions = false;
    [super viewWillAppear:animated];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    if (!_openingExceptions)
        [self save];
}

- (void)save
{
    if (_mode == TGMessagesPrivacyPaid && ![self hasPremium])
        return;
    if (_mode == _savedMode && (_mode != TGMessagesPrivacyPaid || _stars == _savedStars))
        return;
    bool becameRestricted = _savedMode == TGMessagesPrivacyEverybody;
    _savedMode = _mode;
    _savedStars = _stars;
    TGMessagesPrivacyMode mode = _mode;
    int64_t stars = _stars;
    [[[TGPrivacySignals updateGlobalSettings:^(NSMutableDictionary *fields)
    {
        [fields removeObjectForKey:TGMessagesPrivacyPremiumField];
        [fields removeObjectForKey:TGMessagesPrivacyStarsField];
        if (mode == TGMessagesPrivacyContactsAndPremium)
            fields[TGMessagesPrivacyPremiumField] = @true;
        else if (mode == TGMessagesPrivacyPaid)
            fields[TGMessagesPrivacyStarsField] = @(stars);
    }] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        [TGPrivacyInterface presentSaveError];
    } completed:nil];
    if (becameRestricted && _restrictedByUser != nil)
        _restrictedByUser();
}

@end
