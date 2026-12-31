#import "TGArticleBlockView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramPlatform/OGPlatformText.h"

#import "TGArticleFormulaImage.h"
#import "TGArticleMediaView.h"
#import "TGArticleTableView.h"
#import "TGPresentation.h"

static const CGFloat TGArticleSideInset = 10.0f;
static const CGFloat TGArticleMarkerWidth = 30.0f;
static const CGFloat TGArticleQuoteInset = 10.0f;
static const CGFloat TGArticleTextInset = 8.0f;
static const CGFloat TGArticleTextLinePadding = 5.0f;
static const CGFloat TGArticleDividerHeight = 25.0f;
static const CGFloat TGArticleBodyFontSize = 17.0f;
static const CGFloat TGArticleCellFontSize = 15.0f;
static const CGFloat TGArticleCellInset = 3.0f;
static const CGFloat TGArticleFormulaFontSize = 19.0f;
static const CGFloat TGArticleFormulaVerticalInset = 12.0f;
static const CGFloat TGArticleMediaVerticalInset = 6.0f;
static const CGFloat TGArticleCaptionFontSize = 14.0f;
static NSString *const TGArticleAttachmentAttributeName = @"NSAttachment";
static NSString *const TGArticleLeadingCharacter = @"\u200B";
static NSString *const TGArticleBackgroundColorAttributeName = @"NSBackgroundColor";

@interface TGArticleTextView : UITextView

@property (nonatomic, copy) void (^deletedBackwardAtStart)(void);

@end

@implementation TGArticleTextView

- (NSUndoManager *)undoManager
{
    return nil;
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
- (void)deleteBackward
{
    if (self.selectedRange.location == 0 && self.selectedRange.length == 0)
    {
        if (self.deletedBackwardAtStart != nil)
            self.deletedBackwardAtStart();
        return;
    }
    [super deleteBackward];
}
#endif

@end

@interface TGArticleBlockView () <UITextViewDelegate>
{
    TGPresentation *_presentation;
    TGArticleTextView *_textView;
    UILabel *_placeholderLabel;
    UILabel *_markerLabel;
    UIButton *_checkButton;
    UIView *_decorationView;
    TGArticleTableView *_tableView;
    TGArticleMediaView *_mediaView;
    UIButton *_formulaButton;
    NSString *_shownFormula;
    CGFloat _shownFormulaWidth;
    bool _updatingText;
    bool _textLoaded;
    TGArticleBlockKind _loadedKind;
    int32_t _loadedLevel;
    bool _loadedHeaderCell;
    TGArticleTextAlignment _loadedAlignment;
}

@end

@implementation TGArticleBlockView

- (instancetype)initWithBlock:(TGArticleBlock *)block presentation:(TGPresentation *)presentation
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _block = block;
        _presentation = presentation;
        _typingFormat = [TGArticleTextFormat plainFormat];
        TGPresentationPallete *pallete = presentation.pallete;

        _decorationView = [[UIView alloc] init];
        _decorationView.userInteractionEnabled = false;
        [self addSubview:_decorationView];

        [self createStandaloneContentView];
        if ([block isText])
        {
            _textView = [[TGArticleTextView alloc] init];
            _textView.backgroundColor = [UIColor clearColor];
            _textView.opaque = false;
            _textView.scrollEnabled = false;
            _textView.scrollsToTop = false;
            _textView.keyboardAppearance = pallete.isDark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
            _textView.delegate = self;
            __weak TGArticleBlockView *weakSelf = self;
            _textView.deletedBackwardAtStart = ^
            {
                __strong TGArticleBlockView *strongSelf = weakSelf;
                [strongSelf.delegate articleBlockViewDeletedBackwardAtStart:strongSelf];
            };
            [self addSubview:_textView];

            _placeholderLabel = [[UILabel alloc] init];
            _placeholderLabel.backgroundColor = [UIColor clearColor];
            _placeholderLabel.textColor = pallete.secondaryTextColor;
            _placeholderLabel.userInteractionEnabled = false;
            [self addSubview:_placeholderLabel];
        }
    }
    return self;
}

- (void)dealloc
{
    _textView.delegate = nil;
}

