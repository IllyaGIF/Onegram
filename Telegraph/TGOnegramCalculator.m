#import "TGOnegramCalculator.h"

#import <math.h>

#import "TGOnegramCurrencyRates.h"

typedef struct {
    const unichar *characters;
    NSUInteger length;
    NSUInteger position;
    bool failed;
    NSUInteger operators;
    NSUInteger depth;
} TGOnegramCalculatorState;

static double TGOnegramCalculatorExpression(TGOnegramCalculatorState *state);

static void TGOnegramCalculatorSkipSpaces(TGOnegramCalculatorState *state)
{
    while (state->position < state->length && (state->characters[state->position] == ' ' || state->characters[state->position] == 0xa0))
        state->position++;
}

static unichar TGOnegramCalculatorPeek(TGOnegramCalculatorState *state)
{
    TGOnegramCalculatorSkipSpaces(state);
    return state->position < state->length ? state->characters[state->position] : 0;
}

static double TGOnegramCalculatorNumber(TGOnegramCalculatorState *state)
{
    TGOnegramCalculatorSkipSpaces(state);
    double value = 0.0;
    double fraction = 0.0;
    double scale = 1.0;
    bool hasDigits = false;
    bool afterSeparator = false;
    while (state->position < state->length)
    {
        unichar c = state->characters[state->position];
        if (c >= '0' && c <= '9')
        {
            hasDigits = true;
            if (afterSeparator)
            {
                scale /= 10.0;
                fraction += (c - '0') * scale;
            }
            else
                value = value * 10.0 + (c - '0');
        }
        else if ((c == '.' || c == ',') && !afterSeparator)
            afterSeparator = true;
        else
            break;
        state->position++;
    }
    if (!hasDigits)
        state->failed = true;
    return value + fraction;
}

static double TGOnegramCalculatorPrimary(TGOnegramCalculatorState *state)
{
    unichar c = TGOnegramCalculatorPeek(state);
    if (c == '(')
    {
        if (++state->depth > 64)
        {
            state->failed = true;
            return 0.0;
        }
        state->position++;
        double value = TGOnegramCalculatorExpression(state);
        if (TGOnegramCalculatorPeek(state) != ')')
            state->failed = true;
        else
            state->position++;
        state->depth--;
        return value;
    }
    if (c == '-' || c == 0x2212 || c == '+')
    {
        state->position++;
        state->operators++;
        double value = TGOnegramCalculatorPrimary(state);
        return c == '+' ? value : -value;
    }
    return TGOnegramCalculatorNumber(state);
}

static double TGOnegramCalculatorPower(TGOnegramCalculatorState *state)
{
    double base = TGOnegramCalculatorPrimary(state);
    if (TGOnegramCalculatorPeek(state) == '^')
    {
        state->position++;
        state->operators++;
        double exponent = TGOnegramCalculatorPower(state);
        return pow(base, exponent);
    }
    return base;
}

static double TGOnegramCalculatorTerm(TGOnegramCalculatorState *state)
{
    double value = TGOnegramCalculatorPower(state);
    while (!state->failed)
    {
        unichar c = TGOnegramCalculatorPeek(state);
        if (c == '*' || c == 0xd7 || c == 0x2217)
        {
            state->position++;
            state->operators++;
            value *= TGOnegramCalculatorPower(state);
        }
        else if (c == '/' || c == 0xf7 || c == ':')
        {
            state->position++;
            state->operators++;
            double divisor = TGOnegramCalculatorPower(state);
            if (divisor == 0.0)
                state->failed = true;
            else
                value /= divisor;
        }
        else if (c == '%')
        {
            state->position++;
            state->operators++;
            double divisor = TGOnegramCalculatorPower(state);
            if (divisor == 0.0)
                state->failed = true;
            else
                value = fmod(value, divisor);
        }
        else
            break;
    }
    return value;
}

