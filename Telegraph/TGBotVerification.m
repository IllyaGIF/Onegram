#import "TGBotVerification.h"

#import "TGTLDynamic.h"

@implementation TGBotVerification

+ (TGBotVerification *)botVerificationWithDesc:(id)desc
{
    if (![desc isKindOfClass:[TGTLDynamicObject class]] || ![(TGTLDynamicObject *)desc isConstructor:@"botVerification"])
        return nil;
    TGTLDynamicObject *description = [(TGTLDynamicObject *)desc objectField:@"description"];
    return [[TGBotVerification alloc] initWithIconId:[(TGTLDynamicObject *)desc int64Field:@"icon"] text:[description stringField:@"text"]];
}

- (instancetype)initWithIconId:(int64_t)iconId text:(NSString *)text
{
    self = [super init];
    if (self != nil)
    {
        _iconId = iconId;
        _text = text;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    return [self initWithIconId:[coder decodeInt64ForCKey:"i"] text:[coder decodeStringForCKey:"t"]];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    [coder encodeInt64:_iconId forCKey:"i"];
    [coder encodeString:_text forCKey:"t"];
}

- (BOOL)isEqual:(id)object
{
    if (object == self)
        return YES;
    if (![object isKindOfClass:[TGBotVerification class]])
        return NO;
    TGBotVerification *other = object;
    return _iconId == other->_iconId && TGStringCompare(_text, other->_text);
}

- (NSUInteger)hash
{
    return (NSUInteger)_iconId ^ _text.hash;
}

@end
