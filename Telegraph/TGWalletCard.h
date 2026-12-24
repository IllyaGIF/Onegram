#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TGTLDynamicObject;
@class TGStarGift;

@interface TGWalletCardSticker : NSObject

@property (nonatomic, strong, readonly) NSString *address;
@property (nonatomic, strong, readonly) TGStarGift *gift;
@property (nonatomic, readonly) double x;
@property (nonatomic, readonly) double y;
@property (nonatomic, readonly) double width;
@property (nonatomic, readonly) double height;
@property (nonatomic, readonly) double rotation;

@end

@interface TGWalletCard : NSObject

@property (nonatomic, strong, readonly) NSString *address;
@property (nonatomic, readonly) int64_t balance;
@property (nonatomic, strong, readonly) NSArray *stickers;
@property (nonatomic, strong, readonly) TGStarGift *backgroundGift;

+ (TGWalletCard *)walletCardWithObject:(TGTLDynamicObject *)object;

@end

#ifdef __cplusplus
extern "C" {
#endif

NSString *TGWalletDecimalSeparator(void);
NSString *TGWalletFormatGramAmount(int64_t value, NSInteger maxDecimalPositions);
NSString *TGWalletFormatGramAmountWithCurrency(int64_t value);
NSString *TGWalletFormatFiatAmount(int64_t value, double unitsPerGram, NSString *currencySymbol, NSInteger maxDecimalPositions);
NSArray *TGWalletAddressGroups(NSString *address);
NSString *TGWalletFormattedCardAddress(NSString *address);

#ifdef __cplusplus
}
#endif

@interface TGWalletSignals : NSObject

+ (SSignal *)gramUsdRate;

@end
