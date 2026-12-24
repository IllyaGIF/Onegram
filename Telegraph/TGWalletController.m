#import "TGWalletController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGUser.h"

#import "TGDatabase.h"
#import "TGTelegraph.h"
#import "TGPresentation.h"
#import "TGPresentationAssets.h"
#import "TGCustomActionSheet.h"
#import "TGCommentCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGVariantCollectionItem.h"
#import "TGOnegramCardOverlay.h"
#import "TGPasswordSettingsController.h"
#import "TGPrivacySettingsController.h"
#import "TGStarGift.h"
#import "TGStarGiftSheetView.h"
#import "TGStarGiftsSignals.h"
#import "TGTwoStepConfigSignal.h"
#import "TGUserExtendedInfo.h"
#import "TGWalletCard.h"
#import "TGWalletCardView.h"
#import "TGWalletCollectibleSheetView.h"
#import "TGWalletCollectiblesCollectionItem.h"
#import "TGWalletContext.h"
#import "TGWalletCurrencyController.h"
#import "TGWalletHeaderCollectionItem.h"
#import "TGWalletInfoParagraphCollectionItem.h"
#import "TGWalletKeysController.h"
#import "TGWalletReceiveView.h"
#import "TGWalletTabsCollectionItem.h"
#import "TGWalletTransactionCollectionItem.h"
#import "TGWalletTransactionSheetView.h"

static const NSUInteger TGWalletCollectiblesPerRow = 3;

typedef enum {
    TGWalletControllerTabTransactions = 0,
    TGWalletControllerTabCollectibles = 1
} TGWalletControllerTab;

typedef enum {
    TGWalletControllerModeLoading,
    TGWalletControllerModeFailed,
    TGWalletControllerModeNoWallet,
    TGWalletControllerModeWallet
} TGWalletControllerMode;

@interface TGWalletController ()
{
    TGWalletContext *_context;
    TGWalletSnapshot *_snapshot;
    SMetaDisposable *_snapshotDisposable;
    SMetaDisposable *_extendedInfoDisposable;
    SMetaDisposable *_twoStepDisposable;
    SMetaDisposable *_actionDisposable;
    NSNumber *_hasPassword;
    TGWalletCard *_walletCard;

    TGWalletHeaderCollectionItem *_headerItem;
    TGVariantCollectionItem *_protectItem;
    TGWalletTabsCollectionItem *_tabsItem;
    NSMutableDictionary *_transactionItems;
    TGWalletControllerTab _selectedTab;

    TGWalletControllerMode _builtMode;
    NSArray *_builtTransactions;
    NSArray *_builtCollectibles;
    TGWalletControllerTab _builtTab;
    bool _builtProtect;
    bool _builtTransactionsLoaded;
    bool _built;

    bool _showsPlainBackground;
    TGActivityIndicatorView *_activityIndicator;
}

@end

@implementation TGWalletController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.title = TGLocalized(@"Settings.Money");
        _context = [TGWalletContext currentContext];
        [_context beginListUpdates];
        _snapshotDisposable = [[SMetaDisposable alloc] init];
        _extendedInfoDisposable = [[SMetaDisposable alloc] init];
        _twoStepDisposable = [[SMetaDisposable alloc] init];
        _actionDisposable = [[SMetaDisposable alloc] init];
        _transactionItems = [[NSMutableDictionary alloc] init];

        __weak TGWalletController *weakSelf = self;
        _headerItem = [[TGWalletHeaderCollectionItem alloc] init];
        _headerItem.cardPressed = ^
        {
            __strong TGWalletController *strongSelf = weakSelf;
            [strongSelf presentReceive];
        };
        _headerItem.addFundsPressed = _headerItem.cardPressed;

        _protectItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"Wallet.ProtectAccount") action:@selector(protectAccountPressed)];
        _protectItem.deselectAutomatically = true;
        _protectItem.icon = TGImageNamed(@"WalletProtectIcon.png");
        _protectItem.titleColor = self.presentation.pallete.collectionMenuDestructiveColor;

        _tabsItem = [[TGWalletTabsCollectionItem alloc] initWithTitles:@[TGLocalized(@"Wallet.Transactions"), TGLocalized(@"Wallet.Collectibles")]];
        _tabsItem.selectedIndexChanged = ^(NSUInteger index)
        {
            __strong TGWalletController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            strongSelf->_selectedTab = index == 1 ? TGWalletControllerTabCollectibles : TGWalletControllerTabTransactions;
            [strongSelf rebuildIfNeeded];
        };

        [_snapshotDisposable setDisposable:[[_context snapshotSignal] startWithNext:^(TGWalletSnapshot *snapshot)
        {
            __strong TGWalletController *strongSelf = weakSelf;
            [strongSelf applySnapshot:snapshot];
        }]];

        [self loadWalletCard];
    }
    return self;
}

