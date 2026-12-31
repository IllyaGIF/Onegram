#import "TGArticleDocument.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntity.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityBold.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityItalic.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityPre.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessageEntityTextUrl.h"

#import "TGAppDelegate.h"
#import "TGArticleMedia.h"
#import "TGArticleTable.h"
#import "TGRichMessage.h"

static NSString *const TGArticleFormatAttributeName = @"TGArticleFormat";
NSString *const TGArticleFormulaCharacter = @"\uFFFC";

@implementation TGArticleTextFormat

+ (instancetype)plainFormat
{
    static TGArticleTextFormat *format = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        format = [[TGArticleTextFormat alloc] initWithStyles:0 link:nil formula:nil];
    });
    return format;
}

- (instancetype)initWithStyles:(int32_t)styles link:(NSString *)link
{
    return [self initWithStyles:styles link:link formula:nil];
}

- (instancetype)initWithStyles:(int32_t)styles link:(NSString *)link formula:(NSString *)formula
{
    self = [super init];
    if (self != nil)
    {
        _styles = styles;
        _link = link.length != 0 ? [link copy] : nil;
        _formula = formula.length != 0 ? [formula copy] : nil;
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)decoder
{
    NSString *link = [decoder decodeObjectForKey:@"link"];
    NSString *formula = [decoder decodeObjectForKey:@"formula"];
    return [self initWithStyles:[decoder decodeInt32ForKey:@"styles"] link:[link isKindOfClass:[NSString class]] ? link : nil formula:[formula isKindOfClass:[NSString class]] ? formula : nil];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInt32:_styles forKey:@"styles"];
    if (_link != nil)
        [coder encodeObject:_link forKey:@"link"];
    if (_formula != nil)
        [coder encodeObject:_formula forKey:@"formula"];
}

- (instancetype)formatWithStyle:(TGArticleTextStyle)style enabled:(bool)enabled
{
    return [[TGArticleTextFormat alloc] initWithStyles:enabled ? (_styles | style) : (_styles & ~style) link:_link formula:_formula];
}

- (instancetype)formatWithLink:(NSString *)link
{
    return [[TGArticleTextFormat alloc] initWithStyles:_styles link:link formula:_formula];
}

- (instancetype)formatWithFormula:(NSString *)formula
{
    return [[TGArticleTextFormat alloc] initWithStyles:_styles link:_link formula:formula];
}

- (BOOL)isEqual:(id)object
{
    if (![object isKindOfClass:[TGArticleTextFormat class]])
        return false;
    TGArticleTextFormat *other = object;
    return _styles == other->_styles && (_link == other->_link || [_link isEqualToString:other->_link]) && (_formula == other->_formula || [_formula isEqualToString:other->_formula]);
}

- (NSUInteger)hash
{
    return (NSUInteger)_styles ^ [_link hash] ^ [_formula hash];
}

@end

@interface TGArticleBlock ()
{
    NSMutableAttributedString *_content;
}

- (bool)containsFormula;
- (TGArticleBlock *)blockWithFormulaSources;
- (TGRichMessageText *)richText;
- (void)appendToText:(NSMutableString *)text entities:(NSMutableArray *)entities;

@end

@implementation TGArticleBlock

