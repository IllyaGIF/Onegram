#import "TGStarsAmount.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTLDynamic.h"

static const int64_t TGStarsAmountNanosInUnit = 1000000000LL;

@implementation TGStarsAmount

+ (instancetype)starsWithValue:(int64_t)value
{
    return [[self alloc] initWithTon:false value:value nanos:0];
}

+ (instancetype)tonWithNanotons:(int64_t)nanotons
{
    return [[self alloc] initWithTon:true value:nanotons nanos:0];
}

- (instancetype)initWithTon:(bool)isTon value:(int64_t)value nanos:(int32_t)nanos
{
    self = [super init];
    if (self != nil)
    {
        _isTon = isTon;
        _value = value;
        _nanos = nanos;
    }
    return self;
}

- (instancetype)initWithTelegraphObject:(TGTLDynamicObject *)object
{
    if (![object isKindOfClass:[TGTLDynamicObject class]])
        return nil;
    if ([object isConstructor:@"starsTonAmount"])
        return [self initWithTon:true value:[object int64Field:@"amount"] nanos:0];
    if ([object isConstructor:@"starsAmount"])
        return [self initWithTon:false value:[object int64Field:@"amount"] nanos:[object int32Field:@"nanos"]];
    return nil;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    return [self initWithTon:[coder decodeBoolForKey:@"ton"] value:[coder decodeInt64ForKey:@"value"] nanos:[coder decodeInt32ForKey:@"nanos"]];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeBool:_isTon forKey:@"ton"];
    [coder encodeInt64:_value forKey:@"value"];
    [coder encodeInt32:_nanos forKey:@"nanos"];
}

- (id)copyWithZone:(NSZone *)__unused zone
{
    return self;
}

- (BOOL)isEqual:(id)object
{
    if (![object isKindOfClass:[TGStarsAmount class]])
        return false;
    TGStarsAmount *other = object;
    return other.isTon == _isTon && other.value == _value && other.nanos == _nanos;
}

- (NSUInteger)hash
{
    return (NSUInteger)(_value * 31 + _nanos + (_isTon ? 1 : 0));
}

- (TGTLDynamicObject *)telegraphObject
{
    if (_isTon)
        return [TGTLDynamicObject objectWithConstructor:@"starsTonAmount" fields:@{@"amount": @(_value)}];
    return [TGTLDynamicObject objectWithConstructor:@"starsAmount" fields:@{@"amount": @(_value), @"nanos": @(_nanos)}];
}

- (bool)isZero
{
    return _value == 0 && _nanos == 0;
}

- (NSString *)numberText
{
    int64_t whole = _isTon ? _value / TGStarsAmountNanosInUnit : _value;
    int64_t fraction = _isTon ? llabs(_value % TGStarsAmountNanosInUnit) : abs(_nanos);
    if (fraction == 0)
        return [[NSString alloc] initWithFormat:@"%lld", whole];
    NSString *digits = [[NSString alloc] initWithFormat:@"%09lld", fraction];
    NSUInteger length = MIN((NSUInteger)3, digits.length);
    while (length > 0 && [digits characterAtIndex:length - 1] == '0')
        length--;
    bool negative = _value < 0 || _nanos < 0;
    NSString *wholeText = [[NSString alloc] initWithFormat:@"%@%lld", negative ? @"-" : @"", (int64_t)llabs(whole)];
    if (length == 0)
        return wholeText;
    return [[NSString alloc] initWithFormat:@"%@.%@", wholeText, [digits substringToIndex:length]];
}

- (NSString *)localizedText
{
    bool isOne = _isTon ? _value == TGStarsAmountNanosInUnit : (_value == 1 && _nanos == 0);
    NSString *format = [effectiveLocalization() getPluralized:_isTon ? @"Chat.PostApproval.DetailStatus.TonAmount" : @"Chat.PostApproval.DetailStatus.StarsAmount" count:isOne ? 1 : 100];
    return [format stringByReplacingOccurrencesOfString:@"#" withString:[self numberText]];
}

@end
