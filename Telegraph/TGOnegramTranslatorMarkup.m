#import "TGOnegramTranslatorMarkup.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityBold.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityItalic.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityCode.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityPre.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityTextUrl.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityMentionName.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityPhone.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityCashtag.h"

@interface TGOnegramTranslatorChunk ()

@property (nonatomic, strong) NSString *text;
@property (nonatomic, strong) NSArray *entities;
@property (nonatomic, strong) NSString *separator;

@end

@implementation TGOnegramTranslatorChunk

@end

static NSString *const TGOnegramMentionScheme = @"tg-user://";

static NSString *TGOnegramMarkupKeptKindForEntity(TGMessageEntity *entity)
{
    if ([entity isKindOfClass:[TGMessageEntityUrl class]])
        return @"url";
    if ([entity isKindOfClass:[TGMessageEntityMention class]])
        return @"mention";
    if ([entity isKindOfClass:[TGMessageEntityHashtag class]])
        return @"hashtag";
    if ([entity isKindOfClass:[TGMessageEntityEmail class]])
        return @"email";
    if ([entity isKindOfClass:[TGMessageEntityCashtag class]])
        return @"cashtag";
    if ([entity isKindOfClass:[TGMessageEntityBotCommand class]])
        return @"command";
    if ([entity isKindOfClass:[TGMessageEntityPhone class]])
        return @"phone";
    return nil;
}

static TGMessageEntity *TGOnegramMarkupKeptEntity(NSString *kind, NSRange range)
{
    if ([kind isEqualToString:@"url"])
        return [[TGMessageEntityUrl alloc] initWithRange:range];
    if ([kind isEqualToString:@"mention"])
        return [[TGMessageEntityMention alloc] initWithRange:range];
    if ([kind isEqualToString:@"hashtag"])
        return [[TGMessageEntityHashtag alloc] initWithRange:range];
    if ([kind isEqualToString:@"email"])
        return [[TGMessageEntityEmail alloc] initWithRange:range];
    if ([kind isEqualToString:@"cashtag"])
        return [[TGMessageEntityCashtag alloc] initWithRange:range];
    if ([kind isEqualToString:@"command"])
        return [[TGMessageEntityBotCommand alloc] initWithRange:range];
    if ([kind isEqualToString:@"phone"])
        return [[TGMessageEntityPhone alloc] initWithRange:range];
    return nil;
}

static NSString *TGOnegramMarkupTagForEntity(TGMessageEntity *entity)
{
    if (TGOnegramMarkupKeptKindForEntity(entity) != nil)
        return @"span";
    if ([entity isKindOfClass:[TGMessageEntityBold class]])
        return @"b";
    if ([entity isKindOfClass:[TGMessageEntityItalic class]])
        return @"i";
    if ([entity isKindOfClass:[TGMessageEntityUnderline class]])
        return @"u";
    if ([entity isKindOfClass:[TGMessageEntityStrikethrough class]])
        return @"s";
    if ([entity isKindOfClass:[TGMessageEntitySpoiler class]])
        return @"tg-spoiler";
    if ([entity isKindOfClass:[TGMessageEntityCode class]])
        return @"code";
    if ([entity isKindOfClass:[TGMessageEntityPre class]])
        return @"pre";
    if ([entity isKindOfClass:[TGMessageEntityTextUrl class]] && ((TGMessageEntityTextUrl *)entity).url.length != 0)
        return @"a";
    if ([entity isKindOfClass:[TGMessageEntityMentionName class]])
        return @"a";
    if ([entity isKindOfClass:[TGMessageEntityCustomEmoji class]])
        return @"tg-emoji";
    if ([entity isKindOfClass:[TGMessageEntityBlockquote class]])
        return @"blockquote";
    if ([entity isKindOfClass:[TGMessageEntityFormattedDate class]])
        return @"tg-time";
    return nil;
}

