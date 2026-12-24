#import "OGCoreYAML.h"

typedef struct {
    NSUInteger indent;
    NSString *text;
} OGYAMLLine;

typedef struct {
    NSInteger depth;
    unichar quote;
} OGYAMLBalance;

enum { OGYAMLNestingLimit = 64 };

@interface OGYAMLParser : NSObject {
    OGYAMLLine *_lines;
    NSUInteger _count;
    NSUInteger _index;
    NSUInteger _depth;
    BOOL _nestingExceeded;
}
- (id)initWithString:(NSString *)string;
- (id)parseDocument;
@end

static BOOL OGYAMLOpensQuote(NSString *text, NSUInteger index) {
    while (index > 0) {
        unichar previous = [text characterAtIndex:--index];
        if (previous == ' ' || previous == '\t') continue;
        return previous == '{' || previous == '[' || previous == ',' || previous == ':' || previous == '-';
    }
    return YES;
}

static BOOL OGYAMLScanQuote(NSString *text, NSUInteger *index, unichar *quote) {
    unichar c = [text characterAtIndex:*index];
    if (!*quote) {
        if ((c != '"' && c != '\'') || !OGYAMLOpensQuote(text, *index)) return NO;
        *quote = c;
        return YES;
    }
    BOOL escaped = *quote == '"' ? c == '\\'
        : c == '\'' && *index + 1 < text.length && [text characterAtIndex:*index + 1] == '\'';
    if (escaped) (*index)++;
    else if (c == *quote) *quote = 0;
    return YES;
}

static NSString *OGYAMLStripComment(NSString *line) {
    unichar quote = 0;
    for (NSUInteger i = 0; i < line.length; i++) {
        if (OGYAMLScanQuote(line, &i, &quote) || [line characterAtIndex:i] != '#') continue;
        if (i == 0 || [line characterAtIndex:i - 1] == ' ' || [line characterAtIndex:i - 1] == '\t') return [line substringToIndex:i];
    }
    return line;
}

static id OGYAMLScalar(NSString *text) {
    NSString *value = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (!value.length || [value isEqualToString:@"~"] || [value isEqualToString:@"null"] || [value isEqualToString:@"Null"] || [value isEqualToString:@"NULL"])
        return [NSNull null];
    if ([value isEqualToString:@"true"] || [value isEqualToString:@"True"] || [value isEqualToString:@"TRUE"]) return [NSNumber numberWithBool:YES];
    if ([value isEqualToString:@"false"] || [value isEqualToString:@"False"] || [value isEqualToString:@"FALSE"]) return [NSNumber numberWithBool:NO];
    NSCharacterSet *digits = [NSCharacterSet characterSetWithCharactersInString:@"0123456789"];
    NSString *magnitude = [value hasPrefix:@"-"] || [value hasPrefix:@"+"] ? [value substringFromIndex:1] : value;
    if (magnitude.length && magnitude.length < 18 && [magnitude rangeOfCharacterFromSet:[digits invertedSet]].location == NSNotFound &&
        ([magnitude characterAtIndex:0] != '0' || magnitude.length == 1))
        return [NSNumber numberWithLongLong:[value longLongValue]];
    return value;
}

@implementation OGYAMLParser