- (void)dealloc
{
    [_context endListUpdates];
    [_snapshotDisposable dispose];
    [_extendedInfoDisposable dispose];
    [_twoStepDisposable dispose];
    [_actionDisposable dispose];
}

- (void)loadView
{
    [super loadView];
    [self setRightBarButtonItem:[self moreBarButtonItem]];
    if (_builtMode == TGWalletControllerModeLoading)
        [self setLoadingIndicatorVisible:true];
    [self updateBackground];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    if ([self isViewLoaded])
    {
        [self setRightBarButtonItem:[self moreBarButtonItem]];
        _activityIndicator.color = presentation.pallete.collectionMenuSpinnerColor;
    }
    _protectItem.titleColor = presentation.pallete.collectionMenuDestructiveColor;
}

- (UIColor *)collectionMenuBackgroundColor
{
    if (_showsPlainBackground && ![TGPresentation brandedIOS6Style] && ![TGPresentation classicThemeStyle])
        return self.presentation.pallete.collectionMenuCellBackgroundColor;
    return [super collectionMenuBackgroundColor];
}

- (void)updateBackground
{
    bool plain = _builtMode == TGWalletControllerModeNoWallet || (_builtMode == TGWalletControllerModeWallet && _builtTab == TGWalletControllerTabTransactions && _builtTransactionsLoaded && _builtTransactions.count == 0);
    if (plain == _showsPlainBackground)
        return;
    _showsPlainBackground = plain;
    if (self.presentation != nil)
        [self setPresentation:self.presentation];
}

- (UIBarButtonItem *)moreBarButtonItem
{
    UIImage *icon = [TGPresentationAssets chatTitleMoreIcon:(self.presentation ?: TGPresentation.current).navigationBarPallete.tintColor];
    UIBarButtonItem *item = [TGPresentation navigationBarButtonItemWithImage:icon target:self action:@selector(morePressed)];
    (item.customView ?: item).accessibilityLabel = TGLocalized(@"Common.More");
    return item;
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [_context refresh];
    [self refreshTwoStepConfig];
    [_headerItem setMotionActive:true];
}

- (void)viewWillDisappear:(BOOL)animated
{
    [super viewWillDisappear:animated];
    [_headerItem setMotionActive:false];
}

- (void)setLoadingIndicatorVisible:(bool)visible
{
    if (!visible)
    {
        [_activityIndicator stopAnimating];
        [_activityIndicator removeFromSuperview];
        _activityIndicator = nil;
        self.collectionView.alpha = 1.0f;
        return;
    }
    if (_activityIndicator != nil || ![self isViewLoaded])
        return;
    _activityIndicator = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
    _activityIndicator.color = self.presentation.pallete.collectionMenuSpinnerColor;
    _activityIndicator.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    _activityIndicator.frame = CGRectMake(CGFloor((self.view.frame.size.width - _activityIndicator.frame.size.width) / 2.0f), CGFloor((self.view.frame.size.height - _activityIndicator.frame.size.height) / 2.0f), _activityIndicator.frame.size.width, _activityIndicator.frame.size.height);
    [_activityIndicator startAnimating];
    [self.view addSubview:_activityIndicator];
    self.collectionView.alpha = 0.0f;
}

- (void)loadWalletCard
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    if (userId == 0)
        return;
    __weak TGWalletController *weakSelf = self;
    [_extendedInfoDisposable setDisposable:[[[TGUserExtendedInfo extendedInfoForUserId:userId] deliverOn:[SQueue mainQueue]] startWithNext:^(TGUserExtendedInfo *info)
    {
        __strong TGWalletController *strongSelf = weakSelf;
        if (strongSelf == nil || info.walletCard == nil)
            return;
        [TGWalletCardView prepareForStickers:info.walletCard.stickers backgroundGift:info.walletCard.backgroundGift];
        strongSelf->_walletCard = info.walletCard;
        [strongSelf updateHeader];
    } error:^(id error)
    {
        TGLog(@"[TGWalletController] wallet card request failed: %@", error);
    } completed:nil]];
}

