#import "TGEmojiText.h"

#import <objc/runtime.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

static const CGFloat TGEmojiTextImageScale = 1.12f;
static const CGFloat TGEmojiTextAdvanceScale = 1.2f;
static const CGFloat TGEmojiTextDescentScale = 0.2f;
static const CGFloat TGEmojiTextShrinkAllowance = 0.35f;
static const CGFloat TGEmojiTextUnboundedLength = 100000.0f;
static const CGFloat TGEmojiTextDisabledAlpha = 0.5f;

static NSString *const TGEmojiTextContentAttribute = @"TGEmojiTextContent";
static NSString *const TGEmojiTextFontAttribute = @"TGEmojiTextFont";

typedef struct
{
    CGFloat ascent;
    CGFloat descent;
    CGFloat width;
} TGEmojiTextRunMetrics;

@interface TGEmojiTextLine : NSObject
{
@public
    id _line;
    CGFloat _width;
    CGFloat _height;
    CGFloat _ascender;
}

@end

@implementation TGEmojiTextLine

@end

static void TGEmojiTextRunDeallocate(void *context)
{
    free(context);
}

static CGFloat TGEmojiTextRunAscent(void *context)
{
    return ((TGEmojiTextRunMetrics *)context)->ascent;
}

static CGFloat TGEmojiTextRunDescent(void *context)
{
    return ((TGEmojiTextRunMetrics *)context)->descent;
}

static CGFloat TGEmojiTextRunWidth(void *context)
{
    return ((TGEmojiTextRunMetrics *)context)->width;
}

static void TGEmojiTextSetRunMetrics(NSMutableAttributedString *string, NSRange range, CGFloat ascent, CGFloat descent, CGFloat width)
{
    TGEmojiTextRunMetrics *metrics = (TGEmojiTextRunMetrics *)malloc(sizeof(TGEmojiTextRunMetrics));
    if (metrics == NULL)
        return;
    metrics->ascent = ascent;
    metrics->descent = descent;
    metrics->width = width;

    CTRunDelegateCallbacks callbacks;
    callbacks.version = kCTRunDelegateVersion1;
    callbacks.dealloc = TGEmojiTextRunDeallocate;
    callbacks.getAscent = TGEmojiTextRunAscent;
    callbacks.getDescent = TGEmojiTextRunDescent;
    callbacks.getWidth = TGEmojiTextRunWidth;
    CTRunDelegateRef delegate = CTRunDelegateCreate(&callbacks, metrics);
    if (delegate == NULL)
    {
        free(metrics);
        return;
    }
    CFAttributedStringSetAttribute((__bridge CFMutableAttributedStringRef)string, CFRangeMake((CFIndex)range.location, (CFIndex)range.length), kCTRunDelegateAttributeName, delegate);
    CFRelease(delegate);
}

static NSRange TGEmojiTextNextRange(NSString *text, NSUInteger index)
{
    NSUInteger length = text.length;
    CFStringInlineBuffer buffer;
    CFStringInitInlineBuffer((__bridge CFStringRef)text, &buffer, CFRangeMake(0, (CFIndex)length));
    while (index < length)
    {
        UniChar character = CFStringGetCharacterFromInlineBuffer(&buffer, (CFIndex)index);
        if (character < 0x203c && character != 0xa9 && character != 0xae)
        {
            index++;
            continue;
        }
        NSRange range = NSMakeRange(0, 0);
        if (!TGEmojiPackMatchAtIndex(text, index, &range))
        {
            index++;
            continue;
        }
        if (TGEmojiNeedsPack([text substringWithRange:range]))
            return range;
        index = NSMaxRange(range);
    }
    return NSMakeRange(NSNotFound, 0);
}

bool TGEmojiTextNeedsReplacement(NSString *text)
{
    if (text.length == 0 || TGCurrentEmojiRenderMode() == TGEmojiRenderModeStockOnly)
        return false;
    return TGEmojiTextNextRange(text, 0).location != NSNotFound;
}

static CGFloat TGEmojiTextFontSizeAtIndex(NSAttributedString *string, NSUInteger index)
{
    NSDictionary *attributes = [string attributesAtIndex:index effectiveRange:NULL];
    id coreTextFont = attributes[(__bridge NSString *)kCTFontAttributeName];
    if ([coreTextFont isKindOfClass:[UIFont class]])
        return ((UIFont *)coreTextFont).pointSize;
    if (coreTextFont != nil)
        return CTFontGetSize((__bridge CTFontRef)coreTextFont);
    return [UIFont systemFontSize];
}