- (id)initWithString:(NSString *)string {
    self = [super init];
    if (self) {
        NSArray *raw = [string componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
        _lines = calloc(raw.count ? raw.count : 1, sizeof(OGYAMLLine));
        for (NSString *line in raw) {
            NSUInteger indent = 0;
            while (indent < line.length && [line characterAtIndex:indent] == ' ') indent++;
            NSString *content = [OGYAMLStripComment([line substringFromIndex:indent])
                stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if (!content.length || [content isEqualToString:@"---"] || [content hasPrefix:@"%"]) continue;
            _lines[_count].indent = indent;
            _lines[_count].text = [content retain];
            _count++;
        }
    }
    return self;
}

- (void)dealloc {
    for (NSUInteger i = 0; i < _count; i++) [_lines[i].text release];
    free(_lines);
    [super dealloc];
}

static BOOL OGYAMLIsSequenceItem(NSString *text) {
    return [text isEqualToString:@"-"] || [text hasPrefix:@"- "];
}

static NSUInteger OGYAMLKeySeparator(NSString *text) {
    unichar first = text.length ? [text characterAtIndex:0] : 0;
    if (first == '{' || first == '[') return NSNotFound;
    NSUInteger start = 0;
    if (first == '"' || first == '\'') {
        NSUInteger i = 1;
        while (i < text.length && [text characterAtIndex:i] != first) i += [text characterAtIndex:i] == '\\' && first == '"' ? 2 : 1;
        start = i + 1;
    }
    for (NSUInteger i = start; i < text.length; i++) {
        if ([text characterAtIndex:i] != ':') continue;
        if (i + 1 == text.length || [text characterAtIndex:i + 1] == ' ' || [text characterAtIndex:i + 1] == '\t') return i;
    }
    return NSNotFound;
}

static NSString *OGYAMLUnquoteKey(NSString *key) {
    key = [key stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (key.length >= 2 && ([key hasPrefix:@"\""] || [key hasPrefix:@"'"]) && [key characterAtIndex:key.length - 1] == [key characterAtIndex:0])
        return [key substringWithRange:NSMakeRange(1, key.length - 2)];
    return key;
}

static id OGYAMLFlow(NSString *text, NSUInteger *position, NSUInteger depth);

static void OGYAMLAppendScalar(NSMutableString *out, uint32_t scalar) {
    unichar units[2] = {(unichar)scalar, 0};
    if (scalar <= 0xffff) {
        CFStringAppendCharacters((CFMutableStringRef)out, units, 1);
    } else if (scalar <= 0x10ffff) {
        units[0] = (unichar)(0xd800 + ((scalar - 0x10000) >> 10));
        units[1] = (unichar)(0xdc00 + ((scalar - 0x10000) & 0x3ff));
        CFStringAppendCharacters((CFMutableStringRef)out, units, 2);
    }
}

static NSUInteger OGYAMLHexEscapeLength(unichar escape) {
    return escape == 'x' ? 2 : escape == 'u' ? 4 : escape == 'U' ? 8 : 0;
}

static NSString *OGYAMLQuoted(NSString *text, NSUInteger *position) {
    unichar quote = [text characterAtIndex:*position];
    NSMutableString *out = [NSMutableString string];
    NSUInteger i = *position + 1;
    while (i < text.length) {
        unichar c = [text characterAtIndex:i];
        if (quote == '\'' && c == '\'') {
            if (i + 1 < text.length && [text characterAtIndex:i + 1] == '\'') {
                [out appendString:@"'"];
                i += 2;
                continue;
            }
            *position = i + 1;
            return out;
        }
        if (quote == '"' && c == '"') {
            *position = i + 1;
            return out;
        }
        if (quote == '"' && c == '\\' && i + 1 < text.length) {
            unichar e = [text characterAtIndex:i + 1];
            NSUInteger hexLength = OGYAMLHexEscapeLength(e);
            i += 2;
            if (e == 'n') [out appendString:@"\n"];
            else if (e == 't') [out appendString:@"\t"];
            else if (e == 'r') [out appendString:@"\r"];
            else if (e == '0') OGYAMLAppendScalar(out, 0);
            else if (hexLength && i + hexLength <= text.length) {
                unsigned value = 0;
                NSScanner *scanner = [NSScanner scannerWithString:[text substringWithRange:NSMakeRange(i, hexLength)]];
                if ([scanner scanHexInt:&value]) OGYAMLAppendScalar(out, value);
                i += hexLength;
            } else {
                OGYAMLAppendScalar(out, e);
            }
            continue;
        }
        OGYAMLAppendScalar(out, c);
        i++;
    }
    return nil;
}

static void OGYAMLSkipSpaces(NSString *text, NSUInteger *position) {
    while (*position < text.length && ([text characterAtIndex:*position] == ' ' || [text characterAtIndex:*position] == '\t')) (*position)++;
}

static id OGYAMLFlowScalar(NSString *text, NSUInteger *position, BOOL key) {
    OGYAMLSkipSpaces(text, position);
    if (*position < text.length && ([text characterAtIndex:*position] == '"' || [text characterAtIndex:*position] == '\''))
        return OGYAMLQuoted(text, position);
    NSUInteger start = *position;
    while (*position < text.length) {
        unichar c = [text characterAtIndex:*position];
        if (c == ',' || c == '}' || c == ']') break;
        if (key && c == ':' && (*position + 1 == text.length || [text characterAtIndex:*position + 1] == ' ' || [text characterAtIndex:*position + 1] == ',' ||
            [text characterAtIndex:*position + 1] == '}')) break;
        (*position)++;
    }
    NSString *raw = [text substringWithRange:NSMakeRange(start, *position - start)];
    return key ? [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] : OGYAMLScalar(raw);
}

static id OGYAMLFlow(NSString *text, NSUInteger *position, NSUInteger depth) {
    if (depth >= OGYAMLNestingLimit) return nil;
    OGYAMLSkipSpaces(text, position);
    if (*position >= text.length) return [NSNull null];
    unichar open = [text characterAtIndex:*position];
    if (open != '{' && open != '[') return OGYAMLFlowScalar(text, position, NO);
    BOOL mapping = open == '{';
    unichar close = mapping ? '}' : ']';
    id result = mapping ? (id)[NSMutableDictionary dictionary] : (id)[NSMutableArray array];
    (*position)++;
    for (;;) {
        OGYAMLSkipSpaces(text, position);
        if (*position >= text.length) return nil;
        if ([text characterAtIndex:*position] == close) {
            (*position)++;
            return result;
        }
        if (mapping) {
            id key = OGYAMLFlowScalar(text, position, YES);
            if (![key isKindOfClass:[NSString class]]) return nil;
            OGYAMLSkipSpaces(text, position);
            id value = [NSNull null];
            if (*position < text.length && [text characterAtIndex:*position] == ':') {
                (*position)++;
                value = OGYAMLFlow(text, position, depth + 1);
                if (!value) return nil;
            }
            [result setObject:value forKey:key];
        } else {
            id value = OGYAMLFlow(text, position, depth + 1);
            if (!value) return nil;
            [result addObject:value];
        }
        OGYAMLSkipSpaces(text, position);
        if (*position < text.length && [text characterAtIndex:*position] == ',') (*position)++;
        else if (*position >= text.length || [text characterAtIndex:*position] != close) return nil;
    }
}

static void OGYAMLScanBalance(NSString *text, OGYAMLBalance *balance) {
    for (NSUInteger i = 0; i < text.length; i++) {
        if (OGYAMLScanQuote(text, &i, &balance->quote)) continue;
        unichar c = [text characterAtIndex:i];
        if (c == '{' || c == '[') balance->depth++;
        else if (c == '}' || c == ']') balance->depth--;
    }
}

- (id)valueFromText:(NSString *)text indent:(NSUInteger)indent {
    if ([text hasPrefix:@"|"] || [text hasPrefix:@">"]) {
        BOOL folded = [text hasPrefix:@">"];
        NSMutableArray *parts = [NSMutableArray array];
        while (_index < _count && _lines[_index].indent > indent) [parts addObject:_lines[_index++].text];
        return [parts componentsJoinedByString:folded ? @" " : @"\n"];
    }
    if ([text hasPrefix:@"{"] || [text hasPrefix:@"["]) {
        NSMutableString *joined = [NSMutableString stringWithString:text];
        OGYAMLBalance balance = {0, 0};
        OGYAMLScanBalance(text, &balance);
        while (balance.depth > 0 && _index < _count) {
            NSString *continuation = _lines[_index++].text;
            OGYAMLScanBalance(continuation, &balance);
            [joined appendString:@" "];
            [joined appendString:continuation];
        }
        NSUInteger position = 0;
        id value = OGYAMLFlow(joined, &position, 0);
        return value ?: [NSNull null];
    }
    if ([text hasPrefix:@"\""] || [text hasPrefix:@"'"]) {
        NSUInteger position = 0;
        return OGYAMLQuoted(text, &position) ?: (id)[NSNull null];
    }
    if ([text hasPrefix:@"&"] || [text hasPrefix:@"*"] || [text hasPrefix:@"!"]) return [NSNull null];
    return OGYAMLScalar(text);
}

- (id)parseNodeAtIndent:(NSUInteger)indent {
    if (_index >= _count) return [NSNull null];
    if (_depth >= OGYAMLNestingLimit) {
        _nestingExceeded = YES;
        _index = _count;
        return [NSNull null];
    }
    _depth++;
    id node = OGYAMLIsSequenceItem(_lines[_index].text) ? [self parseSequenceAtIndent:indent] : [self parseMappingAtIndent:indent];
    _depth--;
    return node;
}

- (void)skipLinesDeeperThan:(NSUInteger)indent {
    while (_index < _count && _lines[_index].indent > indent) _index++;
}

- (id)parseNestedAfterIndent:(NSUInteger)indent allowSequenceAtSameIndent:(BOOL)sameIndent {
    if (_index >= _count) return [NSNull null];
    OGYAMLLine next = _lines[_index];
    if (next.indent > indent) return [self parseNodeAtIndent:next.indent];
    if (sameIndent && next.indent == indent && OGYAMLIsSequenceItem(next.text)) return [self parseSequenceAtIndent:indent];
    return [NSNull null];
}

- (id)parseSequenceAtIndent:(NSUInteger)indent {
    NSMutableArray *items = [NSMutableArray array];
    while (_index < _count && _lines[_index].indent == indent && OGYAMLIsSequenceItem(_lines[_index].text)) {
        NSString *text = _lines[_index].text;
        NSString *item = [[text substringFromIndex:1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        NSUInteger offset = text.length - item.length;
        if (!item.length) {
            _index++;
            [items addObject:[self parseNestedAfterIndent:indent allowSequenceAtSameIndent:NO]];
        } else if (OGYAMLIsSequenceItem(item) || OGYAMLKeySeparator(item) != NSNotFound) {
            NSString *previous = _lines[_index].text;
            _lines[_index].text = [item retain];
            _lines[_index].indent = indent + offset;
            [previous release];
            [items addObject:[self parseNodeAtIndent:indent + offset]];
        } else {
            _index++;
            [items addObject:[self valueFromText:item indent:indent]];
        }
        [self skipLinesDeeperThan:indent];
    }
    return items;
}

- (id)parseMappingAtIndent:(NSUInteger)indent {
    NSMutableDictionary *mapping = [NSMutableDictionary dictionary];
    while (_index < _count && _lines[_index].indent == indent && !OGYAMLIsSequenceItem(_lines[_index].text)) {
        NSString *text = _lines[_index].text;
        NSUInteger separator = OGYAMLKeySeparator(text);
        if (separator == NSNotFound) {
            _index++;
            [self skipLinesDeeperThan:indent];
            continue;
        }
        NSString *key = OGYAMLUnquoteKey([text substringToIndex:separator]);
        NSString *rest = [[text substringFromIndex:separator + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        _index++;
        id value = rest.length ? [self valueFromText:rest indent:indent] : [self parseNestedAfterIndent:indent allowSequenceAtSameIndent:YES];
        if (key.length && value) [mapping setObject:value forKey:key];
        [self skipLinesDeeperThan:indent];
    }
    return mapping;
}

- (id)parseDocument {
    if (!_count) return nil;
    id root = [self parseNodeAtIndent:_lines[0].indent];
    return _nestingExceeded ? nil : root;
}

@end

id OGCoreYAMLObjectWithString(NSString *string) {
    if (![string isKindOfClass:[NSString class]]) return nil;
    OGYAMLParser *parser = [[OGYAMLParser alloc] initWithString:string];
    id object = [[parser parseDocument] retain];
    [parser release];
    return [object autorelease];
}