static double TGOnegramCalculatorExpression(TGOnegramCalculatorState *state)
{
    double value = TGOnegramCalculatorTerm(state);
    while (!state->failed)
    {
        unichar c = TGOnegramCalculatorPeek(state);
        if (c == '+')
        {
            state->position++;
            state->operators++;
            value += TGOnegramCalculatorTerm(state);
        }
        else if (c == '-' || c == 0x2212)
        {
            state->position++;
            state->operators++;
            value -= TGOnegramCalculatorTerm(state);
        }
        else
            break;
    }
    return value;
}

@implementation TGOnegramCalculator

+ (NSString *)formattedValue:(double)value
{
    if (value == 0.0)
        return @"0";
    double rounded = round(value);
    if (fabs(value - rounded) < 1e-9 && fabs(rounded) < 1e15)
        return [[NSString alloc] initWithFormat:@"%.0f", rounded];
    NSString *string = [[NSString alloc] initWithFormat:@"%.10g", value];
    return string;
}

+ (NSString *)resultForExpression:(NSString *)expression
{
    NSUInteger length = expression.length;
    if (length == 0 || length > 256)
        return nil;
    unichar *characters = (unichar *)malloc(sizeof(unichar) * length);
    [expression getCharacters:characters range:NSMakeRange(0, length)];
    TGOnegramCalculatorState state = {characters, length, 0, false, 0, 0};
    double value = TGOnegramCalculatorExpression(&state);
    TGOnegramCalculatorSkipSpaces(&state);
    bool valid = !state.failed && state.position == state.length && state.operators != 0 && !isnan(value) && !isinf(value);
    free(characters);
    return valid ? [self formattedValue:value] : nil;
}

+ (NSDictionary *)units
{
    static NSDictionary *units = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        units = @{
            @"mm": @[@"length", @0.001], @"cm": @[@"length", @0.01], @"m": @[@"length", @1.0], @"km": @[@"length", @1000.0],
            @"in": @[@"length", @0.0254], @"inch": @[@"length", @0.0254], @"ft": @[@"length", @0.3048], @"yd": @[@"length", @0.9144], @"mi": @[@"length", @1609.344], @"nmi": @[@"length", @1852.0],
            @"мм": @[@"length", @0.001], @"см": @[@"length", @0.01], @"м": @[@"length", @1.0], @"км": @[@"length", @1000.0], @"миль": @[@"length", @1609.344], @"фут": @[@"length", @0.3048],
            @"mg": @[@"mass", @0.000001], @"g": @[@"mass", @0.001], @"kg": @[@"mass", @1.0], @"t": @[@"mass", @1000.0], @"lb": @[@"mass", @0.45359237], @"lbs": @[@"mass", @0.45359237], @"oz": @[@"mass", @0.028349523125],
            @"мг": @[@"mass", @0.000001], @"г": @[@"mass", @0.001], @"кг": @[@"mass", @1.0], @"т": @[@"mass", @1000.0],
            @"ml": @[@"volume", @0.001], @"l": @[@"volume", @1.0], @"gal": @[@"volume", @3.785411784], @"qt": @[@"volume", @0.946352946], @"pt": @[@"volume", @0.473176473], @"floz": @[@"volume", @0.0295735295625],
            @"мл": @[@"volume", @0.001], @"л": @[@"volume", @1.0],
            @"kmh": @[@"speed", @(1.0 / 3.6)], @"km/h": @[@"speed", @(1.0 / 3.6)], @"mph": @[@"speed", @0.44704], @"ms": @[@"speed", @1.0], @"m/s": @[@"speed", @1.0], @"kn": @[@"speed", @(1852.0 / 3600.0)], @"км/ч": @[@"speed", @(1.0 / 3.6)],
            @"b": @[@"data", @1.0], @"kb": @[@"data", @1024.0], @"mb": @[@"data", @1048576.0], @"gb": @[@"data", @1073741824.0], @"tb": @[@"data", @1099511627776.0],
            @"кб": @[@"data", @1024.0], @"мб": @[@"data", @1048576.0], @"гб": @[@"data", @1073741824.0], @"тб": @[@"data", @1099511627776.0],
            @"c": @[@"temperature", @0], @"f": @[@"temperature", @1], @"k": @[@"temperature", @2], @"°c": @[@"temperature", @0], @"°f": @[@"temperature", @1], @"°с": @[@"temperature", @0]
        };
    });
    return units;
}