static void TGEmojiTextReplace(NSMutableAttributedString *string)
{
    NSString *text = [string.string copy];
    NSRange range = TGEmojiTextNextRange(text, 0);
    while (range.location != NSNotFound)
    {
        CGFloat fontSize = TGEmojiTextFontSizeAtIndex(string, range.location);
        CGFloat side = MAX(1.0f, fontSize * TGEmojiTextImageScale);
        CGFloat descent = fontSize * TGEmojiTextDescentScale;
        NSString *placeholder = [@"" stringByPaddingToLength:range.length withString:@"\uFFFC" startingAtIndex:0];
        [string replaceCharactersInRange:range withString:placeholder];
        NSRange firstRange = NSMakeRange(range.location, 1);
        TGEmojiTextSetRunMetrics(string, firstRange, side - descent, descent, fontSize * TGEmojiTextAdvanceScale);
        [string addAttribute:TGEmojiTextContentAttribute value:[text substringWithRange:range] range:firstRange];
        if (range.length > 1)
            TGEmojiTextSetRunMetrics(string, NSMakeRange(range.location + 1, range.length - 1), side - descent, descent, 0.0f);
        range = TGEmojiTextNextRange(text, NSMaxRange(range));
    }
}

NSAttributedString *TGEmojiTextCoreTextString(NSAttributedString *string)
{
    if (!TGEmojiTextNeedsReplacement(string.string))
        return string;
    NSMutableAttributedString *result = [string mutableCopy];
    TGEmojiTextReplace(result);
    return result;
}

static void TGEmojiTextDrawContent(id content, CGRect rect)
{
    if ([content isKindOfClass:[NSString class]])
    {
        CGFloat side = rect.size.height;
        UIImage *image = TGEmojiImageOfSize(content, side);
        [image drawInRect:CGRectMake(rect.origin.x + (rect.size.width - side) / 2.0f, rect.origin.y, side, side)];
    }
    else
        [(UIImage *)[content valueForKey:@"image"] drawInRect:rect];
}

static void TGEmojiTextDrawLineAtPoint(CTLineRef line, CGContextRef context, CGPoint origin, bool drawsContent)
{
    CFArrayRef runs = CTLineGetGlyphRuns(line);
    CFIndex count = CFArrayGetCount(runs);
    for (CFIndex index = 0; index < count; index++)
    {
        CTRunRef run = (CTRunRef)CFArrayGetValueAtIndex(runs, index);
        CFIndex glyphCount = CTRunGetGlyphCount(run);
        if (glyphCount == 0)
            continue;
        NSDictionary *attributes = (__bridge NSDictionary *)CTRunGetAttributes(run);
        if (attributes[(__bridge NSString *)kCTRunDelegateAttributeName] == nil)
        {
            CGContextSaveGState(context);
            CGContextSetTextPosition(context, origin.x, origin.y);
            CTRunDraw(run, context, CFRangeMake(0, 0));
            CGContextRestoreGState(context);
            continue;
        }
        id content = attributes[TGEmojiTextContentAttribute];
        if (content == nil || !drawsContent)
            continue;
        CGPoint position = CGPointZero;
        CTRunGetPositions(run, CFRangeMake(0, 1), &position);
        CGFloat ascent = 0.0f;
        CGFloat descent = 0.0f;
        CGFloat width = (CGFloat)CTRunGetTypographicBounds(run, CFRangeMake(0, glyphCount), &ascent, &descent, NULL);
        TGEmojiTextDrawContent(content, CGRectMake(origin.x + position.x, origin.y - ascent, width, ascent + descent));
    }
}

static bool TGEmojiTextLineHasContent(CTLineRef line)
{
    CFArrayRef runs = CTLineGetGlyphRuns(line);
    CFIndex count = CFArrayGetCount(runs);
    for (CFIndex index = 0; index < count; index++)
    {
        if (((__bridge NSDictionary *)CTRunGetAttributes((CTRunRef)CFArrayGetValueAtIndex(runs, index)))[TGEmojiTextContentAttribute] != nil)
            return true;
    }
    return false;
}

void TGEmojiTextDrawLine(CTLineRef line, CGContextRef context)
{
    if (line == NULL || context == NULL)
        return;
    if (!TGEmojiTextLineHasContent(line))
    {
        CTLineDraw(line, context);
        return;
    }
    CGAffineTransform textMatrix = CGContextGetTextMatrix(context);
    CGPoint position = CGContextGetTextPosition(context);
    UIGraphicsPushContext(context);
    TGEmojiTextDrawLineAtPoint(line, context, position, true);
    UIGraphicsPopContext();
    CGContextSetTextMatrix(context, textMatrix);
    CGContextSetTextPosition(context, position.x, position.y);
}

static NSMutableDictionary *TGEmojiTextFontAttributes(UIFont *font)
{
    NSMutableDictionary *attributes = [[NSMutableDictionary alloc] init];
    if (font == nil)
        font = TGSystemFontOfSize([UIFont systemFontSize]);
    CTFontRef coreTextFont = TGCoreTextFontForUIFont(font);
    if (coreTextFont != NULL)
    {
        attributes[(__bridge NSString *)kCTFontAttributeName] = (__bridge id)coreTextFont;
        CFRelease(coreTextFont);
    }
    attributes[TGEmojiTextFontAttribute] = font;
    return attributes;
}

