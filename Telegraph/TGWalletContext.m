#import "TGWalletContext.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTLDynamic.h"
#import "TGTelegraph.h"
#import "TGStoriesSignals.h"
#import "TGAppConfiguration.h"

static const int32_t TGWalletTransactionsPageLimit = 50;
static const int32_t TGWalletCollectiblesPageLimit = 20;
static const NSTimeInterval TGWalletFiatRatesRefreshInterval = 5.0 * 60.0;
static const NSTimeInterval TGWalletStateRefreshInterval = 60.0;
static NSString *const TGWalletDefaultFiatCurrency = @"USD";

static NSString *TGWalletBalanceStorageKey(int64_t userId)
{
    return [[NSString alloc] initWithFormat:@"TGWalletBalance.%lld", userId];
}

static NSString *TGWalletFiatCurrencyStorageKey(int64_t userId)
{
    return [[NSString alloc] initWithFormat:@"TGWalletFiatCurrency.%lld", userId];
}

static uint64_t TGWalletTransactionLogicalTime(TGWalletTransaction *transaction)
{
    NSString *identifier = transaction.transactionId;
    NSRange separator = [identifier rangeOfString:@":"];
    NSString *prefix = separator.location == NSNotFound ? identifier : [identifier substringToIndex:separator.location];
    return strtoull(prefix.UTF8String, NULL, 10);
}

@interface TGWalletSnapshot ()

@property (nonatomic, strong) TGWalletConfiguration *configuration;
@property (nonatomic, strong) TGWalletState *state;
@property (nonatomic) bool stateLoaded;
@property (nonatomic) bool loadingState;
@property (nonatomic) bool stateFailed;
@property (nonatomic, strong) NSArray *transactions;
@property (nonatomic) bool transactionsLoaded;
@property (nonatomic) bool loadingTransactions;
@property (nonatomic) bool canLoadMoreTransactions;
@property (nonatomic, strong) NSArray *collectibles;
@property (nonatomic) bool collectiblesLoaded;
@property (nonatomic) bool loadingCollectibles;
@property (nonatomic) bool canLoadMoreCollectibles;
@property (nonatomic, strong) NSString *fiatCurrency;
@property (nonatomic, strong) NSDictionary *fiatRates;

@end

@implementation TGWalletSnapshot

- (instancetype)copyWithChanges:(void (^)(TGWalletSnapshot *snapshot))changes
{
    TGWalletSnapshot *snapshot = [[TGWalletSnapshot alloc] init];
    snapshot.configuration = _configuration;
    snapshot.state = _state;
    snapshot.stateLoaded = _stateLoaded;
    snapshot.loadingState = _loadingState;
    snapshot.stateFailed = _stateFailed;
    snapshot.transactions = _transactions;
    snapshot.transactionsLoaded = _transactionsLoaded;
    snapshot.loadingTransactions = _loadingTransactions;
    snapshot.canLoadMoreTransactions = _canLoadMoreTransactions;
    snapshot.collectibles = _collectibles;
    snapshot.collectiblesLoaded = _collectiblesLoaded;
    snapshot.loadingCollectibles = _loadingCollectibles;
    snapshot.canLoadMoreCollectibles = _canLoadMoreCollectibles;
    snapshot.fiatCurrency = _fiatCurrency;
    snapshot.fiatRates = _fiatRates;
    if (changes != nil)
        changes(snapshot);
    return snapshot;
}

- (NSArray *)visibleTransactions
{
    NSMutableArray *result = [[NSMutableArray alloc] init];
    for (TGWalletTransaction *transaction in _transactions)
    {
        if ([transaction isVisibleInHistory])
            [result addObject:transaction];
    }
    return result;
}

- (double)fiatUnitsPerGram
{
    double unitsPerUsd = [_fiatRates[_fiatCurrency] doubleValue];
    double unitsPerGram = unitsPerUsd * _configuration.gramUsdRate;
    return (isfinite(unitsPerGram) && unitsPerGram > 0.0) ? unitsPerGram : 0.0;
}

@end

