#import "TGRichMessageEntityText.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGRichMessage.h"

static TGRichMessageText *TGRichMessageWrappedText(TGRichMessageTextKind kind, NSString *string, TGRichMessageText *text)
{
    return [[TGRichMessageText alloc] initWithKind:kind string:string texts:@[text] identifier:0 value:0 flags:0 size:CGSizeZero button:nil];
}

TGRichMessageText *TGRichMessageTextFromEntities(NSString *string, NSArray *entities)
{
    NSUInteger length = string.length;
    if (length == 0)
        return [TGRichMessageText plainText:@" "];
    if (entities.count == 0)
        return [TGRichMessageText plainText:string];

    NSMutableArray *validEntities = [[NSMutableArray alloc] initWithCapacity:entities.count];
    NSMutableIndexSet *boundaries = [[NSMutableIndexSet alloc] init];
    [boundaries addIndex:0];
    [boundaries addIndex:length];
    for (TGMessageEntity *entity in entities)
    {
        NSRange range = entity.range;
        if (range.location >= length || range.length == 0)
            continue;
        if (NSMaxRange(range) > length)
            range.length = length - range.location;
        [validEntities addObject:@[entity, [NSValue valueWithRange:range]]];
        [boundaries addIndex:range.location];
        [boundaries addIndex:NSMaxRange(range)];
    }
    if (validEntities.count == 0)
        return [TGRichMessageText plainText:string];

    NSMutableArray *segments = [[NSMutableArray alloc] init];
    NSUInteger start = NSNotFound;
    for (NSUInteger boundary = [boundaries firstIndex]; boundary != NSNotFound; boundary = [boundaries indexGreaterThanIndex:boundary])
    {
        if (start != NSNotFound && boundary > start)
        {
            NSRange segmentRange = NSMakeRange(start, boundary - start);
            NSString *substring = [string substringWithRange:segmentRange];
            TGRichMessageText *text = [TGRichMessageText plainText:substring];
            int64_t emojiId = 0;
            bool bold = false, italic = false, underline = false, strike = false, fixed = false, spoiler = false;
            NSString *link = nil;
            for (NSArray *pair in validEntities)
            {
                NSRange range = [pair[1] rangeValue];
                if (segmentRange.location < range.location || NSMaxRange(segmentRange) > NSMaxRange(range))
                    continue;
                TGMessageEntity *entity = pair[0];
                if ([entity isKindOfClass:[TGMessageEntityCustomEmoji class]])
                    emojiId = ((TGMessageEntityCustomEmoji *)entity).documentId;
                else if ([entity isKindOfClass:[TGMessageEntityBold class]])
                    bold = true;
                else if ([entity isKindOfClass:[TGMessageEntityItalic class]])
                    italic = true;
                else if ([entity isKindOfClass:[TGMessageEntityUnderline class]])
                    underline = true;
                else if ([entity isKindOfClass:[TGMessageEntityStrikethrough class]])
                    strike = true;
                else if ([entity isKindOfClass:[TGMessageEntityCode class]] || [entity isKindOfClass:[TGMessageEntityPre class]])
                    fixed = true;
                else if ([entity isKindOfClass:[TGMessageEntitySpoiler class]])
                    spoiler = true;
                else if ([entity isKindOfClass:[TGMessageEntityTextUrl class]])
                    link = ((TGMessageEntityTextUrl *)entity).url;
                else if ([entity isKindOfClass:[TGMessageEntityUrl class]] && link == nil)
                    link = [string substringWithRange:range];
            }
            if (emojiId != 0)
                text = [[TGRichMessageText alloc] initWithKind:TGRichMessageTextKindCustomEmoji string:substring texts:nil identifier:emojiId value:0 flags:0 size:CGSizeZero button:nil];
            if (bold)
                text = [TGRichMessageText textWithKind:TGRichMessageTextKindBold text:text];
            if (italic)
                text = [TGRichMessageText textWithKind:TGRichMessageTextKindItalic text:text];
            if (underline)
                text = [TGRichMessageText textWithKind:TGRichMessageTextKindUnderline text:text];
            if (strike)
                text = [TGRichMessageText textWithKind:TGRichMessageTextKindStrike text:text];
            if (fixed)
                text = [TGRichMessageText textWithKind:TGRichMessageTextKindFixed text:text];
            if (spoiler)
                text = [TGRichMessageText textWithKind:TGRichMessageTextKindSpoiler text:text];
            if (link.length != 0)
                text = TGRichMessageWrappedText(TGRichMessageTextKindUrl, link, text);
            [segments addObject:text];
        }
        start = boundary;
    }
    if (segments.count == 1)
        return segments[0];
    return [[TGRichMessageText alloc] initWithKind:TGRichMessageTextKindConcat string:nil texts:segments identifier:0 value:0 flags:0 size:CGSizeZero button:nil];
}

bool TGMessageEntitiesContainSpoiler(NSArray *entities)
{
    for (TGMessageEntity *entity in entities)
    {
        if ([entity isKindOfClass:[TGMessageEntitySpoiler class]])
            return true;
    }
    return false;
}
