#import "TGDiceMediaAttachment.h"

#import "TGTLDynamic.h"

@implementation TGDiceMediaAttachment

- (instancetype)init
{
    self = [super init];
    if (self != nil)
        self.type = TGDiceMediaAttachmentType;
    return self;
}

- (instancetype)initWithEmoji:(NSString *)emoji value:(int32_t)value
{
    self = [self init];
    if (self != nil)
    {
        _emoji = [emoji copy] ?: @"🎲";
        _value = value;
    }
    return self;
}

- (instancetype)initWithTelegraphObject:(TGTLDynamicObject *)object
{
    self = [self initWithEmoji:[object stringField:@"emoticon"] value:[object int32Field:@"value"]];
    if (self != nil)
    {
        TGTLDynamicObject *outcome = [object objectField:@"game_outcome"];
        _hasStake = outcome != nil;
        _stakeNanotons = [outcome int64Field:@"stake_ton_amount"];
        _outcomeNanotons = [outcome int64Field:@"ton_amount"];
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [self initWithEmoji:[coder decodeObjectForKey:@"emoji"] value:[coder decodeInt32ForKey:@"value"]];
    if (self != nil)
    {
        _hasStake = [coder decodeBoolForKey:@"hasStake"];
        _stakeNanotons = [coder decodeInt64ForKey:@"stake"];
        _outcomeNanotons = [coder decodeInt64ForKey:@"outcome"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_emoji forKey:@"emoji"];
    [coder encodeInt32:_value forKey:@"value"];
    [coder encodeBool:_hasStake forKey:@"hasStake"];
    [coder encodeInt64:_stakeNanotons forKey:@"stake"];
    [coder encodeInt64:_outcomeNanotons forKey:@"outcome"];
}

- (NSUInteger)hash
{
    return [_emoji hash] ^ (NSUInteger)_value;
}

- (BOOL)isEqual:(id)object
{
    if (![object isKindOfClass:[TGDiceMediaAttachment class]])
        return false;
    TGDiceMediaAttachment *other = object;
    return _value == other->_value && _outcomeNanotons == other->_outcomeNanotons && _hasStake == other->_hasStake && [_emoji isEqualToString:other->_emoji];
}

- (NSString *)previewText
{
    return _emoji;
}

- (TGStructuredMediaAttachment *)attachmentForSending
{
    return [[TGDiceMediaAttachment alloc] initWithEmoji:_emoji value:0];
}

- (TGTLDynamicObject *)telegraphInputMedia
{
    return [TGTLDynamicObject objectWithConstructor:@"inputMediaDice" fields:@{@"emoticon": _emoji}];
}

- (bool)isSlotMachine
{
    return [_emoji isEqualToString:@"🎰"];
}

@end