- (void)refreshTwoStepConfig
{
    __weak TGWalletController *weakSelf = self;
    [_twoStepDisposable setDisposable:[[[TGTwoStepConfigSignal twoStepConfig] deliverOn:[SQueue mainQueue]] startWithNext:^(TGTwoStepConfig *config)
    {
        __strong TGWalletController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_hasPassword = @(config.hasPassword);
        [strongSelf rebuildIfNeeded];
    } error:^(id error)
    {
        TGLog(@"[TGWalletController] two-step config request failed: %@", error);
    } completed:nil]];
}

- (void)applySnapshot:(TGWalletSnapshot *)snapshot
{
    _snapshot = snapshot;
    [self updateHeader];
    [self rebuildIfNeeded];
}

- (void)updateHeader
{
    TGWalletState *state = _snapshot.state;
    if (state.kind != TGWalletStateKindReady)
        return;
    double unitsPerGram = [_snapshot fiatUnitsPerGram];
    NSString *fiatText = unitsPerGram > 0.0 ? TGWalletFormatFiatAmount(state.balance, unitsPerGram, TGWalletFiatCurrencySymbol(_snapshot.fiatCurrency), 2) : nil;
    TGUser *user = [TGDatabaseInstance() loadUser:TGTelegraphInstance.clientUserId];
    [_headerItem setBalance:state.balance fiatText:fiatText name:[[user displayName] uppercaseString] address:state.address];
    bool cardMatches = _walletCard != nil && TGWalletAddressesEqual(_walletCard.address, state.address);
    [_headerItem setStickers:cardMatches ? _walletCard.stickers : nil backgroundGift:cardMatches ? _walletCard.backgroundGift : nil];
}

- (TGWalletControllerMode)currentMode
{
    if (!_snapshot.stateLoaded)
        return _snapshot.stateFailed ? TGWalletControllerModeFailed : TGWalletControllerModeLoading;
    return _snapshot.state.kind == TGWalletStateKindReady ? TGWalletControllerModeWallet : TGWalletControllerModeNoWallet;
}

- (void)rebuildIfNeeded
{
    TGWalletControllerMode mode = [self currentMode];
    NSArray *transactions = _snapshot.transactions;
    NSArray *collectibles = _snapshot.collectibles;
    if (collectibles.count == 0 && _selectedTab == TGWalletControllerTabCollectibles)
    {
        _selectedTab = TGWalletControllerTabTransactions;
        _tabsItem.selectedIndex = 0;
    }
    bool protect = mode == TGWalletControllerModeWallet && _hasPassword != nil && ![_hasPassword boolValue] && [_snapshot visibleTransactions].count != 0;
    if (_built && mode == _builtMode && transactions == _builtTransactions && collectibles == _builtCollectibles && _selectedTab == _builtTab && protect == _builtProtect && _snapshot.transactionsLoaded == _builtTransactionsLoaded)
        return;
    _built = true;
    _builtMode = mode;
    _builtTransactions = transactions;
    _builtCollectibles = collectibles;
    _builtTab = _selectedTab;
    _builtProtect = protect;
    _builtTransactionsLoaded = _snapshot.transactionsLoaded;
    [self rebuildSections];
}

- (TGCollectionMenuSection *)sectionWithItems:(NSArray *)items top:(CGFloat)top bottom:(CGFloat)bottom
{
    TGCollectionMenuSection *section = [[TGCollectionMenuSection alloc] initWithItems:items];
    section.insets = UIEdgeInsetsMake(top, 0.0f, bottom, 0.0f);
    return section;
}

- (void)rebuildSections
{
    while (self.menuSections.sections.count != 0)
        [self.menuSections deleteSection:0];

    [self setLoadingIndicatorVisible:_builtMode == TGWalletControllerModeLoading];

    switch (_builtMode)
    {
        case TGWalletControllerModeLoading:
            break;
        case TGWalletControllerModeFailed:
            [self addFailureSections];
            break;
        case TGWalletControllerModeNoWallet:
            [self addEmptySectionsWithTop:36.0f];
            break;
        case TGWalletControllerModeWallet:
            [self addWalletSections];
            break;
    }

    [self.collectionView reloadData];
    [self updateBackground];
}

- (void)addFailureSections
{
    TGCommentCollectionItem *errorItem = [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"Wallet.NetworkError")];
    TGButtonCollectionItem *retryItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"Wallet.Retry") action:@selector(retryPressed)];
    retryItem.deselectAutomatically = true;
    [self.menuSections addSection:[self sectionWithItems:@[errorItem] top:32.0f bottom:8.0f]];
    [self.menuSections addSection:[self sectionWithItems:@[retryItem] top:0.0f bottom:35.0f]];
}