+ (instancetype)blockWithKind:(TGArticleBlockKind)kind
{
    TGArticleBlock *block = [[TGArticleBlock alloc] init];
    block.kind = kind;
    return block;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
        _content = [[NSMutableAttributedString alloc] init];
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)decoder
{
    self = [self init];
    if (self != nil)
    {
        _kind = (TGArticleBlockKind)MAX(TGArticleBlockKindParagraph, MIN(TGArticleBlockKindTableCell, [decoder decodeInt32ForKey:@"kind"]));
        _level = [decoder decodeInt32ForKey:@"level"];
        _checked = [decoder decodeBoolForKey:@"checked"];
        _headerCell = [decoder decodeBoolForKey:@"headerCell"];
        _alignment = (TGArticleTextAlignment)MAX(TGArticleTextAlignmentLeft, MIN(TGArticleTextAlignmentRight, [decoder decodeInt32ForKey:@"alignment"]));
        _spoiler = [decoder decodeBoolForKey:@"spoiler"];
        [self decodeStandaloneContentFrom:decoder];
        NSArray *strings = [decoder decodeObjectForKey:@"strings"];
        NSArray *formats = [decoder decodeObjectForKey:@"formats"];
        if ([strings isKindOfClass:[NSArray class]] && [formats isKindOfClass:[NSArray class]] && strings.count == formats.count)
        {
            for (NSUInteger index = 0; index < strings.count; index++)
            {
                if ([strings[index] isKindOfClass:[NSString class]] && [formats[index] isKindOfClass:[TGArticleTextFormat class]])
                    [self replaceCharactersInRange:NSMakeRange(_content.length, 0) withString:strings[index] format:formats[index]];
            }
        }
    }
    return self;
}

- (void)decodeStandaloneContentFrom:(NSCoder *)decoder
{
    NSString *formula = [decoder decodeObjectForKey:@"formula"];
    TGArticleTable *table = [decoder decodeObjectForKey:@"table"];
    NSArray *medias = [decoder decodeObjectForKey:@"medias"];
    _formula = [formula isKindOfClass:[NSString class]] ? formula : @"";
    if ([table isKindOfClass:[TGArticleTable class]])
        _table = table;
    if ([medias isKindOfClass:[NSArray class]])
    {
        NSMutableArray *validMedias = [[NSMutableArray alloc] init];
        for (id media in medias)
        {
            if ([media isKindOfClass:[TGArticleMedia class]])
                [validMedias addObject:media];
        }
        _medias = validMedias;
    }
    if ((_kind == TGArticleBlockKindTable && _table == nil) || (_kind == TGArticleBlockKindMedia && _medias.count == 0))
        _kind = TGArticleBlockKindParagraph;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInt32:(int32_t)_kind forKey:@"kind"];
    [coder encodeBool:_headerCell forKey:@"headerCell"];
    [coder encodeInt32:(int32_t)_alignment forKey:@"alignment"];
    [coder encodeBool:_spoiler forKey:@"spoiler"];
    [coder encodeObject:_formula forKey:@"formula"];
    [coder encodeObject:_table forKey:@"table"];
    [coder encodeObject:_medias forKey:@"medias"];
    [coder encodeInt32:_level forKey:@"level"];
    [coder encodeBool:_checked forKey:@"checked"];
    NSMutableArray *strings = [[NSMutableArray alloc] init];
    NSMutableArray *formats = [[NSMutableArray alloc] init];
    [self enumerateRuns:^(NSRange range, TGArticleTextFormat *format)
    {
        [strings addObject:[self.text substringWithRange:range]];
        [formats addObject:format];
    }];
    [coder encodeObject:strings forKey:@"strings"];
    [coder encodeObject:formats forKey:@"formats"];
}

- (id)copyWithZone:(NSZone *)__unused zone
{
    TGArticleBlock *block = [TGArticleBlock blockWithKind:_kind];
    block.level = _level;
    block.checked = _checked;
    block.headerCell = _headerCell;
    block.alignment = _alignment;
    block.spoiler = _spoiler;
    block.formula = _formula;
    block.table = [_table copy];
    block.medias = _medias;
    [block->_content replaceCharactersInRange:NSMakeRange(0, block->_content.length) withAttributedString:_content];
    return block;
}

- (NSString *)text
{
    return [_content.string copy];
}

- (bool)isListItem
{
    return _kind == TGArticleBlockKindBulletItem || _kind == TGArticleBlockKindNumberedItem || _kind == TGArticleBlockKindCheckItem;
}

- (bool)isMultiline
{
    return _kind == TGArticleBlockKindQuote || _kind == TGArticleBlockKindCode || _kind == TGArticleBlockKindTableCell;
}