static NSString *TGOnegramMarkupEscape(NSString *text)
{
    NSMutableString *result = [[NSMutableString alloc] initWithCapacity:text.length];
    for (NSUInteger i = 0; i < text.length; i++)
    {
        unichar c = [text characterAtIndex:i];
        if (c == '&')
            [result appendString:@"&amp;"];
        else if (c == '<')
            [result appendString:@"&lt;"];
        else if (c == '>')
            [result appendString:@"&gt;"];
        else if (c == '"')
            [result appendString:@"&quot;"];
        else
            [result appendFormat:@"%C", c];
    }
    return result;
}

static NSString *TGOnegramMarkupUnescape(NSString *text)
{
    if ([text rangeOfString:@"&"].location == NSNotFound)
        return text;
    NSMutableString *result = [[NSMutableString alloc] initWithCapacity:text.length];
    NSUInteger index = 0;
    while (index < text.length)
    {
        unichar c = [text characterAtIndex:index];
        if (c == '&')
        {
            NSRange semicolon = [text rangeOfString:@";" options:0 range:NSMakeRange(index, MIN((NSUInteger)10, text.length - index))];
            if (semicolon.location != NSNotFound)
            {
                NSString *name = [text substringWithRange:NSMakeRange(index + 1, semicolon.location - index - 1)];
                NSString *replacement = nil;
                if ([name isEqualToString:@"amp"])
                    replacement = @"&";
                else if ([name isEqualToString:@"lt"])
                    replacement = @"<";
                else if ([name isEqualToString:@"gt"])
                    replacement = @">";
                else if ([name isEqualToString:@"quot"])
                    replacement = @"\"";
                else if ([name isEqualToString:@"apos"])
                    replacement = @"'";
                else if ([name isEqualToString:@"nbsp"])
                    replacement = @" ";
                else if ([name hasPrefix:@"#"] && name.length > 1)
                {
                    unsigned int code = 0;
                    bool hex = [name hasPrefix:@"#x"] || [name hasPrefix:@"#X"];
                    NSScanner *scanner = [NSScanner scannerWithString:[name substringFromIndex:hex ? 2 : 1]];
                    bool scanned = hex ? [scanner scanHexInt:&code] : [scanner scanInt:(int *)&code];
                    if (scanned && code > 0 && code < 0x110000)
                    {
                        if (code >= 0x10000)
                        {
                            code -= 0x10000;
                            unichar pair[2] = {(unichar)(0xD800 + (code >> 10)), (unichar)(0xDC00 + (code & 0x3FF))};
                            replacement = [[NSString alloc] initWithCharacters:pair length:2];
                        }
                        else
                        {
                            unichar single = (unichar)code;
                            replacement = [[NSString alloc] initWithCharacters:&single length:1];
                        }
                    }
                }
                if (replacement != nil)
                {
                    [result appendString:replacement];
                    index = semicolon.location + 1;
                    continue;
                }
            }
        }
        [result appendFormat:@"%C", c];
        index++;
    }
    return result;
}

static bool TGOnegramMarkupIsTagStart(NSString *markup, NSUInteger index)
{
    if (index >= markup.length)
        return false;
    unichar c = [markup characterAtIndex:index];
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '/' || c == '!' || c == '?';
}

static TGMessageEntity *TGOnegramMarkupEntityWithRange(TGMessageEntity *entity, NSRange range)
{
    Class kind = [entity class];
    id blank = [kind alloc];
    if ([kind isSubclassOfClass:[TGMessageEntityCustomEmoji class]])
        return [(TGMessageEntityCustomEmoji *)blank initWithRange:range documentId:[(TGMessageEntityCustomEmoji *)entity documentId]];
    if ([kind isSubclassOfClass:[TGMessageEntityMentionName class]])
        return [(TGMessageEntityMentionName *)blank initWithRange:range userId:[(TGMessageEntityMentionName *)entity userId]];
    if ([kind isSubclassOfClass:[TGMessageEntityTextUrl class]])
        return [(TGMessageEntityTextUrl *)blank initWithRange:range url:[(TGMessageEntityTextUrl *)entity url]];
    if ([kind isSubclassOfClass:[TGMessageEntityPre class]])
        return [(TGMessageEntityPre *)blank initWithRange:range language:[(TGMessageEntityPre *)entity language]];
    if ([kind isSubclassOfClass:[TGMessageEntityFormattedDate class]])
        return [(TGMessageEntityFormattedDate *)blank initWithRange:range date:[(TGMessageEntityFormattedDate *)entity date] formatFlags:[(TGMessageEntityFormattedDate *)entity formatFlags]];
    return [(TGMessageEntity *)blank initWithRange:range];
}

