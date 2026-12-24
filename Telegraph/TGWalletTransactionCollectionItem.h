#import "TGCollectionItem.h"

@class TGWalletTransaction;

@interface TGWalletTransactionCollectionItem : TGCollectionItem

@property (nonatomic, strong) TGWalletTransaction *transaction;
@property (nonatomic, strong) NSString *walletAddress;
@property (nonatomic, copy) void (^pressed)(TGWalletTransaction *transaction);

- (instancetype)initWithTransaction:(TGWalletTransaction *)transaction walletAddress:(NSString *)walletAddress;

+ (NSString *)titleForTransaction:(TGWalletTransaction *)transaction;

@end