- (bool)isStandalone
{
    return _kind == TGArticleBlockKindDivider || _kind == TGArticleBlockKindTable || _kind == TGArticleBlockKindFormula || _kind == TGArticleBlockKindMedia;
}

- (bool)isText
{
    return ![self isStandalone] || _kind == TGArticleBlockKindMedia;
}

- (bool)supportsFormatting
{
    return _kind != TGArticleBlockKindCode && [self isText];
}

- (void)enumerateRuns:(void (^)(NSRange range, TGArticleTextFormat *format))block
{
    NSUInteger index = 0;
    while (index < _content.length)
    {
        NSRange range = NSMakeRange(0, 0);
        TGArticleTextFormat *format = [self formatAtIndex:index effectiveRange:&range];
        block(range, format);
        index = NSMaxRange(range);
    }
}

- (TGArticleTextFormat *)formatAtIndex:(NSUInteger)index effectiveRange:(NSRange *)effectiveRange
{
    if (index >= _content.length)
    {
        if (effectiveRange != NULL)
            *effectiveRange = NSMakeRange(_content.length, 0);
        return [TGArticleTextFormat plainFormat];
    }
    NSRange range = NSMakeRange(index, 1);
    TGArticleTextFormat *format = [_content attribute:TGArticleFormatAttributeName atIndex:index longestEffectiveRange:&range inRange:NSMakeRange(0, _content.length)];
    if (effectiveRange != NULL)
        *effectiveRange = range;
    return format == nil ? [TGArticleTextFormat plainFormat] : format;
}

- (TGArticleTextFormat *)formatForTypingAtIndex:(NSUInteger)index
{
    if (_content.length == 0 || ![self supportsFormatting])
        return [TGArticleTextFormat plainFormat];
    NSUInteger formatIndex = index == 0 ? 0 : MIN(index, _content.length) - 1;
    TGArticleTextFormat *format = [self formatAtIndex:formatIndex effectiveRange:NULL];
    if (format.formula != nil && ([_content.string characterAtIndex:formatIndex] == [TGArticleFormulaCharacter characterAtIndex:0] || index == 0 || index >= _content.length || ![[self formatAtIndex:index effectiveRange:NULL].formula isEqualToString:format.formula]))
        format = [format formatWithFormula:nil];
    if (format.link == nil)
        return format;
    bool insideLink = index != 0 && index < _content.length && [[self formatAtIndex:index effectiveRange:NULL].link isEqualToString:format.link];
    return insideLink ? format : [format formatWithLink:nil];
}

- (bool)range:(NSRange)range hasStyle:(TGArticleTextStyle)style
{
    __block bool result = range.length != 0;
    [self enumerateRuns:^(NSRange runRange, TGArticleTextFormat *format)
    {
        if (NSIntersectionRange(runRange, range).length != 0 && (format.styles & style) == 0)
            result = false;
    }];
    return result;
}

- (NSRange)clampedRange:(NSRange)range
{
    NSUInteger location = MIN(range.location, _content.length);
    return NSMakeRange(location, MIN(range.length, _content.length - location));
}

- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)string format:(TGArticleTextFormat *)format
{
    NSAttributedString *replacement = [[NSAttributedString alloc] initWithString:string == nil ? @"" : string attributes:@{TGArticleFormatAttributeName: format == nil ? [TGArticleTextFormat plainFormat] : format}];
    [_content replaceCharactersInRange:[self clampedRange:range] withAttributedString:replacement];
}

- (void)updateFormatInRange:(NSRange)range withBlock:(TGArticleTextFormat *(^)(TGArticleTextFormat *format))block
{
    NSRange targetRange = [self clampedRange:range];
    NSMutableAttributedString *content = [[NSMutableAttributedString alloc] initWithAttributedString:_content];
    [self enumerateRuns:^(NSRange runRange, TGArticleTextFormat *format)
    {
        NSRange intersection = NSIntersectionRange(runRange, targetRange);
        if (intersection.length != 0)
            [content addAttribute:TGArticleFormatAttributeName value:block(format) range:intersection];
    }];
    _content = content;
}