@implementation TGOnegramTranslatorMarkup

+ (NSArray *)representableEntities:(NSArray *)entities textLength:(NSUInteger)textLength
{
    NSMutableArray *result = [[NSMutableArray alloc] init];
    for (TGMessageEntity *entity in entities)
    {
        if (![entity isKindOfClass:[TGMessageEntity class]] || TGOnegramMarkupTagForEntity(entity) == nil)
            continue;
        NSRange range = entity.range;
        if (range.length == 0 || range.location >= textLength)
            continue;
        if (range.location + range.length > textLength)
            range.length = textLength - range.location;
        [result addObject:TGOnegramMarkupEntityWithRange(entity, range)];
    }
    return result;
}

+ (TGMessageEntity *)entity:(TGMessageEntity *)entity withRange:(NSRange)range
{
    return TGOnegramMarkupEntityWithRange(entity, range);
}

+ (bool)entitiesAreRepresentable:(NSArray *)entities
{
    for (id entity in entities)
    {
        if ([entity isKindOfClass:[TGMessageEntity class]] && TGOnegramMarkupTagForEntity(entity) != nil)
            return true;
    }
    return false;
}

+ (NSString *)openingTagForEntity:(TGMessageEntity *)entity
{
    NSString *tag = TGOnegramMarkupTagForEntity(entity);
    if ([entity isKindOfClass:[TGMessageEntityTextUrl class]])
        return [[NSString alloc] initWithFormat:@"<a href=\"%@\">", TGOnegramMarkupEscape(((TGMessageEntityTextUrl *)entity).url)];
    if ([entity isKindOfClass:[TGMessageEntityMentionName class]])
        return [[NSString alloc] initWithFormat:@"<a href=\"%@%lld\">", TGOnegramMentionScheme, (long long)((TGMessageEntityMentionName *)entity).userId];
    NSString *keptKind = TGOnegramMarkupKeptKindForEntity(entity);
    if (keptKind != nil)
        return [[NSString alloc] initWithFormat:@"<span class=\"notranslate\" translate=\"no\" data-og=\"%@\">", keptKind];
    if ([entity isKindOfClass:[TGMessageEntityCustomEmoji class]])
        return [[NSString alloc] initWithFormat:@"<tg-emoji class=\"notranslate\" translate=\"no\" emoji-id=\"%lld\">", (long long)((TGMessageEntityCustomEmoji *)entity).documentId];
    if ([entity isKindOfClass:[TGMessageEntityFormattedDate class]])
        return [[NSString alloc] initWithFormat:@"<tg-time unix=\"%d\" format=\"%d\">", ((TGMessageEntityFormattedDate *)entity).date, ((TGMessageEntityFormattedDate *)entity).formatFlags];
    if ([entity isKindOfClass:[TGMessageEntityPre class]] && ((TGMessageEntityPre *)entity).language.length != 0)
        return [[NSString alloc] initWithFormat:@"<pre class=\"notranslate\" translate=\"no\" lang=\"%@\">", TGOnegramMarkupEscape(((TGMessageEntityPre *)entity).language)];
    if ([entity isKindOfClass:[TGMessageEntityCode class]] || [entity isKindOfClass:[TGMessageEntityPre class]])
        return [[NSString alloc] initWithFormat:@"<%@ class=\"notranslate\" translate=\"no\">", tag];
    return [[NSString alloc] initWithFormat:@"<%@>", tag];
}