static NSAttributedString *TGEmojiTextPlainString(NSString *text, UIFont *font)
{
    NSMutableDictionary *attributes = TGEmojiTextFontAttributes(font);
    attributes[(__bridge NSString *)kCTForegroundColorFromContextAttributeName] = @true;
    NSMutableAttributedString *string = [[NSMutableAttributedString alloc] initWithString:text attributes:attributes];
    TGEmojiTextReplace(string);
    return string;
}

static NSAttributedString *TGEmojiTextRichString(NSAttributedString *source, bool colorFromContext)
{
    NSString *text = source.string;
    NSMutableAttributedString *string = [[NSMutableAttributedString alloc] initWithString:text];
    NSMutableArray *attachments = [[NSMutableArray alloc] init];
    NSUInteger index = 0;
    while (index < text.length)
    {
        NSRange range = NSMakeRange(0, 0);
        NSDictionary *sourceAttributes = [source attributesAtIndex:index effectiveRange:&range];
        NSMutableDictionary *attributes = TGEmojiTextFontAttributes(sourceAttributes[@"NSFont"]);
        UIColor *color = colorFromContext ? nil : sourceAttributes[@"NSColor"];
        if (color != nil)
            attributes[(__bridge NSString *)kCTForegroundColorAttributeName] = (__bridge id)color.CGColor;
        else
            attributes[(__bridge NSString *)kCTForegroundColorFromContextAttributeName] = @true;
        if (sourceAttributes[@"NSUnderline"] != nil)
            attributes[(__bridge NSString *)kCTUnderlineStyleAttributeName] = sourceAttributes[@"NSUnderline"];
        [string setAttributes:attributes range:range];

        id attachment = sourceAttributes[@"NSAttachment"];
        if (attachment != nil)
        {
            if ([attachment valueForKey:@"image"] == nil)
                return nil;
            [attachments addObject:@[attachment, [NSValue valueWithRange:range]]];
        }
        index = NSMaxRange(range);
    }
    TGEmojiTextReplace(string);
    for (NSArray *entry in attachments)
    {
        CGRect bounds = [[entry[0] valueForKey:@"bounds"] CGRectValue];
        if (CGRectIsEmpty(bounds))
            bounds.size = ((UIImage *)[entry[0] valueForKey:@"image"]).size;
        NSRange range = [entry[1] rangeValue];
        for (NSUInteger location = range.location; location < NSMaxRange(range); location++)
            TGEmojiTextSetRunMetrics(string, NSMakeRange(location, 1), CGRectGetMaxY(bounds), -bounds.origin.y, bounds.size.width);
        [string addAttribute:TGEmojiTextContentAttribute value:entry[0] range:range];
    }
    return string;
}

static void TGEmojiTextMeasureFonts(NSAttributedString *string, NSRange range, CGFloat *height, CGFloat *ascender)
{
    NSUInteger index = range.location;
    NSUInteger end = MAX(NSMaxRange(range), range.location + 1);
    while (index < end && index < string.length)
    {
        NSRange effectiveRange = NSMakeRange(0, 0);
        UIFont *font = [string attribute:TGEmojiTextFontAttribute atIndex:index effectiveRange:&effectiveRange];
        *height = MAX(*height, OGPlatformFontLineHeight(font));
        *ascender = MAX(*ascender, font.ascender);
        index = NSMaxRange(effectiveRange);
    }
}

static CTLineRef TGEmojiTextCreateTruncatedLine(CTTypesetterRef typesetter, NSAttributedString *string, NSRange range, CGFloat width, NSInteger lineBreakMode)
{
    NSMutableDictionary *attributes = [[string attributesAtIndex:range.location effectiveRange:NULL] mutableCopy];
    [attributes removeObjectForKey:(__bridge NSString *)kCTRunDelegateAttributeName];
    [attributes removeObjectForKey:TGEmojiTextContentAttribute];
    NSAttributedString *token = [[NSAttributedString alloc] initWithString:@"\u2026" attributes:attributes];
    CTLineTruncationType type = kCTLineTruncationEnd;
    if (lineBreakMode == NSLineBreakByTruncatingHead)
        type = kCTLineTruncationStart;
    else if (lineBreakMode == NSLineBreakByTruncatingMiddle)
        type = kCTLineTruncationMiddle;
    return OGPlatformCreateTruncatedLine(typesetter, (__bridge CFAttributedStringRef)string, CFRangeMake((CFIndex)range.location, (CFIndex)range.length), 0.0, width, type, (__bridge CFAttributedStringRef)token, false);
}