@interface TGWalletContext ()
{
    int64_t _userId;
    SVariable *_snapshotVariable;
    TGWalletSnapshot *_snapshot;
    NSString *_transactionsOffset;
    NSString *_collectiblesOffset;
    SMetaDisposable *_configurationDisposable;
    SMetaDisposable *_stateDisposable;
    SMetaDisposable *_transactionsDisposable;
    SMetaDisposable *_collectiblesDisposable;
    SMetaDisposable *_fiatRatesDisposable;
    bool _loadingFiatRates;
    NSTimeInterval _fiatRatesTimestamp;
    NSTimeInterval _stateTimestamp;
    NSInteger _listUpdatesCount;
}

@end

@implementation TGWalletContext

+ (TGWalletContext *)currentContext
{
    static TGWalletContext *context = nil;
    int64_t userId = TGTelegraphInstance.clientUserId;
    if (context == nil || context->_userId != userId)
        context = [[TGWalletContext alloc] initWithUserId:userId];
    return context;
}

+ (int64_t)cachedBalance
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    if (userId == 0)
        return 0;
    return [[[NSUserDefaults standardUserDefaults] objectForKey:TGWalletBalanceStorageKey(userId)] longLongValue];
}

+ (bool)hasCachedWallet
{
    int64_t userId = TGTelegraphInstance.clientUserId;
    if (userId == 0)
        return false;
    return [[[NSUserDefaults standardUserDefaults] objectForKey:TGWalletBalanceStorageKey(userId)] isKindOfClass:[NSNumber class]];
}

- (instancetype)initWithUserId:(int64_t)userId
{
    self = [super init];
    if (self != nil)
    {
        _userId = userId;
        _snapshot = [[TGWalletSnapshot alloc] init];
        _snapshot.configuration = [TGWalletConfiguration configurationWithAppConfiguration:[TGAppConfiguration currentConfiguration]];
        _snapshot.transactions = @[];
        _snapshot.collectibles = @[];
        NSString *storedCurrency = [[NSUserDefaults standardUserDefaults] objectForKey:TGWalletFiatCurrencyStorageKey(userId)];
        _snapshot.fiatCurrency = ([storedCurrency isKindOfClass:[NSString class]] && [TGWalletFiatCurrencyCodes() containsObject:storedCurrency]) ? storedCurrency : TGWalletDefaultFiatCurrency;
        _snapshot.fiatRates = @{};
        _snapshotVariable = [[SVariable alloc] init];
        [_snapshotVariable set:[SSignal single:_snapshot]];
        _configurationDisposable = [[SMetaDisposable alloc] init];
        _stateDisposable = [[SMetaDisposable alloc] init];
        _transactionsDisposable = [[SMetaDisposable alloc] init];
        _collectiblesDisposable = [[SMetaDisposable alloc] init];
        _fiatRatesDisposable = [[SMetaDisposable alloc] init];

        __weak TGWalletContext *weakSelf = self;
        [_configurationDisposable setDisposable:[[[TGAppConfiguration configuration] deliverOn:[SQueue mainQueue]] startWithNext:^(NSDictionary *configuration)
        {
            __strong TGWalletContext *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            [strongSelf updateSnapshot:^(TGWalletSnapshot *snapshot)
            {
                snapshot.configuration = [TGWalletConfiguration configurationWithAppConfiguration:configuration];
            }];
        }]];
    }
    return self;
}

- (void)dealloc
{
    [_configurationDisposable dispose];
    [_stateDisposable dispose];
    [_transactionsDisposable dispose];
    [_collectiblesDisposable dispose];
    [_fiatRatesDisposable dispose];
}

- (SSignal *)snapshotSignal
{
    return [_snapshotVariable.signal deliverOn:[SQueue mainQueue]];
}

- (TGWalletSnapshot *)currentSnapshot
{
    return _snapshot;
}

- (void)updateSnapshot:(void (^)(TGWalletSnapshot *snapshot))changes
{
    NSAssert([NSThread isMainThread], @"TGWalletContext must be used on the main thread");
    _snapshot = [_snapshot copyWithChanges:changes];
    [_snapshotVariable set:[SSignal single:_snapshot]];
}

- (void)storeBalance:(TGWalletState *)state
{
    if (_userId == 0)
        return;
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (state.kind == TGWalletStateKindReady)
        [defaults setObject:@(state.balance) forKey:TGWalletBalanceStorageKey(_userId)];
    else
        [defaults removeObjectForKey:TGWalletBalanceStorageKey(_userId)];
}

