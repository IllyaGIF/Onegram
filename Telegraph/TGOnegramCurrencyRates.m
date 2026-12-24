#import "TGOnegramCurrencyRates.h"

#import <math.h>

NSString *const TGOnegramCurrencyRatesDidUpdateNotification = @"TGOnegramCurrencyRatesDidUpdateNotification";

static NSString *const TGOnegramCurrencyRatesKey = @"Onegram.CurrencyRates.Rates";
static NSString *const TGOnegramCurrencyRatesDateKey = @"Onegram.CurrencyRates.Date";
static const NSTimeInterval TGOnegramCurrencyRatesRefreshInterval = 6.0 * 60.0 * 60.0;
static const NSTimeInterval TGOnegramCurrencyRatesMaxAge = 14.0 * 24.0 * 60.0 * 60.0;

@implementation TGOnegramCurrencyRates

+ (NSDictionary *)tokenAliases
{
    static NSDictionary *aliases = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        aliases = @{
            @"$": @"USD", @"usd": @"USD", @"доллар": @"USD", @"долларов": @"USD", @"доллара": @"USD", @"dollar": @"USD", @"dollars": @"USD",
            @"€": @"EUR", @"eur": @"EUR", @"евро": @"EUR", @"euro": @"EUR", @"euros": @"EUR",
            @"₽": @"RUB", @"rub": @"RUB", @"руб": @"RUB", @"рубль": @"RUB", @"рублей": @"RUB", @"рубля": @"RUB", @"р": @"RUB",
            @"£": @"GBP", @"gbp": @"GBP", @"¥": @"JPY", @"jpy": @"JPY", @"cny": @"CNY", @"юань": @"CNY", @"юаней": @"CNY",
            @"₴": @"UAH", @"uah": @"UAH", @"грн": @"UAH", @"гривен": @"UAH", @"₸": @"KZT", @"kzt": @"KZT", @"тенге": @"KZT",
            @"byn": @"BYN", @"₺": @"TRY", @"try": @"TRY", @"лир": @"TRY", @"₹": @"INR", @"inr": @"INR", @"₩": @"KRW", @"krw": @"KRW"
        };
    });
    return aliases;
}

+ (NSString *)currencyCodeForToken:(NSString *)token
{
    NSString *trimmed = [[token stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    if (trimmed.length == 0)
        return nil;
    NSString *alias = [self tokenAliases][trimmed];
    if (alias != nil)
        return alias;
    if (trimmed.length != 3)
        return nil;
    NSString *code = [trimmed uppercaseString];
    NSDictionary *rates = [self cachedRates];
    if (rates[code] != nil)
        return code;
    return nil;
}

+ (NSDictionary *)cachedRates
{
    id rates = [[NSUserDefaults standardUserDefaults] objectForKey:TGOnegramCurrencyRatesKey];
    return [rates isKindOfClass:[NSDictionary class]] ? rates : nil;
}

+ (NSTimeInterval)cachedRatesDate
{
    return [[NSUserDefaults standardUserDefaults] doubleForKey:TGOnegramCurrencyRatesDateKey];
}

+ (void)refreshIfNeeded
{
    static bool refreshing = false;
    @synchronized (self)
    {
        NSTimeInterval age = [[NSDate date] timeIntervalSince1970] - [self cachedRatesDate];
        if (refreshing || ([self cachedRates] != nil && age >= 0.0 && age < TGOnegramCurrencyRatesRefreshInterval))
            return;
        if (NSClassFromString(@"NSJSONSerialization") == nil)
            return;
        refreshing = true;
    }
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^
    {
        NSMutableURLRequest *request = [[NSMutableURLRequest alloc] initWithURL:[NSURL URLWithString:@"https://open.er-api.com/v6/latest/USD"]];
        request.timeoutInterval = 20.0;
        request.cachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        NSURLResponse *response = nil;
        NSError *error = nil;
        NSData *data = [NSURLConnection sendSynchronousRequest:request returningResponse:&response error:&error];
        id json = data.length != 0 ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        NSDictionary *rates = [json isKindOfClass:[NSDictionary class]] ? json[@"rates"] : nil;
        bool updated = false;
        if ([rates isKindOfClass:[NSDictionary class]] && [rates[@"USD"] respondsToSelector:@selector(doubleValue)])
        {
            NSMutableDictionary *validRates = [[NSMutableDictionary alloc] init];
            [rates enumerateKeysAndObjectsUsingBlock:^(id key, id value, __unused BOOL *stop)
            {
                if ([key isKindOfClass:[NSString class]] && [value isKindOfClass:[NSNumber class]] && [value doubleValue] > 0.0)
                    validRates[key] = value;
            }];
            if (validRates.count != 0)
            {
                [[NSUserDefaults standardUserDefaults] setObject:validRates forKey:TGOnegramCurrencyRatesKey];
                [[NSUserDefaults standardUserDefaults] setDouble:[[NSDate date] timeIntervalSince1970] forKey:TGOnegramCurrencyRatesDateKey];
                [[NSUserDefaults standardUserDefaults] synchronize];
                updated = true;
            }
        }
        else if (error != nil)
            NSLog(@"[Onegram] currency rates request failed: %@", error.localizedDescription);
        @synchronized (self)
        {
            refreshing = false;
        }
        if (updated)
        {
            dispatch_async(dispatch_get_main_queue(), ^
            {
                [[NSNotificationCenter defaultCenter] postNotificationName:TGOnegramCurrencyRatesDidUpdateNotification object:nil];
            });
        }
    });
}

+ (NSString *)conversionOfAmount:(double)amount from:(NSString *)fromToken to:(NSString *)toToken
{
    NSString *from = [self currencyCodeForToken:fromToken];
    NSString *to = [self currencyCodeForToken:toToken];
    if (from == nil || to == nil)
        return nil;
    [self refreshIfNeeded];
    NSDictionary *rates = [self cachedRates];
    NSTimeInterval age = [[NSDate date] timeIntervalSince1970] - [self cachedRatesDate];
    if (rates == nil || age > TGOnegramCurrencyRatesMaxAge)
        return nil;
    double fromRate = [rates[from] doubleValue];
    double toRate = [rates[to] doubleValue];
    if (fromRate <= 0.0 || toRate <= 0.0)
        return nil;
    double result = amount / fromRate * toRate;
    if (isnan(result) || isinf(result))
        return nil;
    double rounded = round(result * 100.0) / 100.0;
    NSString *value = fabs(rounded - round(rounded)) < 0.005 ? [[NSString alloc] initWithFormat:@"%.0f", rounded] : [[NSString alloc] initWithFormat:@"%.2f", rounded];
    return [[NSString alloc] initWithFormat:@"≈%@ %@", value, to];
}

@end
