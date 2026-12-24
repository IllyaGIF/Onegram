#import "TGOnegramCardOverlay.h"

@class TGWalletTransaction;
@class TGWalletConfiguration;

@interface TGWalletTransactionSheetView : TGOnegramCardView

- (instancetype)initWithTransaction:(TGWalletTransaction *)transaction walletAddress:(NSString *)walletAddress configuration:(TGWalletConfiguration *)configuration unitsPerGram:(double)unitsPerGram fiatSymbol:(NSString *)fiatSymbol;

- (void)presentFromController:(UIViewController *)controller;

@end