- (void)setStyle:(TGArticleTextStyle)style enabled:(bool)enabled inRange:(NSRange)range
{
    [self updateFormatInRange:range withBlock:^TGArticleTextFormat *(TGArticleTextFormat *format)
    {
        return [format formatWithStyle:style enabled:enabled];
    }];
}

- (void)setLink:(NSString *)link inRange:(NSRange)range
{
    [self updateFormatInRange:range withBlock:^TGArticleTextFormat *(TGArticleTextFormat *format)
    {
        return [format formatWithLink:link];
    }];
}

- (void)clearFormatting
{
    _content = [self blockWithFormulaSources]->_content;
    [self updateFormatInRange:NSMakeRange(0, _content.length) withBlock:^TGArticleTextFormat *(__unused TGArticleTextFormat *format)
    {
        return [TGArticleTextFormat plainFormat];
    }];
}

- (void)appendContentOfBlock:(TGArticleBlock *)block
{
    [_content appendAttributedString:block->_content];
    if (![self supportsFormatting])
        [self clearFormatting];
}

- (TGArticleBlock *)splitAtIndex:(NSUInteger)index
{
    NSUInteger splitIndex = MIN(index, _content.length);
    TGArticleBlock *tail = [TGArticleBlock blockWithKind:_kind == TGArticleBlockKindMedia ? TGArticleBlockKindParagraph : _kind];
    tail.level = _level;
    NSRange tailRange = NSMakeRange(splitIndex, _content.length - splitIndex);
    [tail->_content replaceCharactersInRange:NSMakeRange(0, tail->_content.length) withAttributedString:[_content attributedSubstringFromRange:tailRange]];
    [_content deleteCharactersInRange:tailRange];
    return tail;
}

- (NSRange)trimmedRange
{
    NSString *string = _content.string;
    NSCharacterSet *visibleCharacters = [[NSCharacterSet whitespaceAndNewlineCharacterSet] invertedSet];
    NSRange first = [string rangeOfCharacterFromSet:visibleCharacters];
    if (first.location == NSNotFound)
        return NSMakeRange(0, 0);
    NSRange last = [string rangeOfCharacterFromSet:visibleCharacters options:NSBackwardsSearch];
    NSUInteger start = _kind == TGArticleBlockKindCode ? [string rangeOfCharacterFromSet:[[NSCharacterSet newlineCharacterSet] invertedSet]].location : first.location;
    return NSMakeRange(start, NSMaxRange(last) - start);
}

+ (TGRichMessageText *)richTextByJoiningTexts:(NSArray *)texts
{
    if (texts.count == 1)
        return texts[0];
    return [[TGRichMessageText alloc] initWithKind:texts.count == 0 ? TGRichMessageTextKindEmpty : TGRichMessageTextKindConcat string:nil texts:texts.count == 0 ? nil : texts identifier:0 value:0 flags:0 size:CGSizeZero button:nil];
}

- (TGRichMessageText *)richTextForRange:(NSRange)range format:(TGArticleTextFormat *)format
{
    NSString *string = [self.text substringWithRange:range];
    if (format.formula == nil)
        return [TGRichMessageText plainText:string];
    bool showsCharacters = string.length != 0 && [string characterAtIndex:0] == [TGArticleFormulaCharacter characterAtIndex:0];
    NSMutableArray *formulas = [[NSMutableArray alloc] init];
    for (NSUInteger index = 0; index < (showsCharacters ? range.length : 1); index++)
        [formulas addObject:[[TGRichMessageText alloc] initWithKind:TGRichMessageTextKindMath string:showsCharacters ? format.formula : string texts:nil identifier:0 value:0 flags:0 size:CGSizeZero button:nil]];
    return [TGArticleBlock richTextByJoiningTexts:formulas];
}