- (void)refresh
{
    [TGAppConfiguration refresh];
    [self requestState];
    [self requestFiatRates];
}

- (void)refreshStateIfNeeded
{
    if (_snapshot.stateLoaded && CFAbsoluteTimeGetCurrent() - _stateTimestamp < TGWalletStateRefreshInterval)
        return;
    [self requestState];
}

- (void)beginListUpdates
{
    _listUpdatesCount++;
}

- (void)endListUpdates
{
    if (_listUpdatesCount > 0)
        _listUpdatesCount--;
}

- (void)setFiatCurrency:(NSString *)currency
{
    if (![TGWalletFiatCurrencyCodes() containsObject:currency] || [_snapshot.fiatCurrency isEqualToString:currency])
        return;
    if (_userId != 0)
        [[NSUserDefaults standardUserDefaults] setObject:currency forKey:TGWalletFiatCurrencyStorageKey(_userId)];
    [self updateSnapshot:^(TGWalletSnapshot *snapshot)
    {
        snapshot.fiatCurrency = currency;
    }];
}

- (void)requestFiatRates
{
    if (_loadingFiatRates || (_fiatRatesTimestamp > 0.0 && CFAbsoluteTimeGetCurrent() - _fiatRatesTimestamp < TGWalletFiatRatesRefreshInterval))
        return;
    _loadingFiatRates = true;
    __weak TGWalletContext *weakSelf = self;
    [_fiatRatesDisposable setDisposable:[[[TGTLDynamicRpc requestSignalWithMethod:@"payments.getCurrencyRates" parameters:@{}] deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *result)
    {
        __strong TGWalletContext *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_loadingFiatRates = false;
        if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"payments.currencyRates"])
        {
            TGLog(@"[TGWalletContext] unexpected payments.getCurrencyRates result: %@", result);
            return;
        }
        NSMutableDictionary *rates = [[NSMutableDictionary alloc] init];
        for (TGTLDynamicObject *item in [result arrayField:@"rates"])
        {
            if (![item isKindOfClass:[TGTLDynamicObject class]] || ![item isConstructor:@"currencyRate"])
                continue;
            NSString *currency = [[item stringField:@"currency"] uppercaseString];
            double rate = [item doubleField:@"rate"];
            if (currency.length != 0 && isfinite(rate) && rate > 0.0)
                rates[currency] = @(rate);
        }
        strongSelf->_fiatRatesTimestamp = CFAbsoluteTimeGetCurrent();
        [strongSelf updateSnapshot:^(TGWalletSnapshot *snapshot)
        {
            snapshot.fiatRates = rates;
        }];
    } error:^(id error)
    {
        TGLog(@"[TGWalletContext] payments.getCurrencyRates failed: %@", error);
        __strong TGWalletContext *strongSelf = weakSelf;
        if (strongSelf != nil)
            strongSelf->_loadingFiatRates = false;
    } completed:nil]];
}

- (void)stateDidChangeRemotely
{
    [self requestState];
}

- (void)applyServerState:(TGWalletState *)state
{
    if (state == nil)
        return;
    [_stateDisposable setDisposable:nil];
    [self applyState:state];
}

- (void)requestState
{
    if (_snapshot.loadingState)
        return;
    [self updateSnapshot:^(TGWalletSnapshot *snapshot)
    {
        snapshot.loadingState = true;
    }];
    __weak TGWalletContext *weakSelf = self;
    [_stateDisposable setDisposable:[[[TGTLDynamicRpc requestSignalWithMethod:@"wallet.getState" parameters:@{}] deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *result)
    {
        __strong TGWalletContext *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        TGWalletState *state = [TGWalletState stateWithObject:result];
        if (state == nil)
        {
            TGLog(@"[TGWalletContext] unexpected wallet.getState result: %@", result);
            [strongSelf updateSnapshot:^(TGWalletSnapshot *snapshot)
            {
                snapshot.loadingState = false;
                snapshot.stateFailed = true;
            }];
            return;
        }
        [strongSelf applyState:state];
    } error:^(id error)
    {
        TGLog(@"[TGWalletContext] wallet.getState failed: %@", error);
        __strong TGWalletContext *strongSelf = weakSelf;
        [strongSelf updateSnapshot:^(TGWalletSnapshot *snapshot)
        {
            snapshot.loadingState = false;
            snapshot.stateFailed = true;
        }];
    } completed:nil]];
}

