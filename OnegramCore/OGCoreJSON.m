#import "OGCoreSupport.h"
#import "OGCoreJSON.h"
#include <math.h>

@interface OGCoreJSONParser : NSObject {
    NSString *_text;
    NSUInteger _index;
    NSUInteger _length;
    NSUInteger _depth;
    NSError *_error;
}
- (id)initWithData:(NSData *)data;
- (id)parse;
- (NSError *)error;
@end

@implementation OGCoreJSONParser

- (id)initWithData:(NSData *)data {
    self = [super init];
    if (self) {
        _text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        _length = [_text length];
    }
    return self;
}

- (void)dealloc {
    [_text release];
    [_error release];
    [super dealloc];
}

- (NSError *)error { return _error; }

- (void)setErrorText:(NSString *)text {
    if (_error) return;
    NSDictionary *info = [NSDictionary dictionaryWithObject:(text ? text : @"Invalid JSON") forKey:NSLocalizedDescriptionKey];
    _error = [[NSError errorWithDomain:@"OGCoreJSON" code:1 userInfo:info] retain];
}

- (void)skipSpace {
    while (_index < _length) {
        unichar c = [_text characterAtIndex:_index];
        if (c != ' ' && c != '\t' && c != '\r' && c != '\n') break;
        _index++;
    }
}

- (BOOL)consume:(unichar)c {
    [self skipSpace];
    if (_index >= _length || [_text characterAtIndex:_index] != c) return NO;
    _index++;
    return YES;
}

- (NSString *)parseString {
    [self skipSpace];
    if (_index >= _length || [_text characterAtIndex:_index] != '"') {
        [self setErrorText:@"Expected string"];
        return nil;
    }
    _index++;
    NSMutableString *out = [NSMutableString string];
    while (_index < _length) {
        NSUInteger start = _index;
        unichar c = 0;
        while (_index < _length) {
            c = [_text characterAtIndex:_index];
            if (c == '"' || c == '\\') break;
            _index++;
        }
        if (_index > start) [out appendString:[_text substringWithRange:NSMakeRange(start, _index - start)]];
        if (_index >= _length) break;
        _index++;
        if (c == '"') return out;
        if (_index >= _length) break;
        c = [_text characterAtIndex:_index++];
        switch (c) {
            case '"':
            case '\\':
            case '/': break;
            case 'b': c = '\b'; break;
            case 'f': c = '\f'; break;
            case 'n': c = '\n'; break;
            case 'r': c = '\r'; break;
            case 't': c = '\t'; break;
            case 'u':
                if (![self parseUnicodeEscape:&c]) {
                    [self setErrorText:@"Invalid unicode escape"];
                    return nil;
                }
                break;
            default:
                [self setErrorText:@"Invalid escape"];
                return nil;
        }
        CFStringAppendCharacters((CFMutableStringRef)out, &c, 1);
    }
    [self setErrorText:@"Unterminated string"];
    return nil;
}

- (BOOL)parseUnicodeEscape:(unichar *)character {
    if (_length - _index < 4) return NO;
    unsigned value = 0;
    for (NSUInteger i = 0; i < 4; i++) {
        unichar digit = [_text characterAtIndex:_index++];
        value <<= 4;
        if (digit >= '0' && digit <= '9') value |= digit - '0';
        else if (digit >= 'a' && digit <= 'f') value |= digit - 'a' + 10;
        else if (digit >= 'A' && digit <= 'F') value |= digit - 'A' + 10;
        else return NO;
    }
    *character = (unichar)value;
    return YES;
}

- (NSUInteger)skipDigits {
    NSUInteger start = _index;
    while (_index < _length) {
        unichar c = [_text characterAtIndex:_index];
        if (c < '0' || c > '9') break;
        _index++;
    }
    return _index - start;
}

- (BOOL)skipCharacter:(unichar)first orCharacter:(unichar)second {
    if (_index >= _length) return NO;
    unichar c = [_text characterAtIndex:_index];
    if (c != first && c != second) return NO;
    _index++;
    return YES;
}