- (void)addEmptySectionsWithTop:(CGFloat)top
{
    NSArray *paragraphs = @[
        [[TGWalletInfoParagraphCollectionItem alloc] initWithIconName:@"WalletInfoFast.png" title:TGLocalized(@"OnegramWallet.InstantTitle") text:TGLocalized(@"OnegramWallet.InstantText")],
        [[TGWalletInfoParagraphCollectionItem alloc] initWithIconName:@"WalletInfoCheap.png" title:TGLocalized(@"OnegramWallet.FeesTitle") text:TGLocalized(@"OnegramWallet.FeesText")],
        [[TGWalletInfoParagraphCollectionItem alloc] initWithIconName:@"WalletInfoVerified.png" title:TGLocalized(@"OnegramWallet.VerifiedTitle") text:TGLocalized(@"OnegramWallet.VerifiedText")]
    ];
    [self.menuSections addSection:[self sectionWithItems:paragraphs top:top bottom:24.0f]];

    NSString *termsText = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramWallet.TermsText"), [[NSString alloc] initWithFormat:@"[%@]", TGLocalized(@"OnegramWallet.TermsLink")]];
    TGCommentCollectionItem *termsItem = [[TGCommentCollectionItem alloc] initWithFormattedText:termsText paragraphSpacing:0.0f clearFormatting:false alignment:NSTextAlignmentCenter];
    termsItem.action = ^
    {
        [[UIApplication sharedApplication] openURL:[NSURL URLWithString:@"https://telegram.org/tos"]];
    };
    [self.menuSections addSection:[self sectionWithItems:@[termsItem] top:0.0f bottom:24.0f]];
}

- (void)addWalletSections
{
    [self.menuSections addSection:[self sectionWithItems:@[_headerItem] top:10.0f bottom:0.0f]];

    if (_builtProtect)
        [self.menuSections addSection:[self sectionWithItems:@[_protectItem] top:12.0f bottom:0.0f]];

    if (_builtCollectibles.count != 0)
        [self.menuSections addSection:[self sectionWithItems:@[_tabsItem] top:12.0f bottom:0.0f]];

    if (_builtTab == TGWalletControllerTabCollectibles)
    {
        NSMutableArray *rows = [[NSMutableArray alloc] init];
        __weak TGWalletController *weakSelf = self;
        for (NSUInteger index = 0; index < _builtCollectibles.count; index += TGWalletCollectiblesPerRow)
        {
            NSArray *rowItems = [_builtCollectibles subarrayWithRange:NSMakeRange(index, MIN(TGWalletCollectiblesPerRow, _builtCollectibles.count - index))];
            TGWalletCollectiblesCollectionItem *row = [[TGWalletCollectiblesCollectionItem alloc] initWithItems:rowItems];
            row.itemPressed = ^(TGWalletNftItem *item)
            {
                __strong TGWalletController *strongSelf = weakSelf;
                [strongSelf openCollectible:item];
            };
            [rows addObject:row];
        }
        [self.menuSections addSection:[self sectionWithItems:rows top:12.0f bottom:24.0f]];
        return;
    }

    NSArray *visibleTransactions = [_snapshot visibleTransactions];
    if (visibleTransactions.count != 0)
    {
        NSString *walletAddress = _snapshot.state.address;
        NSMutableDictionary *items = [[NSMutableDictionary alloc] init];
        NSMutableArray *rows = [[NSMutableArray alloc] init];
        __weak TGWalletController *weakSelf = self;
        for (TGWalletTransaction *transaction in visibleTransactions)
        {
            TGWalletTransactionCollectionItem *item = _transactionItems[transaction.transactionId];
            if (item == nil)
            {
                item = [[TGWalletTransactionCollectionItem alloc] initWithTransaction:transaction walletAddress:walletAddress];
                item.pressed = ^(TGWalletTransaction *pressedTransaction)
                {
                    __strong TGWalletController *strongSelf = weakSelf;
                    [strongSelf openTransaction:pressedTransaction];
                };
            }
            else
            {
                if (item.transaction != transaction)
                    item.transaction = transaction;
                if (!TGStringCompare(item.walletAddress, walletAddress))
                    item.walletAddress = walletAddress;
            }
            items[transaction.transactionId] = item;
            [rows addObject:item];
        }
        [_transactionItems setDictionary:items];
        [self.menuSections addSection:[self sectionWithItems:rows top:12.0f bottom:0.0f]];

        NSString *minAmount = TGWalletGramAmountWithCurrencyString(_snapshot.configuration.transferMinAmount, 9);
        TGCommentCollectionItem *footerItem = [[TGCommentCollectionItem alloc] initWithText:[[NSString alloc] initWithFormat:TGLocalized(@"Wallet.HiddenTransactions"), minAmount]];
        [self.menuSections addSection:[self sectionWithItems:@[footerItem] top:0.0f bottom:24.0f]];
        return;
    }

    [_transactionItems removeAllObjects];
    if (_builtTransactionsLoaded)
        [self addEmptySectionsWithTop:36.0f];
}