- (void)applyState:(TGWalletState *)state
{
    _stateTimestamp = CFAbsoluteTimeGetCurrent();
    TGWalletState *previous = _snapshot.state;
    bool walletChanged = previous == nil || previous.kind != state.kind || !TGStringCompare(previous.address, state.address);
    [self storeBalance:state];
    if (walletChanged)
    {
        _transactionsOffset = nil;
        _collectiblesOffset = nil;
    }
    [self updateSnapshot:^(TGWalletSnapshot *snapshot)
    {
        snapshot.state = state;
        snapshot.stateLoaded = true;
        snapshot.loadingState = false;
        snapshot.stateFailed = false;
        if (walletChanged)
        {
            snapshot.transactions = @[];
            snapshot.transactionsLoaded = false;
            snapshot.canLoadMoreTransactions = false;
            snapshot.collectibles = @[];
            snapshot.collectiblesLoaded = false;
            snapshot.canLoadMoreCollectibles = false;
        }
    }];
    if (state.kind != TGWalletStateKindReady)
    {
        [_transactionsDisposable setDisposable:nil];
        [_collectiblesDisposable setDisposable:nil];
        [self updateSnapshot:^(TGWalletSnapshot *snapshot)
        {
            snapshot.loadingTransactions = false;
            snapshot.loadingCollectibles = false;
        }];
        return;
    }
    if (_listUpdatesCount > 0)
    {
        [self requestTransactionsWithOffset:nil];
        [self requestCollectiblesWithOffset:nil];
    }
}

- (void)loadMoreTransactions
{
    if (!_snapshot.canLoadMoreTransactions || _snapshot.loadingTransactions || _transactionsOffset.length == 0)
        return;
    [self requestTransactionsWithOffset:_transactionsOffset];
}

- (void)loadMoreCollectibles
{
    if (!_snapshot.canLoadMoreCollectibles || _snapshot.loadingCollectibles || _collectiblesOffset.length == 0)
        return;
    [self requestCollectiblesWithOffset:_collectiblesOffset];
}

- (void)requestTransactionsWithOffset:(NSString *)offset
{
    NSString *address = _snapshot.state.address;
    [self updateSnapshot:^(TGWalletSnapshot *snapshot)
    {
        snapshot.loadingTransactions = true;
    }];
    __weak TGWalletContext *weakSelf = self;
    NSDictionary *parameters = @{@"offset": offset ?: @"", @"limit": @(TGWalletTransactionsPageLimit)};
    [_transactionsDisposable setDisposable:[[[TGTLDynamicRpc requestSignalWithMethod:@"wallet.getTransactions" parameters:parameters] deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *result)
    {
        __strong TGWalletContext *strongSelf = weakSelf;
        if (strongSelf == nil || !TGStringCompare(strongSelf->_snapshot.state.address, address))
            return;
        if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"wallet.transactions"])
        {
            TGLog(@"[TGWalletContext] unexpected wallet.getTransactions result: %@", result);
            [strongSelf updateSnapshot:^(TGWalletSnapshot *snapshot)
            {
                snapshot.loadingTransactions = false;
            }];
            return;
        }
        [TGStoriesSignals processUsers:[result arrayField:@"users"] chats:[result arrayField:@"chats"]];
        NSMutableArray *page = [[NSMutableArray alloc] init];
        for (id item in [result arrayField:@"transactions"])
        {
            TGWalletTransaction *transaction = [TGWalletTransaction transactionWithObject:item];
            if (transaction != nil)
                [page addObject:transaction];
        }
        NSString *nextOffset = [result stringField:@"next_offset"];
        int64_t balance = [result int64Field:@"balance"];
        strongSelf->_transactionsOffset = nextOffset;
        TGWalletState *state = [strongSelf->_snapshot.state stateWithBalance:balance];
        if (state.balance != strongSelf->_snapshot.state.balance)
            [strongSelf storeBalance:state];
        NSArray *merged = [strongSelf mergedTransactions:strongSelf->_snapshot.transactions with:page];
        [strongSelf updateSnapshot:^(TGWalletSnapshot *snapshot)
        {
            snapshot.state = state;
            snapshot.transactions = merged;
            snapshot.transactionsLoaded = true;
            snapshot.loadingTransactions = false;
            snapshot.canLoadMoreTransactions = nextOffset.length != 0;
        }];
    } error:^(id error)
    {
        TGLog(@"[TGWalletContext] wallet.getTransactions failed: %@", error);
        __strong TGWalletContext *strongSelf = weakSelf;
        [strongSelf updateSnapshot:^(TGWalletSnapshot *snapshot)
        {
            snapshot.loadingTransactions = false;
        }];
    } completed:nil]];
}

