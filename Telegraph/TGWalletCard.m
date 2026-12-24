#import "TGWalletCard.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTLDynamic.h"
#import "TGStarGift.h"
#import "TGWalletModels.h"

@interface TGWalletCardSticker ()

@property (nonatomic, strong) NSString *address;
@property (nonatomic, strong) TGStarGift *gift;
@property (nonatomic) double x;
@property (nonatomic) double y;
@property (nonatomic) double width;
@property (nonatomic) double height;
@property (nonatomic) double rotation;

@end

@implementation TGWalletCardSticker

@end

@interface TGWalletCard ()

@property (nonatomic, strong) NSString *address;
@property (nonatomic) int64_t balance;
@property (nonatomic, strong) NSArray *stickers;
@property (nonatomic, strong) TGStarGift *backgroundGift;

@end

static TGStarGift *TGWalletCardNftGift(TGTLDynamicObject *nft)
{
    if (![nft isKindOfClass:[TGTLDynamicObject class]] || ![nft isConstructor:@"wallet.nftItem"])
        return nil;
    TGTLDynamicObject *giftObject = [nft objectField:@"gift"];
    if (![giftObject isKindOfClass:[TGTLDynamicObject class]])
        return nil;
    return [TGStarGift starGiftWithObject:giftObject];
}

@implementation TGWalletCard

+ (TGWalletCard *)walletCardWithObject:(TGTLDynamicObject *)object
{
    if (![object isKindOfClass:[TGTLDynamicObject class]] || ![object isConstructor:@"wallet.card"])
        return nil;
    NSString *address = [object stringField:@"address"];
    if (address.length == 0)
        return nil;
    TGWalletCard *card = [[TGWalletCard alloc] init];
    card.address = address;
    card.balance = [object int64Field:@"balance"];
    NSMutableArray *stickers = [[NSMutableArray alloc] init];
    for (TGTLDynamicObject *item in [object arrayField:@"stickers"])
    {
        if (![item isKindOfClass:[TGTLDynamicObject class]] || ![item isConstructor:@"wallet.cardSticker"])
            continue;
        TGTLDynamicObject *nft = [item objectField:@"nft"];
        TGTLDynamicObject *coordinates = [item objectField:@"coordinates"];
        TGStarGift *gift = TGWalletCardNftGift(nft);
        if (gift.sticker == nil || ![coordinates isKindOfClass:[TGTLDynamicObject class]] || ![coordinates isConstructor:@"mediaAreaCoordinates"])
            continue;
        TGWalletCardSticker *sticker = [[TGWalletCardSticker alloc] init];
        sticker.address = [nft stringField:@"address"];
        sticker.gift = gift;
        sticker.x = [coordinates doubleField:@"x"];
        sticker.y = [coordinates doubleField:@"y"];
        sticker.width = [coordinates doubleField:@"w"];
        sticker.height = [coordinates doubleField:@"h"];
        sticker.rotation = [coordinates doubleField:@"rotation"];
        [stickers addObject:sticker];
    }
    card.stickers = stickers;
    TGStarGift *backgroundGift = TGWalletCardNftGift([object objectField:@"bg_nft_item"]);
    if (backgroundGift.hasBackdrop)
        card.backgroundGift = backgroundGift;
    return card;
}

@end

static NSNumberFormatter *TGWalletNumberFormatter(void)
{
    static NSNumberFormatter *formatter = nil;
    static NSString *formatterLanguageCode = nil;
    NSString *languageCode = effectiveLocalization().languageCode;
    if (formatter == nil || !TGStringCompare(formatterLanguageCode, languageCode))
    {
        formatter = [[NSNumberFormatter alloc] init];
        formatter.numberStyle = NSNumberFormatterDecimalStyle;
        if (languageCode.length != 0)
            formatter.locale = [[NSLocale alloc] initWithLocaleIdentifier:languageCode];
        formatterLanguageCode = languageCode;
    }
    return formatter;
}

NSString *TGWalletDecimalSeparator(void)
{
    NSString *separator = TGWalletNumberFormatter().decimalSeparator;
    return separator.length != 0 ? separator : @".";
}

static NSString *TGWalletGroupingSeparator(void)
{
    NSString *separator = TGWalletNumberFormatter().groupingSeparator;
    return separator != nil ? separator : @",";
}

static NSString *TGWalletGroupedInteger(uint64_t value)
{
    NSMutableString *text = [[NSMutableString alloc] initWithFormat:@"%llu", value];
    NSString *separator = TGWalletGroupingSeparator();
    if (separator.length == 0)
        return text;
    NSInteger offset = (NSInteger)text.length - 3;
    while (offset > 0)
    {
        [text insertString:separator atIndex:(NSUInteger)offset];
        offset -= 3;
    }
    return text;
}