- (TGArticleBlock *)blockWithFormulaSources
{
    if ([self.text rangeOfString:TGArticleFormulaCharacter options:NSLiteralSearch].location == NSNotFound)
        return self;
    TGArticleBlock *block = [TGArticleBlock blockWithKind:_kind];
    [self enumerateRuns:^(NSRange range, TGArticleTextFormat *format)
    {
        NSString *string = [self.text substringWithRange:range];
        if (format.formula != nil)
            string = [string stringByReplacingOccurrencesOfString:TGArticleFormulaCharacter withString:format.formula options:NSLiteralSearch range:NSMakeRange(0, string.length)];
        [block replaceCharactersInRange:NSMakeRange(block->_content.length, 0) withString:string format:[format formatWithFormula:nil]];
    }];
    return block;
}

- (TGRichMessageText *)richText
{
    NSRange trimmedRange = [self trimmedRange];
    NSMutableArray *texts = [[NSMutableArray alloc] init];
    [self enumerateRuns:^(NSRange runRange, TGArticleTextFormat *format)
    {
        NSRange range = NSIntersectionRange(runRange, trimmedRange);
        if (range.length == 0)
            return;
        TGRichMessageText *text = [self richTextForRange:range format:format];
        if (format.styles & TGArticleTextStyleSpoiler)
            text = [TGRichMessageText textWithKind:TGRichMessageTextKindSpoiler text:text];
        if (format.styles & TGArticleTextStyleStrike)
            text = [TGRichMessageText textWithKind:TGRichMessageTextKindStrike text:text];
        if (format.styles & TGArticleTextStyleUnderline)
            text = [TGRichMessageText textWithKind:TGRichMessageTextKindUnderline text:text];
        if (format.styles & TGArticleTextStyleItalic)
            text = [TGRichMessageText textWithKind:TGRichMessageTextKindItalic text:text];
        if (format.styles & TGArticleTextStyleBold)
            text = [TGRichMessageText textWithKind:TGRichMessageTextKindBold text:text];
        if (format.link != nil)
            text = [[TGRichMessageText alloc] initWithKind:TGRichMessageTextKindUrl string:format.link texts:@[text] identifier:0 value:0 flags:0 size:CGSizeZero button:nil];
        [texts addObject:text];
    }];
    return [TGArticleBlock richTextByJoiningTexts:texts];
}

- (bool)containsFormula
{
    __block bool result = false;
    [self enumerateRuns:^(__unused NSRange range, TGArticleTextFormat *format)
    {
        if (format.formula != nil)
            result = true;
    }];
    return result;
}

- (void)appendToText:(NSMutableString *)text entities:(NSMutableArray *)entities
{
    NSRange trimmedRange = [self trimmedRange];
    NSUInteger offset = text.length;
    [text appendString:[self.text substringWithRange:trimmedRange]];
    NSRange blockRange = NSMakeRange(offset, trimmedRange.length);
    if (_kind == TGArticleBlockKindQuote)
        [entities addObject:[[TGMessageEntityBlockquote alloc] initWithRange:blockRange]];
    else if (_kind == TGArticleBlockKindCode)
        [entities addObject:[[TGMessageEntityPre alloc] initWithRange:blockRange language:nil]];
    [self enumerateRuns:^(NSRange runRange, TGArticleTextFormat *format)
    {
        NSRange range = NSIntersectionRange(runRange, trimmedRange);
        if (range.length == 0)
            return;
        range.location = offset + range.location - trimmedRange.location;
        if (format.styles & TGArticleTextStyleBold)
            [entities addObject:[[TGMessageEntityBold alloc] initWithRange:range]];
        if (format.styles & TGArticleTextStyleItalic)
            [entities addObject:[[TGMessageEntityItalic alloc] initWithRange:range]];
        if (format.styles & TGArticleTextStyleUnderline)
            [entities addObject:[[TGMessageEntityUnderline alloc] initWithRange:range]];
        if (format.styles & TGArticleTextStyleStrike)
            [entities addObject:[[TGMessageEntityStrikethrough alloc] initWithRange:range]];
        if (format.styles & TGArticleTextStyleSpoiler)
            [entities addObject:[[TGMessageEntitySpoiler alloc] initWithRange:range]];
        if (format.link != nil)
            [entities addObject:[[TGMessageEntityTextUrl alloc] initWithRange:range url:format.link]];
    }];
}