+ (NSString *)unitConversionForLine:(NSString *)line
{
    NSString *lower = [[line lowercaseString] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSArray *separators = @[@" in ", @" to ", @" в ", @" -> "];
    NSRange separator = NSMakeRange(NSNotFound, 0);
    for (NSString *candidate in separators)
    {
        NSRange range = [lower rangeOfString:candidate options:NSBackwardsSearch];
        if (range.location != NSNotFound && (separator.location == NSNotFound || range.location > separator.location))
            separator = range;
    }
    if (separator.location == NSNotFound)
        return nil;
    NSString *source = [[lower substringToIndex:separator.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSString *targetUnit = [[lower substringFromIndex:separator.location + separator.length] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSRange lastSpace = [source rangeOfString:@" " options:NSBackwardsSearch];
    NSString *numberText = nil;
    NSString *sourceUnit = nil;
    if (lastSpace.location != NSNotFound)
    {
        NSString *candidateNumber = [source substringToIndex:lastSpace.location];
        NSRange numberStart = [candidateNumber rangeOfString:@" " options:NSBackwardsSearch];
        numberText = numberStart.location == NSNotFound ? candidateNumber : [candidateNumber substringFromIndex:numberStart.location + 1];
        sourceUnit = [source substringFromIndex:lastSpace.location + 1];
    }
    else if (source.length > 1 && [@"$€£¥₽₴₸₺₹₩" rangeOfString:[source substringToIndex:1]].location != NSNotFound)
    {
        sourceUnit = [source substringToIndex:1];
        numberText = [source substringFromIndex:1];
    }
    else
    {
        NSUInteger index = 0;
        NSCharacterSet *numeric = [NSCharacterSet characterSetWithCharactersInString:@"0123456789.,-"];
        while (index < source.length && [numeric characterIsMember:[source characterAtIndex:index]])
            index++;
        numberText = [source substringToIndex:index];
        sourceUnit = [source substringFromIndex:index];
    }
    numberText = [numberText stringByReplacingOccurrencesOfString:@"," withString:@"."];
    NSScanner *scanner = [NSScanner scannerWithString:numberText];
    double value = 0.0;
    if (numberText.length == 0 || ![scanner scanDouble:&value] || ![scanner isAtEnd])
        return nil;
    NSArray *from = [self units][sourceUnit];
    NSArray *to = [self units][targetUnit];
    if (from == nil || to == nil)
        return [TGOnegramCurrencyRates conversionOfAmount:value from:sourceUnit to:targetUnit];
    if (from == nil || to == nil || ![from[0] isEqualToString:to[0]])
        return nil;
    double result = 0.0;
    if ([from[0] isEqualToString:@"temperature"])
    {
        int fromKind = [from[1] intValue];
        int toKind = [to[1] intValue];
        double celsius = fromKind == 0 ? value : (fromKind == 1 ? (value - 32.0) * 5.0 / 9.0 : value - 273.15);
        result = toKind == 0 ? celsius : (toKind == 1 ? celsius * 9.0 / 5.0 + 32.0 : celsius + 273.15);
    }
    else
        result = value * [from[1] doubleValue] / [to[1] doubleValue];
    if (isnan(result) || isinf(result))
        return nil;
    double rounded = round(result * 10000.0) / 10000.0;
    return [[NSString alloc] initWithFormat:@"%@ %@", [self formattedValue:rounded], [[line substringFromIndex:line.length - targetUnit.length] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]];
}

+ (NSTimeZone *)timeZoneForName:(NSString *)name
{
    NSString *upper = [name uppercaseString];
    if ([upper isEqualToString:@"LOCAL"] || [upper isEqualToString:@"ЗДЕСЬ"])
        return [NSTimeZone localTimeZone];
    if ([upper isEqualToString:@"MSK"] || [upper isEqualToString:@"МСК"])
        return [NSTimeZone timeZoneWithName:@"Europe/Moscow"];
    if ([upper hasPrefix:@"UTC"] || [upper hasPrefix:@"GMT"])
    {
        NSString *offset = [upper substringFromIndex:3];
        if (offset.length == 0)
            return [NSTimeZone timeZoneForSecondsFromGMT:0];
        NSScanner *scanner = [NSScanner scannerWithString:[offset stringByReplacingOccurrencesOfString:@":" withString:@"."]];
        double hours = 0.0;
        if (![scanner scanDouble:&hours] || ![scanner isAtEnd] || fabs(hours) > 14.0)
            return nil;
        return [NSTimeZone timeZoneForSecondsFromGMT:(NSInteger)(hours * 3600.0)];
    }
    NSTimeZone *zone = [NSTimeZone timeZoneWithAbbreviation:upper];
    if (zone == nil && [name rangeOfString:@"/"].location != NSNotFound)
        zone = [NSTimeZone timeZoneWithName:name];
    return zone;
}

+ (NSString *)timeConversionForLine:(NSString *)line
{
    NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSArray *separators = @[@" in ", @" to ", @" в "];
    NSRange separator = NSMakeRange(NSNotFound, 0);
    for (NSString *candidate in separators)
    {
        NSRange range = [trimmed rangeOfString:candidate options:NSBackwardsSearch | NSCaseInsensitiveSearch];
        if (range.location != NSNotFound && (separator.location == NSNotFound || range.location > separator.location))
            separator = range;
    }
    if (separator.location == NSNotFound)
        return nil;
    NSArray *sourceParts = [[[trimmed substringToIndex:separator.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] componentsSeparatedByString:@" "];
    if (sourceParts.count < 2)
        return nil;
    NSString *timeText = sourceParts[sourceParts.count - 2];
    NSTimeZone *from = [self timeZoneForName:sourceParts.lastObject];
    NSTimeZone *to = [self timeZoneForName:[[trimmed substringFromIndex:separator.location + separator.length] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]];
    NSArray *timeParts = [timeText componentsSeparatedByString:@":"];
    if (from == nil || to == nil || timeParts.count != 2)
        return nil;
    NSString *hourText = timeParts[0];
    NSString *minuteText = timeParts[1];
    NSCharacterSet *nonDigits = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
    if (hourText.length == 0 || hourText.length > 2 || minuteText.length != 2 || [hourText rangeOfCharacterFromSet:nonDigits].location != NSNotFound || [minuteText rangeOfCharacterFromSet:nonDigits].location != NSNotFound)
        return nil;
    NSInteger hour = [hourText integerValue];
    NSInteger minute = [minuteText integerValue];
    if (hour > 23 || minute > 59)
        return nil;
    NSDate *now = [NSDate date];
    NSInteger minutes = hour * 60 + minute - [from secondsFromGMTForDate:now] / 60 + [to secondsFromGMTForDate:now] / 60;
    NSInteger dayShift = 0;
    while (minutes < 0)
    {
        minutes += 1440;
        dayShift--;
    }
    while (minutes >= 1440)
    {
        minutes -= 1440;
        dayShift++;
    }
    NSString *result = [[NSString alloc] initWithFormat:@"%02d:%02d", (int)(minutes / 60), (int)(minutes % 60)];
    if (dayShift != 0)
        result = [result stringByAppendingFormat:@" (%+d)", (int)dayShift];
    return result;
}

+ (NSString *)completionForText:(NSString *)text
{
    if (![text hasSuffix:@"="])
        return nil;
    NSString *body = [text substringToIndex:text.length - 1];
    NSRange lineBreak = [body rangeOfCharacterFromSet:[NSCharacterSet newlineCharacterSet] options:NSBackwardsSearch];
    NSString *line = lineBreak.location == NSNotFound ? body : [body substringFromIndex:lineBreak.location + 1];
    NSString *conversion = [self timeConversionForLine:line] ?: [self unitConversionForLine:line];
    if (conversion != nil)
        return conversion;
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"0123456789.,+-*/%^() \u00a0\u00d7\u00f7\u2212\u2217"];
    NSUInteger start = line.length;
    while (start > 0 && [allowed characterIsMember:[line characterAtIndex:start - 1]])
        start--;
    NSString *expression = [[line substringFromIndex:start] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (expression.length == 0)
        return nil;
    return [self resultForExpression:expression];
}

@end