static NSArray *TGEmojiTextLines(NSAttributedString *string, CGSize size, NSInteger numberOfLines, NSInteger lineBreakMode, CGFloat lineSpacing)
{
    NSMutableArray *lines = [[NSMutableArray alloc] init];
    CTTypesetterRef typesetter = OGPlatformTextCreateTypesetter((__bridge CFAttributedStringRef)string);
    if (typesetter == NULL)
        return lines;

    NSString *text = string.string;
    CGFloat width = MIN(MAX(1.0f, size.width), TGEmojiTextUnboundedLength);
    CGFloat usedHeight = 0.0f;
    NSUInteger index = 0;
    bool finished = false;
    while (index < text.length && !finished)
    {
        NSRange newlineRange = [text rangeOfCharacterFromSet:[NSCharacterSet newlineCharacterSet] options:0 range:NSMakeRange(index, text.length - index)];
        NSUInteger paragraphEnd = newlineRange.location == NSNotFound ? text.length : newlineRange.location;

        TGEmojiTextLine *line = [[TGEmojiTextLine alloc] init];
        NSUInteger lineEnd = paragraphEnd;
        if (paragraphEnd > index && lineBreakMode != NSLineBreakByClipping)
        {
            CFIndex count = lineBreakMode == NSLineBreakByCharWrapping ? CTTypesetterSuggestClusterBreak(typesetter, (CFIndex)index, width) : CTTypesetterSuggestLineBreak(typesetter, (CFIndex)index, width);
            lineEnd = MIN(paragraphEnd, index + (NSUInteger)MAX((CFIndex)1, count));
        }
        TGEmojiTextMeasureFonts(string, NSMakeRange(index, lineEnd - index), &line->_height, &line->_ascender);

        finished = numberOfLines > 0 && (NSInteger)lines.count + 1 >= numberOfLines;
        if (!finished)
            finished = usedHeight + line->_height * 2.0f + lineSpacing > size.height + 0.5f;

        CTLineRef coreTextLine = NULL;
        if (finished && lineEnd < paragraphEnd && lineBreakMode >= NSLineBreakByTruncatingHead)
        {
            lineEnd = paragraphEnd;
            coreTextLine = TGEmojiTextCreateTruncatedLine(typesetter, string, NSMakeRange(index, lineEnd - index), width, lineBreakMode);
        }
        else if (lineEnd > index)
            coreTextLine = CTTypesetterCreateLine(typesetter, CFRangeMake((CFIndex)index, (CFIndex)(lineEnd - index)));
        if (coreTextLine != NULL)
        {
            line->_width = (CGFloat)MAX(0.0, CTLineGetTypographicBounds(coreTextLine, NULL, NULL, NULL) - CTLineGetTrailingWhitespaceWidth(coreTextLine));
            line->_line = (__bridge id)coreTextLine;
            CFRelease(coreTextLine);
        }
        [lines addObject:line];
        usedHeight += line->_height + lineSpacing;
        index = lineEnd == paragraphEnd && newlineRange.location != NSNotFound ? NSMaxRange(newlineRange) : lineEnd;
    }
    CFRelease(typesetter);
    return lines;
}

static CGSize TGEmojiTextLinesSize(NSArray *lines, CGFloat lineSpacing)
{
    CGSize size = CGSizeZero;
    for (TGEmojiTextLine *line in lines)
    {
        size.width = MAX(size.width, line->_width);
        size.height += line->_height + (size.height > 0.0f ? lineSpacing : 0.0f);
    }
    return CGSizeMake(ceil(size.width), ceil(size.height));
}

static bool TGEmojiTextLineIsRightToLeft(TGEmojiTextLine *line)
{
    if (line->_line == nil)
        return false;
    CFArrayRef runs = CTLineGetGlyphRuns((__bridge CTLineRef)line->_line);
    return CFArrayGetCount(runs) != 0 && (CTRunGetStatus((CTRunRef)CFArrayGetValueAtIndex(runs, 0)) & kCTRunStatusRightToLeft) != 0;
}

static void TGEmojiTextDrawLines(NSArray *lines, CGRect rect, NSInteger alignment, CGFloat lineSpacing, bool drawsContent)
{
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (context == NULL)
        return;
    CGAffineTransform textMatrix = CGContextGetTextMatrix(context);
    CGContextSetTextMatrix(context, CGAffineTransformMakeScale(1.0f, -1.0f));
    CGFloat y = rect.origin.y;
    for (TGEmojiTextLine *line in lines)
    {
        if (line->_line != nil)
        {
            CGFloat x = rect.origin.x;
            if (alignment == NSTextAlignmentCenter)
                x += CGFloor((rect.size.width - line->_width) / 2.0f);
            else if (alignment == NSTextAlignmentRight || (alignment > NSTextAlignmentRight && TGEmojiTextLineIsRightToLeft(line)))
                x += rect.size.width - line->_width;
            TGEmojiTextDrawLineAtPoint((__bridge CTLineRef)line->_line, context, CGPointMake(x, CGFloor(y + line->_ascender)), drawsContent);
        }
        y += line->_height + lineSpacing;
    }
    CGContextSetTextMatrix(context, textMatrix);
}

static NSArray *TGEmojiTextPlainLines(NSString *text, UIFont *font, CGSize size, NSInteger numberOfLines, NSInteger lineBreakMode)
{
    return TGEmojiTextLines(TGEmojiTextPlainString(text, font), size, numberOfLines, lineBreakMode, 0.0f);
}