- (bool)hasVisibleText
{
    return [self trimmedRange].length != 0;
}

- (bool)hasContent
{
    switch (_kind)
    {
        case TGArticleBlockKindDivider:
            return false;
        case TGArticleBlockKindTable:
            return [_table hasVisibleText];
        case TGArticleBlockKindFormula:
            return _formula.length != 0;
        case TGArticleBlockKindMedia:
            return _medias.count != 0;
        default:
            return [self hasVisibleText];
    }
}

@end

@implementation TGArticleDocument

+ (NSArray *)copyOfBlocks:(NSArray *)blocks
{
    return [[NSArray alloc] initWithArray:blocks copyItems:true];
}

+ (bool)blocksAreEmpty:(NSArray *)blocks
{
    for (TGArticleBlock *block in blocks)
    {
        if ([block hasContent])
            return false;
    }
    return true;
}

+ (bool)blocksRequireRichMessage:(NSArray *)blocks
{
    for (TGArticleBlock *block in blocks)
    {
        if (block.kind == TGArticleBlockKindDivider || ([block isStandalone] && [block hasContent]) || [block containsFormula])
            return true;
        if (([block isListItem] || block.kind == TGArticleBlockKindHeading) && [block hasVisibleText])
            return true;
    }
    return false;
}

+ (int32_t)numberOfItemAtIndex:(NSUInteger)index inBlocks:(NSArray *)blocks
{
    int32_t number = 1;
    while (index > 0 && ((TGArticleBlock *)blocks[index - 1]).kind == TGArticleBlockKindNumberedItem)
    {
        index--;
        number++;
    }
    return number;
}

+ (TGRichMessageBlockKind)richKindForBlock:(TGArticleBlock *)block
{
    switch (block.kind)
    {
        case TGArticleBlockKindHeading:
            return TGRichMessageBlockKindHeading;
        case TGArticleBlockKindQuote:
            return TGRichMessageBlockKindBlockquote;
        case TGArticleBlockKindCode:
            return TGRichMessageBlockKindPreformatted;
        case TGArticleBlockKindBulletItem:
        case TGArticleBlockKindCheckItem:
            return TGRichMessageBlockKindList;
        case TGArticleBlockKindNumberedItem:
            return TGRichMessageBlockKindOrderedList;
        case TGArticleBlockKindDivider:
            return TGRichMessageBlockKindDivider;
        default:
            return TGRichMessageBlockKindParagraph;
    }
}

+ (TGRichMessageBlock *)richTableForTable:(TGArticleTable *)table
{
    NSMutableArray *rows = [[NSMutableArray alloc] init];
    for (NSInteger row = 0; row < table.rowCount; row++)
        [rows addObject:[[NSMutableArray alloc] init]];
    for (TGArticleTableCell *cell in table.cells)
    {
        int32_t flags = cell.content.headerCell ? TGRichMessageTableCellFlagHeader : 0;
        if (cell.content.alignment == TGArticleTextAlignmentCenter)
            flags |= TGRichMessageTableCellFlagAlignCenter;
        else if (cell.content.alignment == TGArticleTextAlignmentRight)
            flags |= TGRichMessageTableCellFlagAlignRight;
        if (cell.verticalAlignment == TGArticleTableVerticalAlignmentMiddle)
            flags |= TGRichMessageTableCellFlagVerticalAlignMiddle;
        else if (cell.verticalAlignment == TGArticleTableVerticalAlignmentBottom)
            flags |= TGRichMessageTableCellFlagVerticalAlignBottom;
        if (cell.row >= 0 && cell.row < (NSInteger)rows.count)
            [rows[(NSUInteger)cell.row] addObject:[[TGRichMessageTableCell alloc] initWithFlags:flags text:[cell.content richText] colspan:(int32_t)cell.colspan rowspan:(int32_t)cell.rowspan]];
    }
    TGRichMessageBlock *richBlock = [[TGRichMessageBlock alloc] initWithKind:TGRichMessageBlockKindTable];
    richBlock.flags = (table.bordered ? TGRichMessageBlockFlagTableBordered : 0) | (table.compact ? TGRichMessageBlockFlagTableCompact : 0);
    richBlock.rows = rows;
    return richBlock;
}