- (void)loadMore
{
    if (_builtMode != TGWalletControllerModeWallet)
        return;
    if (_builtTab == TGWalletControllerTabCollectibles)
        [_context loadMoreCollectibles];
    else
        [_context loadMoreTransactions];
}

- (void)retryPressed
{
    [_context refresh];
}

- (void)morePressed
{
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Wallet.Currency") action:@"currency"]];
    if (_snapshot.state.kind == TGWalletStateKindReady)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Wallet.KeysAndBackup") action:@"keys"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    __weak TGWalletController *weakSelf = self;
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        __strong TGWalletController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if ([action isEqualToString:@"currency"])
            [strongSelf.navigationController pushViewController:[[TGWalletCurrencyController alloc] init] animated:true];
        else if ([action isEqualToString:@"keys"])
            [strongSelf.navigationController pushViewController:[[TGWalletKeysController alloc] init] animated:true];
    } target:self] showInView:self.view];
}

- (void)presentReceive
{
    NSString *address = _snapshot.state.address;
    if (address.length == 0)
        return;
    TGWalletReceiveView *receiveView = [[TGWalletReceiveView alloc] initWithAddress:address isOwnWallet:true];
    [TGOnegramCardOverlay presentCardView:receiveView placement:TGOnegramCardPlacementSheet parentController:self];
}

- (void)openTransaction:(TGWalletTransaction *)transaction
{
    TGWalletTransactionSheetView *sheet = [[TGWalletTransactionSheetView alloc] initWithTransaction:transaction walletAddress:_snapshot.state.address configuration:_snapshot.configuration unitsPerGram:[_snapshot fiatUnitsPerGram] fiatSymbol:TGWalletFiatCurrencySymbol(_snapshot.fiatCurrency)];
    [sheet presentFromController:self];
}

- (void)openCollectible:(TGWalletNftItem *)item
{
    TGStarGift *gift = item.gift;
    if (gift.unique && gift.slug.length != 0)
    {
        TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
        [progressWindow showWithDelay:0.1];
        __weak TGWalletController *weakSelf = self;
        TGWalletConfiguration *configuration = _snapshot.configuration;
        [_actionDisposable setDisposable:[[[[TGStarGiftsSignals uniqueGiftWithSlug:gift.slug] deliverOn:[SQueue mainQueue]] onDispose:^
        {
            TGDispatchOnMainThread(^
            {
                [progressWindow dismiss:true];
            });
        }] startWithNext:^(TGSavedStarGift *savedGift)
        {
            __strong TGWalletController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            TGStarGiftSheetView *sheet = [[TGStarGiftSheetView alloc] initWithSavedGift:savedGift canManage:false];
            [sheet presentFromController:strongSelf];
        } error:^(id error)
        {
            TGLog(@"[TGWalletController] unique gift request failed: %@", error);
            __strong TGWalletController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            [[[TGWalletCollectibleSheetView alloc] initWithItem:item configuration:configuration] presentFromController:strongSelf];
        } completed:nil]];
        return;
    }
    [[[TGWalletCollectibleSheetView alloc] initWithItem:item configuration:_snapshot.configuration] presentFromController:self];
}

- (void)protectAccountPressed
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow showWithDelay:0.1];
    __weak TGWalletController *weakSelf = self;
    [_twoStepDisposable setDisposable:[[[[TGTwoStepConfigSignal twoStepConfig] deliverOn:[SQueue mainQueue]] onDispose:^
    {
        TGDispatchOnMainThread(^
        {
            [progressWindow dismiss:true];
        });
    }] startWithNext:^(TGTwoStepConfig *config)
    {
        __strong TGWalletController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_hasPassword = @(config.hasPassword);
        [strongSelf rebuildIfNeeded];
        if (config.hasPassword)
            return;
        if (config.unconfirmedEmailPattern.length != 0)
            [strongSelf.navigationController pushViewController:[[TGPrivacySettingsController alloc] init] animated:true];
        else
            [strongSelf.navigationController pushViewController:[[TGPasswordSettingsController alloc] initWithConfig:config currentPassword:nil] animated:true];
    } error:^(id error)
    {
        TGLog(@"[TGWalletController] two-step config request failed: %@", error);
    } completed:nil]];
}

@end