bool TGEmojiTextDrawAttributedString(NSAttributedString *string, CGRect rect)
{
    if (!TGEmojiTextNeedsReplacement(string.string))
        return false;
    NSAttributedString *richString = TGEmojiTextRichString(string, false);
    if (richString == nil)
        return false;
    TGEmojiTextDrawLines(TGEmojiTextLines(richString, rect.size, 0, NSLineBreakByTruncatingTail, 0.0f), rect, NSTextAlignmentLeft, 0.0f, true);
    return true;
}

static NSAttributedString *TGEmojiTextLabelRichText(UILabel *label, CGFloat *lineSpacing)
{
    if (![label respondsToSelector:@selector(attributedText)])
        return nil;
    NSAttributedString *string = label.attributedText;
    if (string.length == 0)
        return nil;
    NSRange range = NSMakeRange(0, 0);
    NSDictionary *attributes = [string attributesAtIndex:0 longestEffectiveRange:&range inRange:NSMakeRange(0, string.length)];
    id paragraphStyle = attributes[@"NSParagraphStyle"];
    if (paragraphStyle != nil)
        *lineSpacing = [[paragraphStyle valueForKey:@"lineSpacing"] floatValue];
    if (range.length == string.length && attributes[@"NSUnderline"] == nil && attributes[@"NSAttachment"] == nil)
        return nil;
    return string;
}

static CGFloat TGEmojiTextLabelMinimumScale(UILabel *label, CGFloat fontSize)
{
    CGFloat allowance = 1.0f;
    if (label.adjustsFontSizeToFitWidth && fontSize > FLT_EPSILON)
    {
        CGFloat scale = 0.0f;
        if ([label respondsToSelector:@selector(minimumScaleFactor)])
            scale = [[label valueForKey:@"minimumScaleFactor"] floatValue];
        else if ([label respondsToSelector:NSSelectorFromString(@"minimumFontSize")])
            scale = [[label valueForKey:@"minimumFontSize"] floatValue] / fontSize;
        allowance = MIN(1.0f, scale);
    }
    return allowance;
}

static NSArray *TGEmojiTextLabelLines(UILabel *label, CGSize size, NSInteger numberOfLines, bool colorFromContext, CGFloat *lineSpacing)
{
    NSAttributedString *richText = TGEmojiTextLabelRichText(label, lineSpacing);
    if (richText != nil)
    {
        NSAttributedString *string = TGEmojiTextRichString(richText, colorFromContext);
        return string == nil ? nil : TGEmojiTextLines(string, size, numberOfLines, label.lineBreakMode, *lineSpacing);
    }
    return TGEmojiTextLines(TGEmojiTextPlainString(label.text, label.font), size, numberOfLines, label.lineBreakMode, *lineSpacing);
}

static NSArray *TGEmojiTextLabelLinesForDrawing(UILabel *label, CGSize size, bool colorFromContext, CGFloat *lineSpacing)
{
    if (label.numberOfLines == 1 && TGEmojiTextLabelRichText(label, lineSpacing) == nil)
    {
        UIFont *font = label.font;
        CGFloat width = TGEmojiTextLinesSize(TGEmojiTextPlainLines(label.text, font, CGSizeMake(TGEmojiTextUnboundedLength, size.height), 1, NSLineBreakByClipping), 0.0f).width;
        if (width > size.width && size.width > 0.0f)
        {
            CGFloat scale = MAX(size.width / width, TGEmojiTextLabelMinimumScale(label, font.pointSize));
            if (width - size.width <= font.pointSize * TGEmojiTextShrinkAllowance)
                scale = size.width / width;
            if (scale < 1.0f)
                return TGEmojiTextPlainLines(label.text, [font fontWithSize:floor(font.pointSize * scale * 4.0f) / 4.0f], size, 1, label.lineBreakMode);
        }
    }
    return TGEmojiTextLabelLines(label, size, label.numberOfLines, colorFromContext, lineSpacing);
}

typedef void (*TGEmojiTextLabelDraw)(id, SEL, CGRect);
typedef CGRect (*TGEmojiTextLabelRect)(id, SEL, CGRect, NSInteger);
typedef CGSize (*TGEmojiTextLabelSize)(id, SEL, CGSize);

static TGEmojiTextLabelDraw TGEmojiTextOriginalLabelDraw = NULL;
static TGEmojiTextLabelRect TGEmojiTextOriginalLabelRect = NULL;
static TGEmojiTextLabelSize TGEmojiTextOriginalLabelSize = NULL;