+ (TGRichMessageBlock *)richMediaForBlock:(TGArticleBlock *)block photos:(NSMutableDictionary *)photos documents:(NSMutableDictionary *)documents
{
    NSMutableArray *mediaBlocks = [[NSMutableArray alloc] init];
    for (TGArticleMedia *media in block.medias)
    {
        TGRichMessageBlock *mediaBlock = [media richBlockWithSpoiler:block.spoiler];
        [mediaBlocks addObject:mediaBlock];
        if ([media.attachment isKindOfClass:[TGImageMediaAttachment class]])
            photos[@(mediaBlock.identifier)] = media.attachment;
        else if (media.attachment != nil)
            documents[@(mediaBlock.identifier)] = media.attachment;
    }
    TGRichMessageBlock *richBlock = mediaBlocks[0];
    if (mediaBlocks.count > 1)
    {
        richBlock = [[TGRichMessageBlock alloc] initWithKind:TGRichMessageBlockKindCollage];
        richBlock.blocks = mediaBlocks;
    }
    richBlock.caption = [block richText];
    return richBlock;
}

+ (TGRichMessage *)richMessageWithBlocks:(NSArray *)blocks
{
    NSMutableArray *richBlocks = [[NSMutableArray alloc] init];
    NSMutableDictionary *photos = [[NSMutableDictionary alloc] init];
    NSMutableDictionary *documents = [[NSMutableDictionary alloc] init];
    TGArticleBlock *previousBlock = nil;
    for (TGArticleBlock *block in blocks)
    {
        if (block.kind != TGArticleBlockKindDivider && ![block hasContent])
        {
            previousBlock = nil;
            continue;
        }
        if ([block isListItem])
        {
            int32_t itemFlags = block.kind != TGArticleBlockKindCheckItem ? 0 : (TGRichMessageListItemFlagCheckbox | (block.checked ? TGRichMessageListItemFlagChecked : 0));
            TGRichMessageListItem *item = [[TGRichMessageListItem alloc] initWithFlags:itemFlags number:nil text:[block richText] blocks:nil value:0 numberingType:nil];
            if ([previousBlock isListItem] && previousBlock.kind == block.kind)
            {
                TGRichMessageBlock *list = [richBlocks lastObject];
                list.items = [list.items arrayByAddingObject:item];
            }
            else
            {
                TGRichMessageBlock *list = [[TGRichMessageBlock alloc] initWithKind:[self richKindForBlock:block]];
                list.items = @[item];
                [richBlocks addObject:list];
            }
        }
        else if (block.kind == TGArticleBlockKindTable)
            [richBlocks addObject:[self richTableForTable:block.table]];
        else if (block.kind == TGArticleBlockKindFormula)
        {
            TGRichMessageBlock *richBlock = [[TGRichMessageBlock alloc] initWithKind:TGRichMessageBlockKindMath];
            richBlock.string = block.formula;
            [richBlocks addObject:richBlock];
        }
        else if (block.kind == TGArticleBlockKindMedia)
            [richBlocks addObject:[self richMediaForBlock:block photos:photos documents:documents]];
        else
        {
            TGRichMessageBlock *richBlock = [[TGRichMessageBlock alloc] initWithKind:[self richKindForBlock:block]];
            if (block.kind != TGArticleBlockKindDivider)
                richBlock.text = [block richText];
            if (block.kind == TGArticleBlockKindHeading)
                richBlock.level = MAX(1, MIN(6, block.level));
            if (block.kind == TGArticleBlockKindCode)
                richBlock.string = @"";
            [richBlocks addObject:richBlock];
        }
        previousBlock = block;
    }
    return [[TGRichMessage alloc] initWithRtl:false part:false blocks:richBlocks photos:photos documents:documents];
}

