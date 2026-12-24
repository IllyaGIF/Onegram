#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGWalletModels.h"

@interface TGWalletSnapshot : NSObject

@property (nonatomic, strong, readonly) TGWalletConfiguration *configuration;
@property (nonatomic, strong, readonly) TGWalletState *state;
@property (nonatomic, readonly) bool stateLoaded;
@property (nonatomic, readonly) bool loadingState;
@property (nonatomic, readonly) bool stateFailed;
@property (nonatomic, strong, readonly) NSArray *transactions;
@property (nonatomic, readonly) bool transactionsLoaded;
@property (nonatomic, readonly) bool loadingTransactions;
@property (nonatomic, readonly) bool canLoadMoreTransactions;
@property (nonatomic, strong, readonly) NSArray *collectibles;
@property (nonatomic, readonly) bool collectiblesLoaded;
@property (nonatomic, readonly) bool loadingCollectibles;
@property (nonatomic, readonly) bool canLoadMoreCollectibles;
@property (nonatomic, strong, readonly) NSString *fiatCurrency;
@property (nonatomic, strong, readonly) NSDictionary *fiatRates;

- (NSArray *)visibleTransactions;
- (double)fiatUnitsPerGram;

@end

@interface TGWalletContext : NSObject

+ (TGWalletContext *)currentContext;
+ (int64_t)cachedBalance;
+ (bool)hasCachedWallet;

- (SSignal *)snapshotSignal;
- (TGWalletSnapshot *)currentSnapshot;

- (void)refresh;
- (void)refreshStateIfNeeded;
- (void)beginListUpdates;
- (void)endListUpdates;
- (void)loadMoreTransactions;
- (void)loadMoreCollectibles;
- (void)stateDidChangeRemotely;
- (void)applyServerState:(TGWalletState *)state;
- (void)setFiatCurrency:(NSString *)currency;

@end