static void TGEmojiTextDrawLabel(UILabel *self, SEL selector, CGRect rect)
{
    CGContextRef context = UIGraphicsGetCurrentContext();
    bool highlighted = self.highlighted && self.highlightedTextColor != nil;
    CGFloat lineSpacing = 0.0f;
    NSArray *lines = context != NULL && TGEmojiTextNeedsReplacement(self.text) ? TGEmojiTextLabelLinesForDrawing(self, rect.size, highlighted, &lineSpacing) : nil;
    if (lines.count == 0)
    {
        TGEmojiTextOriginalLabelDraw(self, selector, rect);
        return;
    }

    CGFloat height = TGEmojiTextLinesSize(lines, lineSpacing).height;
    CGRect textRect = CGRectMake(rect.origin.x, rect.origin.y + CGFloor((rect.size.height - height) / 2.0f), rect.size.width, height);
    CGContextSaveGState(context);
    if (!self.enabled)
        CGContextSetAlpha(context, TGEmojiTextDisabledAlpha);
    if (self.shadowColor != nil && !CGSizeEqualToSize(self.shadowOffset, CGSizeZero))
    {
        CGFloat shadowSpacing = 0.0f;
        NSArray *shadowLines = TGEmojiTextLabelLinesForDrawing(self, rect.size, true, &shadowSpacing);
        CGContextSetFillColorWithColor(context, self.shadowColor.CGColor);
        TGEmojiTextDrawLines(shadowLines, CGRectOffset(textRect, self.shadowOffset.width, self.shadowOffset.height), self.textAlignment, shadowSpacing, false);
    }
    UIColor *color = highlighted ? self.highlightedTextColor : self.textColor;
    CGContextSetFillColorWithColor(context, (color ?: [UIColor blackColor]).CGColor);
    TGEmojiTextDrawLines(lines, textRect, self.textAlignment, lineSpacing, true);
    CGContextRestoreGState(context);
}

static CGRect TGEmojiTextRectForLabel(UILabel *self, SEL selector, CGRect bounds, NSInteger numberOfLines)
{
    CGRect original = TGEmojiTextOriginalLabelRect(self, selector, bounds, numberOfLines);
    if (!TGEmojiTextNeedsReplacement(self.text))
        return original;
    CGFloat lineSpacing = 0.0f;
    NSArray *lines = TGEmojiTextLabelLines(self, bounds.size, numberOfLines, false, &lineSpacing);
    if (lines.count == 0)
        return original;

    CGSize size = TGEmojiTextLinesSize(lines, lineSpacing);
    size.width = MIN(size.width, bounds.size.width);
    size.height = MIN(size.height, bounds.size.height);
    CGRect result = CGRectMake(original.origin.x, original.origin.y, size.width, size.height);
    if (ABS(original.origin.x - bounds.origin.x) > 0.5f)
        result.origin.x = self.textAlignment == NSTextAlignmentCenter ? CGFloor(CGRectGetMidX(original) - size.width / 2.0f) : CGRectGetMaxX(original) - size.width;
    if (ABS(original.origin.y - bounds.origin.y) > 0.5f)
        result.origin.y = CGFloor(CGRectGetMidY(original) - size.height / 2.0f);
    return result;
}

static CGSize TGEmojiTextSizeForLabel(UILabel *self, SEL selector, CGSize size)
{
    if (!TGEmojiTextNeedsReplacement(self.text))
        return TGEmojiTextOriginalLabelSize(self, selector, size);
    CGSize constrainedSize = CGSizeMake(size.width > 0.0f && self.numberOfLines != 1 ? size.width : TGEmojiTextUnboundedLength, TGEmojiTextUnboundedLength);
    CGFloat lineSpacing = 0.0f;
    NSArray *lines = TGEmojiTextLabelLines(self, constrainedSize, self.numberOfLines, false, &lineSpacing);
    return lines.count == 0 ? TGEmojiTextOriginalLabelSize(self, selector, size) : TGEmojiTextLinesSize(lines, lineSpacing);
}

static bool TGEmojiTextHandlesString(NSString *text, UIFont *font)
{
    return font != nil && TGEmojiTextNeedsReplacement(text) && ![font.fontName isEqualToString:@"AppleColorEmoji"];
}

static CGSize TGEmojiTextMeasure(NSString *text, UIFont *font, CGSize size, NSInteger numberOfLines, NSInteger lineBreakMode)
{
    CGSize result = TGEmojiTextLinesSize(TGEmojiTextPlainLines(text, font, size, numberOfLines, lineBreakMode), 0.0f);
    return CGSizeMake(MIN(result.width, size.width), result.height);
}

static CGSize TGEmojiTextDraw(NSString *text, UIFont *font, CGRect rect, NSInteger numberOfLines, NSInteger lineBreakMode, NSInteger alignment)
{
    NSArray *lines = TGEmojiTextPlainLines(text, font, rect.size, numberOfLines, lineBreakMode);
    TGEmojiTextDrawLines(lines, rect, alignment, 0.0f, true);
    CGSize size = TGEmojiTextLinesSize(lines, 0.0f);
    return CGSizeMake(MIN(size.width, rect.size.width), size.height);
}

static CGSize TGEmojiTextUnboundedSize(void)
{
    return CGSizeMake(TGEmojiTextUnboundedLength, TGEmojiTextUnboundedLength);
}