+ (NSString *)markupForText:(NSString *)text entities:(NSArray *)entities
{
    NSArray *formatting = [self representableEntities:entities textLength:text.length];
    if (formatting.count == 0)
        return TGOnegramMarkupEscape(text);
    NSMutableSet *boundarySet = [[NSMutableSet alloc] initWithObjects:@0, @(text.length), nil];
    for (TGMessageEntity *entity in formatting)
    {
        [boundarySet addObject:@(entity.range.location)];
        [boundarySet addObject:@(entity.range.location + entity.range.length)];
    }
    NSArray *boundaries = [[boundarySet allObjects] sortedArrayUsingSelector:@selector(compare:)];
    NSMutableString *result = [[NSMutableString alloc] init];
    NSMutableArray *stack = [[NSMutableArray alloc] init];
    for (NSUInteger index = 0; index + 1 < boundaries.count; index++)
    {
        NSUInteger start = [boundaries[index] unsignedIntegerValue];
        NSUInteger end = [boundaries[index + 1] unsignedIntegerValue];
        if (end <= start)
            continue;
        NSMutableArray *active = [[NSMutableArray alloc] init];
        for (TGMessageEntity *entity in formatting)
        {
            if (entity.range.location <= start && entity.range.location + entity.range.length >= end)
                [active addObject:entity];
        }
        NSUInteger keep = 0;
        while (keep < stack.count && [active indexOfObjectIdenticalTo:stack[keep]] != NSNotFound)
            keep++;
        while (stack.count > keep)
        {
            [result appendFormat:@"</%@>", TGOnegramMarkupTagForEntity([stack lastObject])];
            [stack removeLastObject];
        }
        NSArray *opening = [active sortedArrayUsingComparator:^NSComparisonResult(TGMessageEntity *lhs, TGMessageEntity *rhs)
        {
            NSUInteger lhsEnd = lhs.range.location + lhs.range.length;
            NSUInteger rhsEnd = rhs.range.location + rhs.range.length;
            if (lhsEnd != rhsEnd)
                return lhsEnd > rhsEnd ? NSOrderedAscending : NSOrderedDescending;
            return NSOrderedSame;
        }];
        for (TGMessageEntity *entity in opening)
        {
            if ([stack indexOfObjectIdenticalTo:entity] != NSNotFound)
                continue;
            [result appendString:[self openingTagForEntity:entity]];
            [stack addObject:entity];
        }
        [result appendString:TGOnegramMarkupEscape([text substringWithRange:NSMakeRange(start, end - start)])];
    }
    while (stack.count != 0)
    {
        [result appendFormat:@"</%@>", TGOnegramMarkupTagForEntity([stack lastObject])];
        [stack removeLastObject];
    }
    return result;
}

+ (NSString *)attribute:(NSString *)name inTag:(NSString *)tag
{
    NSRange nameRange = [tag rangeOfString:[name stringByAppendingString:@"="] options:NSCaseInsensitiveSearch];
    if (nameRange.location == NSNotFound)
        return nil;
    NSUInteger index = nameRange.location + nameRange.length;
    if (index >= tag.length)
        return nil;
    unichar quote = [tag characterAtIndex:index];
    if (quote == '"' || quote == '\'')
    {
        NSRange closing = [tag rangeOfString:[[NSString alloc] initWithCharacters:&quote length:1] options:0 range:NSMakeRange(index + 1, tag.length - index - 1)];
        if (closing.location == NSNotFound)
            return nil;
        return TGOnegramMarkupUnescape([tag substringWithRange:NSMakeRange(index + 1, closing.location - index - 1)]);
    }
    NSRange space = [tag rangeOfCharacterFromSet:[NSCharacterSet whitespaceCharacterSet] options:0 range:NSMakeRange(index, tag.length - index)];
    NSUInteger end = space.location == NSNotFound ? tag.length : space.location;
    return TGOnegramMarkupUnescape([tag substringWithRange:NSMakeRange(index, end - index)]);
}