- (id)parseNumber {
    static const NSUInteger exactIntegerDigits = 18;
    [self skipSpace];
    NSUInteger start = _index;
    [self skipCharacter:'-' orCharacter:'-'];
    NSUInteger integerDigits = [self skipDigits];
    BOOL valid = integerDigits > 0;
    BOOL integral = YES;
    if (valid && [self skipCharacter:'.' orCharacter:'.']) {
        integral = NO;
        valid = [self skipDigits] > 0;
    }
    if (valid && [self skipCharacter:'e' orCharacter:'E']) {
        integral = NO;
        [self skipCharacter:'+' orCharacter:'-'];
        valid = [self skipDigits] > 0;
    }
    if (!valid) {
        [self setErrorText:@"Expected number"];
        return nil;
    }
    NSString *text = [_text substringWithRange:NSMakeRange(start, _index - start)];
    return integral && integerDigits <= exactIntegerDigits ? [NSNumber numberWithLongLong:[text longLongValue]]
                                                           : [NSNumber numberWithDouble:[text doubleValue]];
}

- (id)parseValue {
    if (_depth >= 64) {
        [self setErrorText:@"JSON nesting limit exceeded"];
        return nil;
    }
    _depth++;
    id result = [self parseNode];
    _depth--;
    return result;
}

- (id)parseNode {
    [self skipSpace];
    if (_index >= _length) {
        [self setErrorText:@"Unexpected end of JSON"];
        return nil;
    }
    unichar c = [_text characterAtIndex:_index];
    if (c == '"') return [self parseString];
    if (c == '{') {
        _index++;
        NSMutableDictionary *dict = [NSMutableDictionary dictionary];
        [self skipSpace];
        if ([self consume:'}']) return dict;
        while (!_error) {
            NSString *key = [self parseString];
            if (!key || ![self consume:':']) {
                [self setErrorText:@"Expected ':'"];
                return nil;
            }
            id value = [self parseValue];
            if (!value) return nil;
            [dict setObject:value forKey:key];
            if ([self consume:'}']) return dict;
            if (![self consume:',']) {
                [self setErrorText:@"Expected ','"];
                return nil;
            }
        }
        return nil;
    }
    if (c == '[') {
        _index++;
        NSMutableArray *array = [NSMutableArray array];
        [self skipSpace];
        if ([self consume:']']) return array;
        while (!_error) {
            id value = [self parseValue];
            if (!value) return nil;
            [array addObject:value];
            if ([self consume:']']) return array;
            if (![self consume:',']) {
                [self setErrorText:@"Expected ','"];
                return nil;
            }
        }
        return nil;
    }
    if ([self skipLiteral:@"true"]) return [NSNumber numberWithBool:YES];
    if ([self skipLiteral:@"false"]) return [NSNumber numberWithBool:NO];
    if ([self skipLiteral:@"null"]) return [NSNull null];
    return [self parseNumber];
}

- (BOOL)skipLiteral:(NSString *)literal {
    if (_length - _index < literal.length ||
        [_text compare:literal options:NSLiteralSearch range:NSMakeRange(_index, literal.length)] != NSOrderedSame) return NO;
    _index += literal.length;
    return YES;
}

- (id)parse {
    if (!_text) {
        [self setErrorText:@"Input is not UTF-8"];
        return nil;
    }
    id value = [self parseValue];
    [self skipSpace];
    if (value && _index != _length) {
        [self setErrorText:@"Trailing JSON data"];
        return nil;
    }
    return value;
}

@end

id OGCoreJSONObjectWithData(NSData *data, NSError **error) {
    OGCoreJSONParser *parser = [[OGCoreJSONParser alloc] initWithData:data];
    id value = [[parser parse] retain];
    NSError *parseError = [[parser error] retain];
    [parser release];
    if (error) *error = [parseError autorelease];
    else [parseError release];
    return [value autorelease];
}