static CGSize (*TGEmojiTextOriginalSize)(id, SEL, UIFont *) = NULL;
static CGSize (*TGEmojiTextOriginalSizeForWidth)(id, SEL, UIFont *, CGFloat, NSInteger) = NULL;
static CGSize (*TGEmojiTextOriginalConstrainedSize)(id, SEL, UIFont *, CGSize) = NULL;
static CGSize (*TGEmojiTextOriginalConstrainedSizeWithMode)(id, SEL, UIFont *, CGSize, NSInteger) = NULL;
static CGSize (*TGEmojiTextOriginalDrawAtPoint)(id, SEL, CGPoint, UIFont *) = NULL;
static CGSize (*TGEmojiTextOriginalDrawAtPointForWidth)(id, SEL, CGPoint, CGFloat, UIFont *, NSInteger) = NULL;
static CGSize (*TGEmojiTextOriginalDrawInRect)(id, SEL, CGRect, UIFont *) = NULL;
static CGSize (*TGEmojiTextOriginalDrawInRectWithMode)(id, SEL, CGRect, UIFont *, NSInteger) = NULL;
static CGSize (*TGEmojiTextOriginalDrawInRectWithAlignment)(id, SEL, CGRect, UIFont *, NSInteger, NSInteger) = NULL;

static CGSize TGEmojiTextSize(NSString *self, SEL selector, UIFont *font)
{
    if (!TGEmojiTextHandlesString(self, font))
        return TGEmojiTextOriginalSize(self, selector, font);
    return TGEmojiTextMeasure(self, font, TGEmojiTextUnboundedSize(), 1, NSLineBreakByClipping);
}

static CGSize TGEmojiTextSizeForWidth(NSString *self, SEL selector, UIFont *font, CGFloat width, NSInteger lineBreakMode)
{
    if (!TGEmojiTextHandlesString(self, font))
        return TGEmojiTextOriginalSizeForWidth(self, selector, font, width, lineBreakMode);
    return TGEmojiTextMeasure(self, font, CGSizeMake(width, TGEmojiTextUnboundedLength), 1, lineBreakMode);
}

static CGSize TGEmojiTextConstrainedSize(NSString *self, SEL selector, UIFont *font, CGSize size)
{
    if (!TGEmojiTextHandlesString(self, font))
        return TGEmojiTextOriginalConstrainedSize(self, selector, font, size);
    return TGEmojiTextMeasure(self, font, size, 0, NSLineBreakByWordWrapping);
}

static CGSize TGEmojiTextConstrainedSizeWithMode(NSString *self, SEL selector, UIFont *font, CGSize size, NSInteger lineBreakMode)
{
    if (!TGEmojiTextHandlesString(self, font))
        return TGEmojiTextOriginalConstrainedSizeWithMode(self, selector, font, size, lineBreakMode);
    return TGEmojiTextMeasure(self, font, size, 0, lineBreakMode);
}

static CGSize TGEmojiTextDrawAtPoint(NSString *self, SEL selector, CGPoint point, UIFont *font)
{
    if (!TGEmojiTextHandlesString(self, font))
        return TGEmojiTextOriginalDrawAtPoint(self, selector, point, font);
    return TGEmojiTextDraw(self, font, (CGRect){point, TGEmojiTextUnboundedSize()}, 1, NSLineBreakByClipping, NSTextAlignmentLeft);
}

static CGSize TGEmojiTextDrawAtPointForWidth(NSString *self, SEL selector, CGPoint point, CGFloat width, UIFont *font, NSInteger lineBreakMode)
{
    if (!TGEmojiTextHandlesString(self, font))
        return TGEmojiTextOriginalDrawAtPointForWidth(self, selector, point, width, font, lineBreakMode);
    return TGEmojiTextDraw(self, font, CGRectMake(point.x, point.y, width, TGEmojiTextUnboundedLength), 1, lineBreakMode, NSTextAlignmentLeft);
}

static CGSize TGEmojiTextDrawInRect(NSString *self, SEL selector, CGRect rect, UIFont *font)
{
    if (!TGEmojiTextHandlesString(self, font))
        return TGEmojiTextOriginalDrawInRect(self, selector, rect, font);
    return TGEmojiTextDraw(self, font, rect, 0, NSLineBreakByWordWrapping, NSTextAlignmentLeft);
}

static CGSize TGEmojiTextDrawInRectWithMode(NSString *self, SEL selector, CGRect rect, UIFont *font, NSInteger lineBreakMode)
{
    if (!TGEmojiTextHandlesString(self, font))
        return TGEmojiTextOriginalDrawInRectWithMode(self, selector, rect, font, lineBreakMode);
    return TGEmojiTextDraw(self, font, rect, 0, lineBreakMode, NSTextAlignmentLeft);
}

static CGSize TGEmojiTextDrawInRectWithAlignment(NSString *self, SEL selector, CGRect rect, UIFont *font, NSInteger lineBreakMode, NSInteger alignment)
{
    if (!TGEmojiTextHandlesString(self, font))
        return TGEmojiTextOriginalDrawInRectWithAlignment(self, selector, rect, font, lineBreakMode, alignment);
    return TGEmojiTextDraw(self, font, rect, 0, lineBreakMode, alignment);
}

