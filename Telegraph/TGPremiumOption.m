#import "TGPremiumOption.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGCurrencyFormatter.h"
#import "TGTLDynamic.h"

static const int32_t TGPremiumMonthsInYear = 12;
static const int32_t TGPremiumMonthsInHalfYear = 6;
static const double TGPremiumDiscountStep = 5.0;

@implementation TGPremiumOption

- (instancetype)initWithServerOption:(TGTLDynamicObject *)option
{
    self = [super init];
    if (self != nil)
    {
        _months = MAX(1, [option int32Field:@"months"]);
        _amount = [option int64Field:@"amount"];
        _currency = [option stringField:@"currency"];
        _purchaseUrl = [option stringField:@"bot_url"];
        _isCurrent = [option flag:@"current"];
    }
    return self;
}

- (NSString *)title
{
    if (_months == TGPremiumMonthsInYear * 2)
        return TGLocalized(@"Premium.Biannual");
    if (_months == TGPremiumMonthsInYear)
        return TGLocalized(@"Premium.Annual");
    return _months == TGPremiumMonthsInHalfYear ? TGLocalized(@"Premium.Semiannual") : TGLocalized(@"Premium.Monthly");
}

- (NSString *)price
{
    return [[TGCurrencyFormatter shared] formatAmount:_amount currency:_currency];
}

- (NSString *)monthlyPrice
{
    NSString *price = [[TGCurrencyFormatter shared] formatAmount:_amount / _months currency:_currency];
    return [[NSString alloc] initWithFormat:TGLocalized(@"Premium.PricePerMonth"), price];
}

- (int32_t)discountPercentComparedToOption:(TGPremiumOption *)option
{
    if (option.amount <= 0 || option.months >= _months || ![option.currency isEqualToString:_currency])
        return 0;
    double fraction = ((double)_amount / _months) / ((double)option.amount / option.months);
    return MAX(0, (int32_t)(round((1.0 - fraction) * 100.0 / TGPremiumDiscountStep) * TGPremiumDiscountStep));
}

- (NSString *)purchaseTitleForUpgrade:(bool)upgrade
{
    NSString *format = nil;
    if (_months == TGPremiumMonthsInYear * 2)
        format = upgrade ? TGLocalized(@"Premium.UpgradeForBiannual") : TGLocalized(@"Premium.SubscribeForBiannual");
    else if (_months == TGPremiumMonthsInYear)
        format = upgrade ? TGLocalized(@"Premium.UpgradeForAnnual") : TGLocalized(@"Premium.SubscribeForAnnual");
    else if (_months == 1)
        format = upgrade ? TGLocalized(@"Premium.UpgradeFor") : TGLocalized(@"Premium.SubscribeFor");
    if (format != nil)
        return [[NSString alloc] initWithFormat:format, [self price]];
    return [[NSString alloc] initWithFormat:@"%@ • %@", [self title], [self price]];
}

@end