static NSError *OGCoreJSONMakeError(NSString *message) {
    NSDictionary *info = [NSDictionary dictionaryWithObject:(message ? message : @"Invalid JSON object")
                                                       forKey:NSLocalizedDescriptionKey];
    return [NSError errorWithDomain:@"OGCoreJSON" code:2 userInfo:info];
}

static BOOL OGCoreJSONAppendEscapedString(NSMutableString *out, NSString *value) {
    if (!out || !value) return NO;
    [out appendString:@"\""];
    NSUInteger length = [value length];
    NSUInteger i;
    for (i = 0; i < length; i++) {
        unichar c = [value characterAtIndex:i];
        switch (c) {
            case '"': [out appendString:@"\\\""]; break;
            case '\\': [out appendString:@"\\\\"]; break;
            case '\b': [out appendString:@"\\b"]; break;
            case '\f': [out appendString:@"\\f"]; break;
            case '\n': [out appendString:@"\\n"]; break;
            case '\r': [out appendString:@"\\r"]; break;
            case '\t': [out appendString:@"\\t"]; break;
            default:
                if (c < 0x20) [out appendFormat:@"\\u%04x", (unsigned)c];
                else [out appendFormat:@"%C", c];
                break;
        }
    }
    [out appendString:@"\""];
    return YES;
}

static BOOL OGCoreJSONAppendValue(NSMutableString *out, id object, NSError **error) {
    if (!object || object == [NSNull null]) {
        [out appendString:@"null"];
        return YES;
    }
    if ([object isKindOfClass:[NSString class]]) {
        return OGCoreJSONAppendEscapedString(out, object);
    }
    if (CFGetTypeID((CFTypeRef)object) == CFBooleanGetTypeID()) {
        [out appendString:[(NSNumber *)object boolValue] ? @"true" : @"false"];
        return YES;
    }
    if ([object isKindOfClass:[NSNumber class]]) {
        double number = [(NSNumber *)object doubleValue];
        if (isnan(number) || isinf(number)) {
            if (error) *error = OGCoreJSONMakeError(@"JSON cannot represent a non-finite number");
            return NO;
        }
        [out appendString:[(NSNumber *)object stringValue]];
        return YES;
    }
    if ([object isKindOfClass:[NSArray class]]) {
        [out appendString:@"["];
        NSUInteger count = [(NSArray *)object count];
        NSUInteger i;
        for (i = 0; i < count; i++) {
            if (i != 0) [out appendString:@","];
            if (!OGCoreJSONAppendValue(out, [(NSArray *)object objectAtIndex:i], error)) return NO;
        }
        [out appendString:@"]"];
        return YES;
    }
    if ([object isKindOfClass:[NSDictionary class]]) {
        [out appendString:@"{"];
        NSArray *keys = [(NSDictionary *)object allKeys];
        NSUInteger count = [keys count];
        NSUInteger i;
        for (i = 0; i < count; i++) {
            id key = [keys objectAtIndex:i];
            if (![key isKindOfClass:[NSString class]]) {
                if (error) *error = OGCoreJSONMakeError(@"JSON dictionary key is not a string");
                return NO;
            }
            if (i != 0) [out appendString:@","];
            OGCoreJSONAppendEscapedString(out, key);
            [out appendString:@":"];
            if (!OGCoreJSONAppendValue(out, [(NSDictionary *)object objectForKey:key], error)) return NO;
        }
        [out appendString:@"}"];
        return YES;
    }
    if (error) *error = OGCoreJSONMakeError([NSString stringWithFormat:@"Unsupported JSON class: %@", NSStringFromClass([object class])]);
    return NO;
}

NSData *OGCoreJSONDataWithObject(id object, NSError **error) {
    NSMutableString *json = [NSMutableString string];
    NSError *localError = nil;
    if (!OGCoreJSONAppendValue(json, object, &localError)) {
        if (error) *error = localError;
        return nil;
    }
    NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
    if (!data && error) *error = OGCoreJSONMakeError(@"Could not encode JSON as UTF-8");
    return data;
}