NSString *TGWalletFormatGramAmount(int64_t value, NSInteger maxDecimalPositions)
{
    uint64_t magnitude = value < 0 ? (uint64_t)(-(value + 1)) + 1 : (uint64_t)value;
    uint64_t integerPart = magnitude / (uint64_t)TGWalletNanosPerGram;
    uint64_t fractionalPart = magnitude % (uint64_t)TGWalletNanosPerGram;
    NSInteger decimalPositions = MIN(9, MAX(0, maxDecimalPositions));

    NSString *fullFractional = [[NSString alloc] initWithFormat:@"%09llu", fractionalPart];
    NSMutableString *fractional = [[NSMutableString alloc] initWithString:[fullFractional substringToIndex:(NSUInteger)decimalPositions]];
    bool allZero = [fractional rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0"] invertedSet]].location == NSNotFound;
    if (integerPart == 0 && magnitude != 0 && allZero)
        fractional = [[NSMutableString alloc] initWithString:fullFractional];
    while ([fractional hasSuffix:@"0"])
        [fractional deleteCharactersInRange:NSMakeRange(fractional.length - 1, 1)];

    NSMutableString *text = [[NSMutableString alloc] initWithString:TGWalletGroupedInteger(integerPart)];
    if (fractional.length != 0)
    {
        [text appendString:TGWalletDecimalSeparator()];
        [text appendString:fractional];
    }
    if (value < 0)
        [text insertString:@"-" atIndex:0];
    return text;
}

NSString *TGWalletFormatGramAmountWithCurrency(int64_t value)
{
    NSString *amount = TGWalletFormatGramAmount(value, 2);
    uint64_t magnitude = value < 0 ? (uint64_t)(-(value + 1)) + 1 : (uint64_t)value;
    bool single = magnitude == (uint64_t)TGWalletNanosPerGram;
    return [[NSString alloc] initWithFormat:TGLocalized(single ? @"OnegramWallet.GramAmountOne" : @"OnegramWallet.GramAmountMany"), amount];
}

NSString *TGWalletFormatFiatAmount(int64_t value, double unitsPerGram, NSString *currencySymbol, NSInteger maxDecimalPositions)
{
    double amount = (double)value / (double)TGWalletNanosPerGram * unitsPerGram;
    if (!isfinite(amount))
        amount = 0.0;
    NSInteger decimals = MIN(9, MAX(0, maxDecimalPositions));
    NSString *format = [[NSString alloc] initWithFormat:@"%%0.%ldf", (long)decimals];
    NSString *plain = [[NSString alloc] initWithFormat:format, amount];
    bool negative = [plain hasPrefix:@"-"];
    if (negative)
        plain = [plain substringFromIndex:1];
    NSRange dot = [plain rangeOfString:@"."];
    NSString *integerString = dot.location == NSNotFound ? plain : [plain substringToIndex:dot.location];
    NSString *fractionString = dot.location == NSNotFound ? nil : [plain substringFromIndex:dot.location + 1];
    NSMutableString *result = [[NSMutableString alloc] init];
    if (negative)
        [result appendString:@"-"];
    [result appendString:currencySymbol ?: @""];
    [result appendString:TGWalletGroupedInteger((uint64_t)strtoull(integerString.UTF8String, NULL, 10))];
    if (fractionString.length != 0)
    {
        [result appendString:TGWalletDecimalSeparator()];
        [result appendString:fractionString];
    }
    return result;
}

NSArray *TGWalletAddressGroups(NSString *address)
{
    NSMutableArray *groups = [[NSMutableArray alloc] init];
    NSUInteger index = 0;
    while (index < address.length)
    {
        NSUInteger length = MIN((NSUInteger)4, address.length - index);
        [groups addObject:[address substringWithRange:NSMakeRange(index, length)]];
        index += length;
    }
    return groups;
}

NSString *TGWalletFormattedCardAddress(NSString *address)
{
    NSArray *groups = TGWalletAddressGroups(address ?: @"");
    NSUInteger splitIndex = MIN((NSUInteger)6, groups.count);
    NSString *firstLine = [[groups subarrayWithRange:NSMakeRange(0, splitIndex)] componentsJoinedByString:@" "];
    NSString *secondLine = [[groups subarrayWithRange:NSMakeRange(splitIndex, groups.count - splitIndex)] componentsJoinedByString:@" "];
    if (secondLine.length == 0)
        return firstLine;
    return [[NSString alloc] initWithFormat:@"%@\n%@", firstLine, secondLine];
}

static SVariable *TGWalletGramUsdRateVariable = nil;
static bool TGWalletGramUsdRateRequested = false;

@implementation TGWalletSignals

+ (SSignal *)gramUsdRate
{
    @synchronized ([TGWalletSignals class])
    {
        if (TGWalletGramUsdRateVariable == nil)
        {
            TGWalletGramUsdRateVariable = [[SVariable alloc] init];
            [TGWalletGramUsdRateVariable set:[SSignal single:[NSNull null]]];
        }
        if (!TGWalletGramUsdRateRequested)
        {
            TGWalletGramUsdRateRequested = true;
            [[TGTLDynamicRpc requestSignalWithMethod:@"help.getAppConfig" parameters:@{@"hash": @0}] startWithNext:^(TGTLDynamicObject *result)
            {
                if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"help.appConfig"])
                    return;
                TGTLDynamicObject *config = [result objectField:@"config"];
                for (TGTLDynamicObject *entry in [config arrayField:@"value"])
                {
                    if (![entry isKindOfClass:[TGTLDynamicObject class]] || ![[entry stringField:@"key"] isEqualToString:@"ton_usd_rate"])
                        continue;
                    TGTLDynamicObject *value = [entry objectField:@"value"];
                    if (![value isConstructor:@"jsonNumber"])
                        continue;
                    double rate = [value doubleField:@"value"];
                    if (isfinite(rate) && rate > 0.0)
                        [TGWalletGramUsdRateVariable set:[SSignal single:@(rate)]];
                }
            } error:^(__unused id error)
            {
                @synchronized ([TGWalletSignals class])
                {
                    TGWalletGramUsdRateRequested = false;
                }
            } completed:nil];
        }
        return [TGWalletGramUsdRateVariable.signal map:^id(id next)
        {
            return [next isKindOfClass:[NSNumber class]] ? next : nil;
        }];
    }
}

@end