+ (TGMessageEntity *)entityForTagName:(NSString *)name tag:(NSString *)tag range:(NSRange)range
{
    if ([name isEqualToString:@"b"] || [name isEqualToString:@"strong"])
        return [[TGMessageEntityBold alloc] initWithRange:range];
    if ([name isEqualToString:@"i"] || [name isEqualToString:@"em"])
        return [[TGMessageEntityItalic alloc] initWithRange:range];
    if ([name isEqualToString:@"u"] || [name isEqualToString:@"ins"])
        return [[TGMessageEntityUnderline alloc] initWithRange:range];
    if ([name isEqualToString:@"s"] || [name isEqualToString:@"del"] || [name isEqualToString:@"strike"])
        return [[TGMessageEntityStrikethrough alloc] initWithRange:range];
    if ([name isEqualToString:@"tg-spoiler"])
        return [[TGMessageEntitySpoiler alloc] initWithRange:range];
    if ([name isEqualToString:@"code"])
        return [[TGMessageEntityCode alloc] initWithRange:range];
    if ([name isEqualToString:@"pre"])
        return [[TGMessageEntityPre alloc] initWithRange:range language:[self attribute:@"lang" inTag:tag] ?: @""];
    if ([name isEqualToString:@"a"])
    {
        NSString *href = [self attribute:@"href" inTag:tag];
        if (href.length == 0)
            return nil;
        if ([href hasPrefix:TGOnegramMentionScheme])
        {
            int64_t userId = [[href substringFromIndex:TGOnegramMentionScheme.length] longLongValue];
            return userId != 0 ? [[TGMessageEntityMentionName alloc] initWithRange:range userId:userId] : nil;
        }
        return [[TGMessageEntityTextUrl alloc] initWithRange:range url:href];
    }
    if ([name isEqualToString:@"span"])
        return TGOnegramMarkupKeptEntity([self attribute:@"data-og" inTag:tag], range);
    if ([name isEqualToString:@"blockquote"])
        return [[TGMessageEntityBlockquote alloc] initWithRange:range];
    if ([name isEqualToString:@"tg-time"])
        return [[TGMessageEntityFormattedDate alloc] initWithRange:range date:[[self attribute:@"unix" inTag:tag] intValue] formatFlags:[[self attribute:@"format" inTag:tag] intValue]];
    if ([name isEqualToString:@"tg-emoji"])
    {
        int64_t documentId = [[self attribute:@"emoji-id" inTag:tag] longLongValue];
        return documentId != 0 ? [[TGMessageEntityCustomEmoji alloc] initWithRange:range documentId:documentId] : nil;
    }
    return nil;
}