+ (NSString *)textWithBlocks:(NSArray *)blocks entities:(NSArray **)entities
{
    NSMutableString *text = [[NSMutableString alloc] init];
    NSMutableArray *result = [[NSMutableArray alloc] init];
    for (NSUInteger index = 0; index < blocks.count; index++)
    {
        TGArticleBlock *block = blocks[index];
        if (block.kind == TGArticleBlockKindTable)
        {
            for (TGArticleBlock *row in [block.table plainRows])
            {
                if (![row hasVisibleText])
                    continue;
                if (text.length != 0)
                    [text appendString:@"\n"];
                [[row blockWithFormulaSources] appendToText:text entities:result];
            }
            continue;
        }
        if (block.kind == TGArticleBlockKindFormula && block.formula.length != 0)
        {
            [text appendFormat:text.length != 0 ? @"\n%@" : @"%@", block.formula];
            continue;
        }
        if (block.kind == TGArticleBlockKindDivider || ![block hasVisibleText])
            continue;
        if (text.length != 0)
            [text appendString:@"\n"];
        if (block.kind == TGArticleBlockKindBulletItem)
            [text appendString:@"• "];
        else if (block.kind == TGArticleBlockKindNumberedItem)
            [text appendFormat:@"%d. ", [self numberOfItemAtIndex:index inBlocks:blocks]];
        else if (block.kind == TGArticleBlockKindCheckItem)
            [text appendString:block.checked ? @"☑ " : @"☐ "];
        [[block blockWithFormulaSources] appendToText:text entities:result];
    }
    if (entities != NULL)
        *entities = result;
    return text;
}

+ (NSString *)draftKeyForPeerId:(int64_t)peerId topicId:(int32_t)topicId
{
    return [NSString stringWithFormat:@"%lld_%d", peerId, topicId];
}

+ (NSString *)draftPathForKey:(NSString *)key
{
    return [[[TGAppDelegate documentsPath] stringByAppendingPathComponent:@"articledrafts"] stringByAppendingPathComponent:key];
}

+ (NSArray *)draftForKey:(NSString *)key
{
    NSData *data = [[NSData alloc] initWithContentsOfFile:[self draftPathForKey:key]];
    if (data.length == 0)
        return nil;
    NSArray *blocks = nil;
    @try
    {
        blocks = [NSKeyedUnarchiver unarchiveObjectWithData:data];
    }
    @catch (NSException *exception)
    {
        TGLog(@"ARTICLE draft %@", exception);
    }
    if (![blocks isKindOfClass:[NSArray class]])
        return nil;
    for (id block in blocks)
    {
        if (![block isKindOfClass:[TGArticleBlock class]])
            return nil;
    }
    return blocks.count == 0 ? nil : blocks;
}

+ (void)saveDraft:(NSArray *)blocks forKey:(NSString *)key
{
    NSString *path = [self draftPathForKey:key];
    if ([self blocksAreEmpty:blocks])
    {
        [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
        return;
    }
    [[NSFileManager defaultManager] createDirectoryAtPath:[path stringByDeletingLastPathComponent] withIntermediateDirectories:true attributes:nil error:NULL];
    [[NSKeyedArchiver archivedDataWithRootObject:blocks] writeToFile:path atomically:true];
}

@end
