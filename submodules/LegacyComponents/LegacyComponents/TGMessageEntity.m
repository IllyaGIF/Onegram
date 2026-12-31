#import "TGMessageEntity.h"

#import "PSKeyValueCoder.h"

@implementation TGMessageEntity

- (instancetype)initWithRange:(NSRange)range
{
    self = [super init];
    if (self != nil)
    {
        _range = range;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    return [self initWithRange:NSMakeRange([coder decodeInt32ForCKey:"r.s"], [coder decodeInt32ForCKey:"r.l"])];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    [coder encodeInt32:(int32_t)_range.location forCKey:"r.s"];
    [coder encodeInt32:(int32_t)_range.length forCKey:"r.l"];
}

- (instancetype)initWithCoder:(NSCoder *)aDecoder {
    return [self initWithRange:NSMakeRange([aDecoder decodeInt32ForKey:@"r.s"], [aDecoder decodeInt32ForKey:@"r.l"])];
}

- (void)encodeWithCoder:(NSCoder *)aCoder {
    [aCoder encodeInt32:(int32_t)_range.location forKey:@"r.s"];
    [aCoder encodeInt32:(int32_t)_range.length forKey:@"r.l"];
}

- (BOOL)isEqual:(id)object
{
    return [object class] == [self class] && ((TGMessageEntity *)object)->_range.location == _range.location && ((TGMessageEntity *)object)->_range.length == _range.length;
}

- (NSUInteger)hash
{
    return _range.location ^ (_range.length << 16);
}

@end

@implementation TGMessageEntityUnderline

@end

@implementation TGMessageEntityStrikethrough

@end

@implementation TGMessageEntitySpoiler

@end

@implementation TGMessageEntityBlockquote

@end

@implementation TGMessageEntityFormattedDate

- (instancetype)initWithRange:(NSRange)range date:(int32_t)date formatFlags:(int32_t)formatFlags
{
    self = [super initWithRange:range];
    if (self != nil)
    {
        _date = date;
        _formatFlags = formatFlags;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    self = [super initWithKeyValueCoder:coder];
    if (self != nil)
    {
        _date = [coder decodeInt32ForCKey:"date"];
        _formatFlags = [coder decodeInt32ForCKey:"formatFlags"];
    }
    return self;
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    [super encodeWithKeyValueCoder:coder];
    [coder encodeInt32:_date forCKey:"date"];
    [coder encodeInt32:_formatFlags forCKey:"formatFlags"];
}

- (instancetype)initWithCoder:(NSCoder *)aDecoder
{
    self = [super initWithCoder:aDecoder];
    if (self != nil)
    {
        _date = [aDecoder decodeInt32ForKey:@"date"];
        _formatFlags = [aDecoder decodeInt32ForKey:@"formatFlags"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)aCoder
{
    [super encodeWithCoder:aCoder];
    [aCoder encodeInt32:_date forKey:@"date"];
    [aCoder encodeInt32:_formatFlags forKey:@"formatFlags"];
}

- (BOOL)isEqual:(id)object
{
    return [super isEqual:object] && ((TGMessageEntityFormattedDate *)object)->_date == _date && ((TGMessageEntityFormattedDate *)object)->_formatFlags == _formatFlags;
}

- (NSUInteger)hash
{
    return [super hash] ^ (NSUInteger)_date;
}

@end

@implementation TGMessageEntityCustomEmoji

- (instancetype)initWithRange:(NSRange)range documentId:(int64_t)documentId
{
    self = [super initWithRange:range];
    if (self != nil)
    {
        _documentId = documentId;
    }
    return self;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    self = [super initWithKeyValueCoder:coder];
    if (self != nil)
    {
        _documentId = [coder decodeInt64ForCKey:"documentId"];
    }
    return self;
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    [super encodeWithKeyValueCoder:coder];
    [coder encodeInt64:_documentId forCKey:"documentId"];
}

- (instancetype)initWithCoder:(NSCoder *)aDecoder
{
    self = [super initWithCoder:aDecoder];
    if (self != nil)
    {
        _documentId = [aDecoder decodeInt64ForKey:@"documentId"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)aCoder
{
    [super encodeWithCoder:aCoder];
    [aCoder encodeInt64:_documentId forKey:@"documentId"];
}

- (BOOL)isEqual:(id)object
{
    return [super isEqual:object] && ((TGMessageEntityCustomEmoji *)object)->_documentId == _documentId;
}

- (NSUInteger)hash
{
    return [super hash] ^ (NSUInteger)_documentId;
}

@end