+ (NSString *)textFromMarkup:(NSString *)markup entities:(NSArray **)entities
{
    NSMutableString *text = [[NSMutableString alloc] init];
    NSMutableArray *result = [[NSMutableArray alloc] init];
    NSMutableArray *stack = [[NSMutableArray alloc] init];
    NSUInteger index = 0;
    while (index < markup.length)
    {
        NSRange open = [markup rangeOfString:@"<" options:0 range:NSMakeRange(index, markup.length - index)];
        NSUInteger segmentEnd = open.location == NSNotFound ? markup.length : open.location;
        if (segmentEnd > index)
            [text appendString:TGOnegramMarkupUnescape([markup substringWithRange:NSMakeRange(index, segmentEnd - index)])];
        if (open.location == NSNotFound)
            break;
        if (!TGOnegramMarkupIsTagStart(markup, open.location + 1))
        {
            [text appendString:@"<"];
            index = open.location + 1;
            continue;
        }
        NSRange close = [markup rangeOfString:@">" options:0 range:NSMakeRange(open.location, markup.length - open.location)];
        if (close.location == NSNotFound)
        {
            [text appendString:TGOnegramMarkupUnescape([markup substringFromIndex:open.location])];
            break;
        }
        NSString *tag = [[markup substringWithRange:NSMakeRange(open.location + 1, close.location - open.location - 1)] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        index = close.location + 1;
        bool closing = [tag hasPrefix:@"/"];
        NSString *body = closing ? [[tag substringFromIndex:1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] : tag;
        NSRange nameEnd = [body rangeOfCharacterFromSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSString *name = [(nameEnd.location == NSNotFound ? body : [body substringToIndex:nameEnd.location]) lowercaseString];
        if ([name hasSuffix:@"/"])
            name = [name substringToIndex:name.length - 1];
        if ([name isEqualToString:@"br"])
        {
            [text appendString:@"\n"];
            continue;
        }
        if (!closing)
        {
            [stack addObject:@{@"name": name, @"tag": body, @"start": @(text.length)}];
            continue;
        }
        NSInteger position = (NSInteger)stack.count - 1;
        while (position >= 0 && ![stack[(NSUInteger)position][@"name"] isEqualToString:name])
            position--;
        if (position < 0)
            continue;
        while ((NSInteger)stack.count > position)
        {
            NSDictionary *entry = [stack lastObject];
            [stack removeLastObject];
            NSUInteger start = [entry[@"start"] unsignedIntegerValue];
            if (text.length > start)
            {
                TGMessageEntity *entity = [self entityForTagName:entry[@"name"] tag:entry[@"tag"] range:NSMakeRange(start, text.length - start)];
                if (entity != nil)
                    [result addObject:entity];
            }
        }
    }
    if (entities != NULL)
    {
        [result sortUsingComparator:^NSComparisonResult(TGMessageEntity *lhs, TGMessageEntity *rhs)
        {
            if (lhs.range.location != rhs.range.location)
                return lhs.range.location < rhs.range.location ? NSOrderedAscending : NSOrderedDescending;
            return NSOrderedSame;
        }];
        *entities = result;
    }
    return text;
}

+ (NSUInteger)breakIndexInText:(NSString *)text start:(NSUInteger)start limit:(NSUInteger)limit
{
    NSUInteger minimum = start + (limit - start) / 2;
    NSArray *separators = @[@"\n\n", @"\n", @". ", @"! ", @"? ", @"; ", @", ", @" "];
    for (NSString *separator in separators)
    {
        NSRange found = [text rangeOfString:separator options:NSBackwardsSearch range:NSMakeRange(minimum, limit - minimum)];
        if (found.location != NSNotFound && found.location > start)
        {
            NSUInteger index = found.location + ([separator hasPrefix:@"\n"] ? 0 : 1);
            return index;
        }
    }
    NSRange composed = [text rangeOfComposedCharacterSequenceAtIndex:limit];
    return composed.location > start ? composed.location : limit;
}

+ (NSArray *)chunksForText:(NSString *)text entities:(NSArray *)entities maximumLength:(NSUInteger)maximumLength
{
    NSMutableArray *chunks = [[NSMutableArray alloc] init];
    if (text.length <= maximumLength || maximumLength < 16)
    {
        TGOnegramTranslatorChunk *chunk = [[TGOnegramTranslatorChunk alloc] init];
        chunk.text = text;
        chunk.entities = entities;
        chunk.separator = @"";
        [chunks addObject:chunk];
        return chunks;
    }
    NSCharacterSet *whitespace = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSUInteger start = 0;
    while (start < text.length)
    {
        NSUInteger end = text.length;
        if (text.length - start > maximumLength)
            end = [self breakIndexInText:text start:start limit:start + maximumLength];
        NSUInteger separatorEnd = end;
        while (separatorEnd < text.length && [whitespace characterIsMember:[text characterAtIndex:separatorEnd]])
            separatorEnd++;
        NSRange chunkRange = NSMakeRange(start, end - start);
        NSMutableArray *chunkEntities = [[NSMutableArray alloc] init];
        for (TGMessageEntity *entity in entities)
        {
            if (![entity isKindOfClass:[TGMessageEntity class]])
                continue;
            NSRange intersection = NSIntersectionRange(entity.range, chunkRange);
            if (intersection.length == 0)
                continue;
            [chunkEntities addObject:TGOnegramMarkupEntityWithRange(entity, NSMakeRange(intersection.location - start, intersection.length))];
        }
        TGOnegramTranslatorChunk *chunk = [[TGOnegramTranslatorChunk alloc] init];
        chunk.text = [text substringWithRange:chunkRange];
        chunk.entities = chunkEntities;
        chunk.separator = [text substringWithRange:NSMakeRange(end, separatorEnd - end)];
        [chunks addObject:chunk];
        if (separatorEnd <= start)
            break;
        start = separatorEnd;
    }
    return chunks;
}

@end
