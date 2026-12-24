#import <Foundation/Foundation.h>

extern NSString *const TGOnegramCurrencyRatesDidUpdateNotification;

@interface TGOnegramCurrencyRates : NSObject

+ (NSString *)currencyCodeForToken:(NSString *)token;
+ (NSDictionary *)cachedRates;
+ (NSTimeInterval)cachedRatesDate;
+ (void)refreshIfNeeded;
+ (NSString *)conversionOfAmount:(double)amount from:(NSString *)fromToken to:(NSString *)toToken;

@end