- (void)createStandaloneContentView
{
    __weak TGArticleBlockView *weakSelf = self;
    if (_block.kind == TGArticleBlockKindTable)
    {
        _tableView = [[TGArticleTableView alloc] initWithPresentation:_presentation];
        _tableView.columnHandlePressed = ^(TGArticleBlock *content)
        {
            __strong TGArticleBlockView *strongSelf = weakSelf;
            [strongSelf.delegate articleBlockView:strongSelf pressedColumnHandleOfCell:content];
        };
        _tableView.rowHandlePressed = ^(TGArticleBlock *content)
        {
            __strong TGArticleBlockView *strongSelf = weakSelf;
            [strongSelf.delegate articleBlockView:strongSelf pressedRowHandleOfCell:content];
        };
        [self addSubview:_tableView];
    }
    else if (_block.kind == TGArticleBlockKindMedia)
    {
        _mediaView = [[TGArticleMediaView alloc] initWithPresentation:_presentation];
        _mediaView.mediaPressed = ^(NSUInteger index)
        {
            __strong TGArticleBlockView *strongSelf = weakSelf;
            [strongSelf.delegate articleBlockView:strongSelf pressedMediaAtIndex:index];
        };
        [self addSubview:_mediaView];
    }
    else if (_block.kind == TGArticleBlockKindFormula)
    {
        _formulaButton = [UIButton buttonWithType:UIButtonTypeCustom];
        [_formulaButton addTarget:self action:@selector(formulaPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_formulaButton];
    }
}

- (void)setDelegate:(id<TGArticleBlockViewDelegate>)delegate
{
    _delegate = delegate;
    _tableView.cellDelegate = delegate;
}

- (void)formulaPressed
{
    [self.delegate articleBlockViewPressedFormula:self];
}

- (TGArticleBlockView *)viewForBlock:(TGArticleBlock *)block
{
    if (block == nil)
        return nil;
    return block == _block ? self : [_tableView viewForContent:block];
}

- (void)setFocusedBlock:(TGArticleBlock *)block
{
    [_tableView setFocusedContent:block];
}

- (void)scrollToBlock:(TGArticleBlock *)block
{
    [_tableView scrollToContent:block];
}

- (void)updateMedia
{
    [_mediaView updateWithBlock:_block];
}

- (UIFont *)baseFont
{
    if (_block.kind == TGArticleBlockKindHeading)
    {
        static const CGFloat sizes[] = {28.0f, 24.0f, 21.0f, 19.0f, 17.0f, 15.0f};
        return TGBoldSystemFontOfSize(sizes[MAX(1, MIN(6, _block.level)) - 1]);
    }
    if (_block.kind == TGArticleBlockKindCode)
        return TGFixedSystemFontOfSize(15.0f);
    if (_block.kind == TGArticleBlockKindTableCell)
        return _block.headerCell ? TGBoldSystemFontOfSize(TGArticleCellFontSize) : TGSystemFontOfSize(TGArticleCellFontSize);
    if (_block.kind == TGArticleBlockKindMedia)
        return TGSystemFontOfSize(TGArticleCaptionFontSize);
    return TGSystemFontOfSize(TGArticleBodyFontSize);
}

- (UIFont *)fontForFormat:(TGArticleTextFormat *)format
{
    UIFont *font = [self baseFont];
    bool bold = (format.styles & TGArticleTextStyleBold) != 0 || _block.kind == TGArticleBlockKindHeading || _block.headerCell;
    bool italic = (format.styles & TGArticleTextStyleItalic) != 0;
    if (bold && italic)
        return [UIFont fontWithName:@"Helvetica-BoldOblique" size:font.pointSize] ?: font;
    if (bold)
        return TGBoldSystemFontOfSize(font.pointSize);
    if (italic)
        return TGItalicSystemFontOfSize(font.pointSize);
    return font;
}

- (NSDictionary *)attributesForFormat:(TGArticleTextFormat *)format
{
    TGPresentationPallete *pallete = _presentation.pallete;
    NSMutableDictionary *attributes = [[NSMutableDictionary alloc] init];
    attributes[NSFontAttributeName] = [self fontForFormat:format];
    attributes[NSForegroundColorAttributeName] = format.link != nil ? pallete.linkColor : pallete.textColor;
    if (format.styles & TGArticleTextStyleUnderline)
        attributes[NSUnderlineStyleAttributeName] = @1;
    if (format.styles & TGArticleTextStyleStrike)
        attributes[NSStrikethroughStyleAttributeName] = @1;
    if (format.styles & TGArticleTextStyleSpoiler)
        attributes[TGArticleBackgroundColorAttributeName] = [UIColor colorWithWhite:0.5f alpha:0.35f];
    if (format.formula != nil)
    {
        attributes[NSFontAttributeName] = TGFixedSystemFontOfSize([self baseFont].pointSize - 1.0f);
        attributes[TGArticleBackgroundColorAttributeName] = [pallete.accentColor colorWithAlphaComponent:0.15f];
    }
    if (_block.alignment != TGArticleTextAlignmentLeft)
    {
        NSMutableParagraphStyle *paragraphStyle = [[NSMutableParagraphStyle alloc] init];
        paragraphStyle.alignment = [self textAlignment];
        if (paragraphStyle != nil)
            attributes[NSParagraphStyleAttributeName] = paragraphStyle;
    }
    return attributes;
}

- (NSTextAlignment)textAlignment
{
    if (_block.alignment == TGArticleTextAlignmentCenter)
        return NSTextAlignmentCenter;
    return _block.alignment == TGArticleTextAlignmentRight ? NSTextAlignmentRight : NSTextAlignmentLeft;
}

- (NSAttributedString *)attributedString:(NSString *)string format:(TGArticleTextFormat *)format
{
    NSDictionary *attributes = [self attributesForFormat:format];
    if (format.formula == nil || string.length == 0 || [string characterAtIndex:0] != [TGArticleFormulaCharacter characterAtIndex:0])
        return [[NSAttributedString alloc] initWithString:string attributes:attributes];
    CGFloat maximumWidth = [UIScreen mainScreen].bounds.size.width - 4.0f * TGArticleSideInset;
    TGArticleFormulaImage *formulaImage = [[TGArticleFormulaImage alloc] initWithSource:format.formula fontSize:[self baseFont].pointSize maximumWidth:maximumWidth display:false color:attributes[NSForegroundColorAttributeName]];
    CGSize size = formulaImage.image.size;
    NSMutableDictionary *formulaAttributes = [[NSMutableDictionary alloc] initWithDictionary:attributes];
    [formulaAttributes removeObjectForKey:TGArticleBackgroundColorAttributeName];
    formulaAttributes[NSFontAttributeName] = [self baseFont];
    NSMutableAttributedString *result = [[NSMutableAttributedString alloc] init];
    for (NSUInteger index = 0; index < string.length; index++)
    {
        id attachment = [[NSClassFromString(@"NSTextAttachment") alloc] init];
        [attachment setValue:formulaImage.image forKey:@"image"];
        [attachment setValue:[NSValue valueWithCGRect:CGRectMake(0.0f, -formulaImage.descent, size.width, size.height)] forKey:@"bounds"];
        if (attachment != nil)
            formulaAttributes[TGArticleAttachmentAttributeName] = attachment;
        [result appendAttributedString:[[NSAttributedString alloc] initWithString:TGArticleFormulaCharacter attributes:formulaAttributes]];
    }
    return result;
}

- (NSUInteger)leadingLength
{
    return iosMajorVersion() < 6 && _textView != nil ? TGArticleLeadingCharacter.length : 0;
}

- (NSString *)enteredText
{
    NSString *text = _textView.text ?: @"";
    if ([self leadingLength] == 0)
        return text;
    NSRange leadingRange = [text rangeOfString:TGArticleLeadingCharacter options:NSLiteralSearch];
    return leadingRange.location == NSNotFound ? text : [text stringByReplacingCharactersInRange:leadingRange withString:@""];
}

- (void)restoreLeadingCharacter
{
    NSString *shownText = _textView.text;
    if ([self leadingLength] == 0 || (shownText.length != 0 && [shownText characterAtIndex:0] == [TGArticleLeadingCharacter characterAtIndex:0]))
        return;
    NSUInteger caret = _textView.selectedRange.location;
    NSString *text = [self enteredText];
    bool wasUpdating = _updatingText;
    _updatingText = true;
    _textView.text = [TGArticleLeadingCharacter stringByAppendingString:text];
    NSUInteger length = _textView.text.length;
    _textView.selectedRange = NSMakeRange(MIN(length, caret == NSNotFound ? length : MAX((NSUInteger)1, caret)), 0);
    _updatingText = wasUpdating;
}

- (void)setTypingFormat:(TGArticleTextFormat *)typingFormat
{
    _typingFormat = typingFormat;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
    if (iosMajorVersion() >= 6 && _textView.markedTextRange == nil)
        _textView.typingAttributes = [self attributesForFormat:typingFormat];
#endif
}

- (void)reloadTextIfNeeded
{
    if (!_textLoaded || _loadedKind != _block.kind || _loadedLevel != _block.level || _loadedHeaderCell != _block.headerCell || _loadedAlignment != _block.alignment || ![[self enteredText] isEqualToString:_block.text])
        [self reloadText];
}

- (void)reloadText
{
    if (_textView == nil)
        return;
    NSRange selectedRange = self.selectedRange;
    _textLoaded = true;
    _loadedKind = _block.kind;
    _loadedLevel = _block.level;
    _loadedHeaderCell = _block.headerCell;
    _loadedAlignment = _block.alignment;
    _updatingText = true;
    _textView.font = [self baseFont];
    _textView.textColor = _presentation.pallete.textColor;
    NSString *text = _block.text;
    if (iosMajorVersion() >= 6)
    {
        NSMutableAttributedString *attributedText = [[NSMutableAttributedString alloc] init];
        NSUInteger index = 0;
        while (index < text.length)
        {
            NSRange range = NSMakeRange(index, 0);
            TGArticleTextFormat *format = [_block formatAtIndex:index effectiveRange:&range];
            [attributedText appendAttributedString:[self attributedString:[text substringWithRange:range] format:format]];
            index = NSMaxRange(range);
        }
        _textView.attributedText = attributedText;
    }
    else
        _textView.text = [TGArticleLeadingCharacter stringByAppendingString:text];
    _textView.textAlignment = [self textAlignment];
    UITextAutocorrectionType autocorrectionType = _block.kind == TGArticleBlockKindCode ? UITextAutocorrectionTypeNo : UITextAutocorrectionTypeDefault;
    if (_textView.autocorrectionType != autocorrectionType)
        _textView.autocorrectionType = autocorrectionType;
    _textView.autocapitalizationType = _block.kind == TGArticleBlockKindCode ? UITextAutocapitalizationTypeNone : UITextAutocapitalizationTypeSentences;
    self.selectedRange = selectedRange;
    _updatingText = false;
    self.typingFormat = [_block formatForTypingAtIndex:self.selectedRange.location];
}

- (NSRange)selectedRange
{
    if (_textView == nil)
        return NSMakeRange(0, 0);
    NSRange range = _textView.selectedRange;
    if (range.location == NSNotFound)
        return NSMakeRange([self enteredText].length, 0);
    NSUInteger leadingLength = [self leadingLength];
    if (range.location >= leadingLength)
        return NSMakeRange(range.location - leadingLength, range.length);
    NSUInteger hiddenLength = leadingLength - range.location;
    return NSMakeRange(0, range.length > hiddenLength ? range.length - hiddenLength : 0);
}

- (void)setSelectedRange:(NSRange)selectedRange
{
    NSUInteger length = [self enteredText].length;
    NSUInteger location = MIN(selectedRange.location, length);
    _textView.selectedRange = NSMakeRange(location + [self leadingLength], MIN(selectedRange.length, length - location));
}

- (bool)isEditing
{
    return [_textView isFirstResponder];
}

- (void)beginEditing
{
    [_textView becomeFirstResponder];
}

- (void)endEditingText
{
    [_textView resignFirstResponder];
}

- (void)updateContentWithNumber:(int32_t)number placeholder:(NSString *)placeholder
{
    TGPresentationPallete *pallete = _presentation.pallete;
    bool showsMarker = _block.kind == TGArticleBlockKindBulletItem || _block.kind == TGArticleBlockKindNumberedItem;
    if (showsMarker && _markerLabel == nil)
    {
        _markerLabel = [[UILabel alloc] init];
        _markerLabel.backgroundColor = [UIColor clearColor];
        _markerLabel.textColor = pallete.secondaryTextColor;
        _markerLabel.font = TGSystemFontOfSize(TGArticleBodyFontSize);
        _markerLabel.textAlignment = NSTextAlignmentRight;
        _markerLabel.adjustsFontSizeToFitWidth = true;
        [self addSubview:_markerLabel];
    }
    _markerLabel.hidden = !showsMarker;
    _markerLabel.text = _block.kind == TGArticleBlockKindNumberedItem ? [NSString stringWithFormat:@"%d.", number] : @"•";

    bool showsCheck = _block.kind == TGArticleBlockKindCheckItem;
    if (showsCheck && _checkButton == nil)
    {
        _checkButton = [UIButton buttonWithType:UIButtonTypeCustom];
        [_checkButton addTarget:self action:@selector(checkPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_checkButton];
    }
    _checkButton.hidden = !showsCheck;
    if (showsCheck)
    {
        [_checkButton setImage:[self checkImage:_block.checked] forState:UIControlStateNormal];
        _checkButton.accessibilityLabel = TGLocalized(@"RichText.Menu.List.Checklist");
        _checkButton.accessibilityTraits = _block.checked ? (UIAccessibilityTraitButton | UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
    }

    [_tableView updateWithTable:_block.table];
    [_mediaView updateWithBlock:_block];

    _placeholderLabel.text = placeholder;
    _placeholderLabel.font = [self baseFont];
    [self updatePlaceholder];

    _decorationView.layer.cornerRadius = _block.kind == TGArticleBlockKindCode ? 6.0f : 0.0f;
    if (_block.kind == TGArticleBlockKindQuote)
        _decorationView.backgroundColor = pallete.accentColor;
    else if (_block.kind == TGArticleBlockKindCode)
        _decorationView.backgroundColor = [pallete.secondaryTextColor colorWithAlphaComponent:0.15f];
    else
        _decorationView.backgroundColor = pallete.separatorColor;
    _decorationView.hidden = _block.kind != TGArticleBlockKindQuote && _block.kind != TGArticleBlockKindCode && _block.kind != TGArticleBlockKindDivider;
}

- (UIImage *)checkImage:(bool)checked
{
    TGPresentationPallete *pallete = _presentation.pallete;
    CGSize size = CGSizeMake(20.0f, 20.0f);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGRect bounds = CGRectMake(1.0f, 1.0f, size.width - 2.0f, size.height - 2.0f);
    CGContextSetLineWidth(context, 1.5f);
    if (checked)
    {
        CGContextSetFillColorWithColor(context, pallete.accentColor.CGColor);
        CGContextFillEllipseInRect(context, bounds);
        CGContextSetStrokeColorWithColor(context, pallete.accentContrastColor.CGColor);
        CGContextMoveToPoint(context, 5.5f, 10.5f);
        CGContextAddLineToPoint(context, 8.7f, 13.7f);
        CGContextAddLineToPoint(context, 14.5f, 7.0f);
        CGContextStrokePath(context);
    }
    else
    {
        CGContextSetStrokeColorWithColor(context, pallete.secondaryTextColor.CGColor);
        CGContextStrokeEllipseInRect(context, bounds);
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (void)checkPressed
{
    [self.delegate articleBlockViewToggledCheck:self];
}

- (void)updatePlaceholder
{
    _placeholderLabel.hidden = _placeholderLabel.text.length == 0 || [self enteredText].length != 0;
}

- (CGFloat)layoutForWidth:(CGFloat)width
{
    if (_tableView != nil)
    {
        CGFloat tableHeight = [_tableView layoutForWidth:width];
        _tableView.frame = CGRectMake(0.0f, 0.0f, width, tableHeight);
        return tableHeight + TGArticleTextInset;
    }
    if (_formulaButton != nil)
        return [self layoutFormulaForWidth:width];
    if (_textView == nil)
    {
        CGFloat lineHeight = TGScreenPixel;
        _decorationView.frame = CGRectMake(TGArticleSideInset + TGArticleTextLinePadding, CGFloor(TGArticleDividerHeight / 2.0f), MAX(0.0f, width - 2.0f * (TGArticleSideInset + TGArticleTextLinePadding)), lineHeight);
        return TGArticleDividerHeight;
    }

    bool isCell = _block.kind == TGArticleBlockKindTableCell;
    CGFloat sideInset = isCell ? TGArticleCellInset : TGArticleSideInset;
    CGFloat left = sideInset;
    if ([_block isListItem])
        left += TGArticleMarkerWidth;
    else if ([_block isMultiline] && !isCell)
        left += TGArticleQuoteInset;
    CGFloat textWidth = MAX(1.0f, width - left - sideInset);
    CGFloat top = 0.0f;
    if (_mediaView != nil)
    {
        CGFloat mediaWidth = width - 2.0f * (TGArticleSideInset + TGArticleTextLinePadding);
        CGFloat mediaHeight = [_mediaView layoutForWidth:mediaWidth];
        _mediaView.frame = CGRectMake(TGArticleSideInset + TGArticleTextLinePadding, TGArticleMediaVerticalInset, mediaWidth, mediaHeight);
        top = TGArticleMediaVerticalInset + mediaHeight;
    }
    CGFloat lineHeight = CGCeil(OGPlatformFontLineHeight([self baseFont]));
    CGFloat height = 0.0f;
    if (iosMajorVersion() >= 7)
        height = [_textView sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].height;
    else
    {
        CGRect frame = _textView.frame;
        if (ABS(frame.size.width - textWidth) > FLT_EPSILON)
            _textView.frame = CGRectMake(left, top, textWidth, MAX(1.0f, frame.size.height));
        height = _textView.contentSize.height;
    }
    height = MAX(CGCeil(height), lineHeight + 2.0f * TGArticleTextInset);
    _textView.frame = CGRectMake(left, top, textWidth, height);
    if (!CGPointEqualToPoint(_textView.contentOffset, CGPointZero))
        _textView.contentOffset = CGPointZero;

    _placeholderLabel.frame = CGRectMake(left + (iosMajorVersion() >= 7 ? TGArticleTextLinePadding : TGArticleTextInset), top + TGArticleTextInset, MAX(0.0f, textWidth - 2.0f * TGArticleTextInset), lineHeight);
    _markerLabel.frame = CGRectMake(TGArticleSideInset, TGArticleTextInset, TGArticleMarkerWidth - 3.0f, lineHeight);
    _checkButton.frame = CGRectMake(TGArticleSideInset - 4.0f, 0.0f, TGArticleMarkerWidth + 4.0f, lineHeight + 2.0f * TGArticleTextInset);
    if (_block.kind == TGArticleBlockKindQuote)
        _decorationView.frame = CGRectMake(TGArticleSideInset + TGArticleTextLinePadding, 5.0f, 3.0f, height - 10.0f);
    else if (_block.kind == TGArticleBlockKindCode)
        _decorationView.frame = CGRectMake(TGArticleSideInset, 2.0f, width - 2.0f * TGArticleSideInset, height - 4.0f);
    return top + height;
}

- (CGFloat)layoutFormulaForWidth:(CGFloat)width
{
    CGFloat maximumWidth = width - 2.0f * (TGArticleSideInset + TGArticleTextLinePadding);
    if (![_shownFormula isEqualToString:_block.formula] || ABS(_shownFormulaWidth - maximumWidth) > FLT_EPSILON)
    {
        _shownFormula = [_block.formula copy];
        _shownFormulaWidth = maximumWidth;
        TGArticleFormulaImage *formulaImage = [[TGArticleFormulaImage alloc] initWithSource:_block.formula fontSize:TGArticleFormulaFontSize maximumWidth:maximumWidth display:true color:_presentation.pallete.textColor];
        [_formulaButton setImage:formulaImage.image forState:UIControlStateNormal];
        _formulaButton.accessibilityLabel = _block.formula;
    }
    CGFloat height = [_formulaButton imageForState:UIControlStateNormal].size.height + 2.0f * TGArticleFormulaVerticalInset;
    _formulaButton.frame = CGRectMake(TGArticleSideInset, 0.0f, MAX(1.0f, width - 2.0f * TGArticleSideInset), height);
    return height;
}

- (CGRect)caretRect
{
    if (_textView == nil)
        return self.bounds;
    if (iosMajorVersion() >= 5)
    {
        UITextRange *range = _textView.selectedTextRange;
        if (range != nil)
        {
            CGRect rect = [_textView caretRectForPosition:range.end];
            if (!CGRectIsNull(rect) && !CGRectIsInfinite(rect))
                return [self convertRect:rect fromView:_textView];
        }
    }
    CGFloat lineHeight = OGPlatformFontLineHeight([self baseFont]);
    return CGRectMake(0.0f, MAX(0.0f, CGRectGetMaxY(_textView.frame) - lineHeight - TGArticleTextInset), 1.0f, lineHeight);
}

- (void)synchronizeBlockText
{
    NSString *oldText = _block.text;
    NSString *newText = [self enteredText];
    if ([oldText isEqualToString:newText])
        return;

    NSUInteger caret = MIN(NSMaxRange(self.selectedRange), newText.length);
    NSUInteger commonLength = MIN(oldText.length, newText.length);
    NSUInteger suffix = 0;
    NSUInteger maximumSuffix = MIN(commonLength, newText.length - caret);
    while (suffix < maximumSuffix && [oldText characterAtIndex:oldText.length - suffix - 1] == [newText characterAtIndex:newText.length - suffix - 1])
        suffix++;
    NSUInteger prefix = 0;
    NSUInteger maximumPrefix = commonLength - suffix;
    while (prefix < maximumPrefix && [oldText characterAtIndex:prefix] == [newText characterAtIndex:prefix])
        prefix++;

    [self.delegate articleBlockViewWillChangeText:self];
    NSRange replacedRange = NSMakeRange(prefix, oldText.length - prefix - suffix);
    TGArticleTextFormat *format = replacedRange.length != 0 ? [_block formatAtIndex:prefix effectiveRange:NULL] : _typingFormat;
    [_block replaceCharactersInRange:replacedRange withString:[newText substringWithRange:NSMakeRange(prefix, newText.length - prefix - suffix)] format:format];
}

- (BOOL)textView:(UITextView *)textView shouldChangeTextInRange:(NSRange)range replacementText:(NSString *)text
{
    NSUInteger leadingLength = [self leadingLength];
    if (leadingLength != 0 && text.length == 0 && range.location < leadingLength && range.length <= leadingLength)
    {
        [self.delegate articleBlockViewDeletedBackwardAtStart:self];
        return false;
    }
    if (![text isEqualToString:@"\n"] || (iosMajorVersion() >= 5 && textView.markedTextRange != nil))
        return true;
    NSUInteger hiddenLength = range.location < leadingLength ? leadingLength - range.location : 0;
    NSRange enteredRange = NSMakeRange(range.location + hiddenLength - leadingLength, range.length > hiddenLength ? range.length - hiddenLength : 0);
    return [self.delegate articleBlockViewShouldInsertNewline:self range:enteredRange];
}

- (void)textViewDidChange:(UITextView *)__unused textView
{
    if (_updatingText)
        return;
    [self synchronizeBlockText];
    [self restoreLeadingCharacter];
    [self updatePlaceholder];
    self.typingFormat = [_block formatForTypingAtIndex:self.selectedRange.location];
    [self.delegate articleBlockViewDidChangeText:self];
}

- (void)textViewDidChangeSelection:(UITextView *)textView
{
    if (!_updatingText && textView.selectedRange.location < [self leadingLength] && textView.text.length >= [self leadingLength])
    {
        self.selectedRange = self.selectedRange;
        return;
    }
    if (_updatingText || ![[self enteredText] isEqualToString:_block.text])
        return;
    self.typingFormat = [_block formatForTypingAtIndex:self.selectedRange.location];
    [self.delegate articleBlockViewDidChangeSelection:self];
}

- (void)textViewDidBeginEditing:(UITextView *)__unused textView
{
    [self.delegate articleBlockViewDidChangeSelection:self];
}

@end