- (NSArray *)mergedTransactions:(NSArray *)existing with:(NSArray *)page
{
    NSMutableDictionary *byId = [[NSMutableDictionary alloc] init];
    for (TGWalletTransaction *transaction in existing)
        byId[transaction.transactionId] = transaction;
    for (TGWalletTransaction *transaction in page)
        byId[transaction.transactionId] = transaction;
    return [byId.allValues sortedArrayUsingComparator:^NSComparisonResult(TGWalletTransaction *lhs, TGWalletTransaction *rhs)
    {
        if (lhs.date != rhs.date)
            return lhs.date > rhs.date ? NSOrderedAscending : NSOrderedDescending;
        uint64_t lhsTime = TGWalletTransactionLogicalTime(lhs);
        uint64_t rhsTime = TGWalletTransactionLogicalTime(rhs);
        if (lhsTime != rhsTime)
            return lhsTime > rhsTime ? NSOrderedAscending : NSOrderedDescending;
        return [rhs.transactionId compare:lhs.transactionId];
    }];
}

- (void)requestCollectiblesWithOffset:(NSString *)offset
{
    bool firstPage = offset.length == 0;
    NSString *address = _snapshot.state.address;
    [self updateSnapshot:^(TGWalletSnapshot *snapshot)
    {
        snapshot.loadingCollectibles = true;
    }];
    __weak TGWalletContext *weakSelf = self;
    NSDictionary *parameters = @{@"offset": offset ?: @"", @"limit": @(TGWalletCollectiblesPageLimit)};
    [_collectiblesDisposable setDisposable:[[[TGTLDynamicRpc requestSignalWithMethod:@"wallet.getNfts" parameters:parameters] deliverOn:[SQueue mainQueue]] startWithNext:^(TGTLDynamicObject *result)
    {
        __strong TGWalletContext *strongSelf = weakSelf;
        if (strongSelf == nil || !TGStringCompare(strongSelf->_snapshot.state.address, address))
            return;
        if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"wallet.nftItems"])
        {
            TGLog(@"[TGWalletContext] unexpected wallet.getNfts result: %@", result);
            [strongSelf updateSnapshot:^(TGWalletSnapshot *snapshot)
            {
                snapshot.loadingCollectibles = false;
            }];
            return;
        }
        NSMutableArray *items = [[NSMutableArray alloc] initWithArray:firstPage ? @[] : strongSelf->_snapshot.collectibles];
        NSMutableSet *addresses = [[NSMutableSet alloc] init];
        for (TGWalletNftItem *item in items)
            [addresses addObject:item.address];
        for (id object in [result arrayField:@"items"])
        {
            TGWalletNftItem *item = [TGWalletNftItem itemWithObject:object];
            if (item != nil && ![addresses containsObject:item.address])
            {
                [addresses addObject:item.address];
                [items addObject:item];
            }
        }
        NSString *nextOffset = [result stringField:@"next_offset"];
        strongSelf->_collectiblesOffset = nextOffset;
        [strongSelf updateSnapshot:^(TGWalletSnapshot *snapshot)
        {
            snapshot.collectibles = items;
            snapshot.collectiblesLoaded = true;
            snapshot.loadingCollectibles = false;
            snapshot.canLoadMoreCollectibles = nextOffset.length != 0;
        }];
    } error:^(id error)
    {
        TGLog(@"[TGWalletContext] wallet.getNfts failed: %@", error);
        __strong TGWalletContext *strongSelf = weakSelf;
        [strongSelf updateSnapshot:^(TGWalletSnapshot *snapshot)
        {
            snapshot.loadingCollectibles = false;
        }];
    } completed:nil]];
}

@end