static bool TGEmojiTextPlatformSize(NSString *text, UIFont *font, CGSize constrainedSize, NSInteger lineBreakMode, bool singleLine, CGSize *size)
{
    if (!TGEmojiTextHandlesString(text, font))
        return false;
    *size = singleLine ? TGEmojiTextMeasure(text, font, TGEmojiTextUnboundedSize(), 1, NSLineBreakByClipping) : TGEmojiTextMeasure(text, font, constrainedSize, 0, lineBreakMode);
    return true;
}

static bool TGEmojiTextPlatformDraw(NSString *text, UIFont *font, CGPoint point)
{
    if (!TGEmojiTextHandlesString(text, font))
        return false;
    TGEmojiTextDraw(text, font, (CGRect){point, TGEmojiTextUnboundedSize()}, 1, NSLineBreakByClipping, NSTextAlignmentLeft);
    return true;
}

static void TGEmojiTextHook(Class targetClass, NSString *selectorName, IMP replacement, IMP *original)
{
    Method method = class_getInstanceMethod(targetClass, NSSelectorFromString(selectorName));
    if (method == NULL)
        return;
    *original = method_getImplementation(method);
    if (!class_addMethod(targetClass, NSSelectorFromString(selectorName), replacement, method_getTypeEncoding(method)))
        method_setImplementation(method, replacement);
}

static void TGEmojiTextRedrawView(UIView *view)
{
    if ([view isKindOfClass:[UILabel class]])
        [view setNeedsDisplay];
    [view setNeedsLayout];
    for (UIView *subview in view.subviews)
        TGEmojiTextRedrawView(subview);
}

static void TGEmojiTextRenderModeChanged(__unused CFNotificationCenterRef center, __unused void *observer, __unused CFStringRef name, __unused const void *object, __unused CFDictionaryRef userInfo)
{
    dispatch_async(dispatch_get_main_queue(), ^
    {
        for (UIWindow *window in [UIApplication sharedApplication].windows)
            TGEmojiTextRedrawView(window);
    });
}

void TGEmojiTextInstall(void)
{
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        Class labelClass = [UILabel class];
        TGEmojiTextHook(labelClass, @"drawTextInRect:", (IMP)TGEmojiTextDrawLabel, (IMP *)&TGEmojiTextOriginalLabelDraw);
        TGEmojiTextHook(labelClass, @"textRectForBounds:limitedToNumberOfLines:", (IMP)TGEmojiTextRectForLabel, (IMP *)&TGEmojiTextOriginalLabelRect);
        TGEmojiTextHook(labelClass, @"sizeThatFits:", (IMP)TGEmojiTextSizeForLabel, (IMP *)&TGEmojiTextOriginalLabelSize);

        Class stringClass = [NSString class];
        TGEmojiTextHook(stringClass, @"sizeWithFont:", (IMP)TGEmojiTextSize, (IMP *)&TGEmojiTextOriginalSize);
        TGEmojiTextHook(stringClass, @"sizeWithFont:forWidth:lineBreakMode:", (IMP)TGEmojiTextSizeForWidth, (IMP *)&TGEmojiTextOriginalSizeForWidth);
        TGEmojiTextHook(stringClass, @"sizeWithFont:constrainedToSize:", (IMP)TGEmojiTextConstrainedSize, (IMP *)&TGEmojiTextOriginalConstrainedSize);
        TGEmojiTextHook(stringClass, @"sizeWithFont:constrainedToSize:lineBreakMode:", (IMP)TGEmojiTextConstrainedSizeWithMode, (IMP *)&TGEmojiTextOriginalConstrainedSizeWithMode);
        TGEmojiTextHook(stringClass, @"drawAtPoint:withFont:", (IMP)TGEmojiTextDrawAtPoint, (IMP *)&TGEmojiTextOriginalDrawAtPoint);
        TGEmojiTextHook(stringClass, @"drawAtPoint:forWidth:withFont:lineBreakMode:", (IMP)TGEmojiTextDrawAtPointForWidth, (IMP *)&TGEmojiTextOriginalDrawAtPointForWidth);
        TGEmojiTextHook(stringClass, @"drawInRect:withFont:", (IMP)TGEmojiTextDrawInRect, (IMP *)&TGEmojiTextOriginalDrawInRect);
        TGEmojiTextHook(stringClass, @"drawInRect:withFont:lineBreakMode:", (IMP)TGEmojiTextDrawInRectWithMode, (IMP *)&TGEmojiTextOriginalDrawInRectWithMode);
        TGEmojiTextHook(stringClass, @"drawInRect:withFont:lineBreakMode:alignment:", (IMP)TGEmojiTextDrawInRectWithAlignment, (IMP *)&TGEmojiTextOriginalDrawInRectWithAlignment);

        OGPlatformTextSetReplacement(TGEmojiTextPlatformSize, TGEmojiTextPlatformDraw);

        CFNotificationCenterAddObserver(CFNotificationCenterGetLocalCenter(), NULL, TGEmojiTextRenderModeChanged, (__bridge CFStringRef)TGEmojiRenderModeChangedNotification, NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    });
}
