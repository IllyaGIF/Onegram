#import "TGWalletImportController.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGTextField.h"
#import "../OnegramPlatform/OGPlatformText.h"
#import "../OnegramPlatform/OGPlatformUIKit.h"

#import "TGCollectionItemView.h"
#import "TGCustomAlertView.h"
#import "TGPresentation.h"
#import "TGWalletAuthorizedOperation.h"
#import "TGWalletBackup.h"
#import "TGWalletModels.h"

static const CGFloat TGWalletImportSideInset = 30.0f;
static const CGFloat TGWalletImportMaxContentWidth = 430.0f;
static const CGFloat TGWalletImportTopInset = 33.0f;
static const CGFloat TGWalletImportTitleSpacing = 11.0f;
static const CGFloat TGWalletImportHeaderBottomInset = 24.0f;
static const CGFloat TGWalletImportSegmentHeight = 29.0f;
static const CGFloat TGWalletImportSegmentBottomInset = 16.0f;
static const CGFloat TGWalletImportSegmentMinWidth = 200.0f;
static const CGFloat TGWalletImportWordHeight = 44.0f;
static const CGFloat TGWalletImportButtonHeight = 52.0f;
static const CGFloat TGWalletImportButtonTopInset = 24.0f;
static const CGFloat TGWalletImportButtonBottomInset = 24.0f;
static const CGFloat TGWalletImportSuggestionsHeight = 44.0f;
static const NSUInteger TGWalletImportSuggestionLimit = 3;
static const NSUInteger TGWalletImportVerificationCount = 3;

static UIFont *TGWalletImportTitleFont(void)
{
    return TGBoldSystemFontOfSize(28.0f);
}

static UIFont *TGWalletImportTextFont(void)
{
    return TGSystemFontOfSize(16.0f);
}

static UIFont *TGWalletImportTextBoldFont(void)
{
    return TGBoldSystemFontOfSize(16.0f);
}

static CGFloat TGWalletImportContentWidth(CGFloat width, UIEdgeInsets safeAreaInset)
{
    CGFloat sideInset = TGWalletImportSideInset + MAX(safeAreaInset.left, safeAreaInset.right);
    return MAX(1.0f, MIN(TGWalletImportMaxContentWidth, width - sideInset * 2.0f));
}

static CGFloat TGWalletImportTextHeight(NSString *text, UIFont *font, CGFloat width)
{
    if (text.length == 0)
        return 0.0f;
    return CGCeil(OGPlatformTextSize(text, font, CGSizeMake(width, CGFLOAT_MAX), NSLineBreakByWordWrapping).height);
}

static NSString *TGWalletImportPlainText(NSString *text, NSArray **boldRanges)
{
    NSMutableString *cleanText = [[NSMutableString alloc] initWithString:text ?: @""];
    NSMutableArray *ranges = [[NSMutableArray alloc] init];
    while (true)
    {
        NSRange startRange = [cleanText rangeOfString:@"**"];
        if (startRange.location == NSNotFound)
            break;
        [cleanText deleteCharactersInRange:startRange];
        NSRange endRange = [cleanText rangeOfString:@"**"];
        if (endRange.location == NSNotFound)
            break;
        [cleanText deleteCharactersInRange:endRange];
        [ranges addObject:[NSValue valueWithRange:NSMakeRange(startRange.location, endRange.location - startRange.location)]];
    }
    if (boldRanges != NULL)
        *boldRanges = ranges;
    return cleanText;
}

static NSString *TGWalletImportNormalizedWord(NSString *word)
{
    return [[word ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
}

static bool TGWalletImportIsDigit(unichar c)
{
    return c >= '0' && c <= '9';
}

static NSString *TGWalletImportStripFormatting(NSString *token)
{
    NSCharacterSet *leading = [NSCharacterSet characterSetWithCharactersInString:@"\u2022-\u2013\u2014*\"'\u201c\u201d\u2018\u2019\u00ab\u00bb"];
    NSCharacterSet *quotes = [NSCharacterSet characterSetWithCharactersInString:@"\"'\u201c\u201d\u2018\u2019\u00ab\u00bb"];
    NSUInteger start = 0;
    while (start < token.length && [leading characterIsMember:[token characterAtIndex:start]])
        start++;
    return [[token substringFromIndex:start] stringByTrimmingCharactersInSet:quotes];
}

static NSArray *TGWalletImportParsePastedWords(NSString *text)
{
    NSMutableCharacterSet *separators = [[NSCharacterSet whitespaceAndNewlineCharacterSet] mutableCopy];
    [separators addCharactersInString:@",;"];
    NSMutableArray *words = [[NSMutableArray alloc] init];
    NSMutableArray *numbers = [[NSMutableArray alloc] init];
    NSInteger pendingNumber = -1;
    bool hasExtraNumbers = false;
    for (NSString *sourceToken in [text componentsSeparatedByCharactersInSet:separators])
    {
        NSString *token = TGWalletImportStripFormatting(sourceToken);
        if (token.length == 0)
            continue;

        NSUInteger offset = 0;
        unichar closingBracket = 0;
        if ([token characterAtIndex:0] == '(')
        {
            closingBracket = ')';
            offset = 1;
        }
        else if ([token characterAtIndex:0] == '[')
        {
            closingBracket = ']';
            offset = 1;
        }
        NSUInteger digitsEnd = offset;
        while (digitsEnd < token.length && TGWalletImportIsDigit([token characterAtIndex:digitsEnd]))
            digitsEnd++;
        if (digitsEnd > offset)
        {
            NSString *suffix = [token substringFromIndex:digitsEnd];
            NSString *wordAfterNumber = nil;
            if (closingBracket != 0)
            {
                if (suffix.length != 0 && [suffix characterAtIndex:0] == closingBracket)
                    wordAfterNumber = [suffix substringFromIndex:1];
            }
            else if (suffix.length == 0)
                wordAfterNumber = suffix;
            else
            {
                unichar c = [suffix characterAtIndex:0];
                if (c == '.' || c == ')' || c == ':')
                    wordAfterNumber = [suffix substringFromIndex:1];
            }
            if (wordAfterNumber != nil)
            {
                if (pendingNumber >= 0)
                    hasExtraNumbers = true;
                NSString *digits = [token substringWithRange:NSMakeRange(offset, digitsEnd - offset)];
                pendingNumber = digits.length <= 4 ? [digits integerValue] : 0;
                token = TGWalletImportStripFormatting(wordAfterNumber);
            }
        }

        if (token.length != 0)
        {
            [words addObject:[token lowercaseString]];
            [numbers addObject:@(pendingNumber)];
            pendingNumber = -1;
        }
    }

    if ((words.count == 12 || words.count == 24) && !hasExtraNumbers && pendingNumber < 0)
    {
        NSMutableIndexSet *seen = [[NSMutableIndexSet alloc] init];
        for (NSNumber *number in numbers)
        {
            NSInteger value = [number integerValue];
            if (value >= 1 && value <= (NSInteger)words.count)
                [seen addIndex:(NSUInteger)value];
        }
        if (seen.count == words.count)
        {
            NSMutableArray *sorted = [[NSMutableArray alloc] initWithArray:words];
            for (NSUInteger index = 0; index < words.count; index++)
                [sorted replaceObjectAtIndex:(NSUInteger)[[numbers objectAtIndex:index] integerValue] - 1 withObject:[words objectAtIndex:index]];
            return sorted;
        }
    }
    return words;
}

static void TGWalletImportShakeView(UIView *view)
{
    if (view == nil)
        return;
    CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:@"position.x"];
    CGFloat x = view.layer.position.x;
    animation.values = @[@(x), @(x - 8.0f), @(x + 8.0f), @(x - 5.0f), @(x + 5.0f), @(x - 2.0f), @(x)];
    animation.duration = 0.3;
    [view.layer addAnimation:animation forKey:@"shake"];
}

@interface TGWalletImportSuggestionsView : UIView
{
    NSMutableArray *_buttons;
    NSMutableArray *_separators;
    UIView *_topSeparator;
    UILabel *_invalidLabel;
    NSArray *_words;
}

@property (nonatomic, copy) void (^wordSelected)(NSString *word);

- (void)setPresentation:(TGPresentation *)presentation;
- (void)setWords:(NSArray *)words invalidText:(NSString *)invalidText;

@end

@implementation TGWalletImportSuggestionsView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        _buttons = [[NSMutableArray alloc] init];
        _separators = [[NSMutableArray alloc] init];
        _topSeparator = [[UIView alloc] init];
        [self addSubview:_topSeparator];
        _invalidLabel = [[UILabel alloc] init];
        _invalidLabel.backgroundColor = [UIColor clearColor];
        _invalidLabel.font = TGSystemFontOfSize(16.0f);
        _invalidLabel.textAlignment = NSTextAlignmentCenter;
        _invalidLabel.hidden = true;
        [self addSubview:_invalidLabel];
        for (NSUInteger index = 0; index < TGWalletImportSuggestionLimit; index++)
        {
            TGModernButton *button = [[TGModernButton alloc] init];
            button.titleLabel.font = TGSystemFontOfSize(17.0f);
            button.hidden = true;
            [button addTarget:self action:@selector(buttonPressed:) forControlEvents:UIControlEventTouchUpInside];
            [self addSubview:button];
            [_buttons addObject:button];
            if (index != 0)
            {
                UIView *separator = [[UIView alloc] init];
                separator.hidden = true;
                [self addSubview:separator];
                [_separators addObject:separator];
            }
        }
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    self.backgroundColor = presentation.pallete.collectionMenuCellBackgroundColor;
    _topSeparator.backgroundColor = presentation.pallete.collectionMenuSeparatorColor;
    for (UIView *separator in _separators)
        separator.backgroundColor = presentation.pallete.collectionMenuSeparatorColor;
    for (TGModernButton *button in _buttons)
        [button setTitleColor:presentation.pallete.collectionMenuTextColor];
    _invalidLabel.textColor = presentation.pallete.collectionMenuDestructiveColor;
}

- (void)setWords:(NSArray *)words invalidText:(NSString *)invalidText
{
    _words = words;
    _invalidLabel.text = invalidText;
    _invalidLabel.hidden = invalidText.length == 0;
    for (NSUInteger index = 0; index < _buttons.count; index++)
    {
        TGModernButton *button = [_buttons objectAtIndex:index];
        bool visible = invalidText.length == 0 && index < words.count;
        button.hidden = !visible;
        [button setTitle:visible ? [words objectAtIndex:index] : nil forState:UIControlStateNormal];
        if (index != 0)
            ((UIView *)[_separators objectAtIndex:index - 1]).hidden = !visible;
    }
    [self setNeedsLayout];
}

- (void)buttonPressed:(TGModernButton *)button
{
    NSUInteger index = [_buttons indexOfObject:button];
    if (index != NSNotFound && index < _words.count && _wordSelected != nil)
        _wordSelected([_words objectAtIndex:index]);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat pixel = TGScreenPixel;
    _topSeparator.frame = CGRectMake(0.0f, 0.0f, bounds.size.width, pixel);
    _invalidLabel.frame = CGRectMake(0.0f, 0.0f, bounds.size.width, bounds.size.height);
    NSUInteger count = MIN(_words.count, _buttons.count);
    if (count == 0)
        return;
    CGFloat buttonWidth = CGFloor(bounds.size.width / count);
    for (NSUInteger index = 0; index < count; index++)
    {
        CGFloat x = buttonWidth * index;
        CGFloat width = index + 1 == count ? bounds.size.width - x : buttonWidth;
        ((UIView *)[_buttons objectAtIndex:index]).frame = CGRectMake(x, 0.0f, width, bounds.size.height);
        if (index != 0)
            ((UIView *)[_separators objectAtIndex:index - 1]).frame = CGRectMake(x, 8.0f, pixel, bounds.size.height - 16.0f);
    }
}

@end

@interface TGWalletImportHeaderItemView : TGCollectionItemView
{
    UILabel *_titleLabel;
    UILabel *_textLabel;
    NSString *_text;
}

- (void)setTitle:(NSString *)title text:(NSString *)text;

@end

@implementation TGWalletImportHeaderItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.highlightDisabled = true;
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGWalletImportTitleFont();
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.numberOfLines = 0;
        [self addSubview:_titleLabel];
        _textLabel = [[UILabel alloc] init];
        _textLabel.backgroundColor = [UIColor clearColor];
        _textLabel.font = TGWalletImportTextFont();
        _textLabel.textAlignment = NSTextAlignmentCenter;
        _textLabel.numberOfLines = 0;
        [self addSubview:_textLabel];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    _titleLabel.textColor = presentation.pallete.collectionMenuTextColor;
    _textLabel.textColor = presentation.pallete.collectionMenuTextColor;
    [self updateText];
}

- (void)setTitle:(NSString *)title text:(NSString *)text
{
    _titleLabel.text = title;
    _text = text;
    [self updateText];
    [self setNeedsLayout];
}

- (void)updateText
{
    NSArray *boldRanges = nil;
    NSString *cleanText = TGWalletImportPlainText(_text, &boldRanges);
    if (boldRanges.count != 0 && [_textLabel respondsToSelector:@selector(setAttributedText:)])
    {
        NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
        style.lineBreakMode = NSLineBreakByWordWrapping;
        style.alignment = NSTextAlignmentCenter;
        NSMutableDictionary *attributes = [[NSMutableDictionary alloc] initWithObjectsAndKeys:style, NSParagraphStyleAttributeName, nil];
        attributes[NSFontAttributeName] = TGWalletImportTextFont();
        if (_textLabel.textColor != nil)
            attributes[NSForegroundColorAttributeName] = _textLabel.textColor;
        NSMutableAttributedString *attributedText = [[NSMutableAttributedString alloc] initWithString:cleanText];
        [attributedText setAttributes:attributes range:NSMakeRange(0, cleanText.length)];
        NSDictionary *boldAttributes = @{NSFontAttributeName: TGWalletImportTextBoldFont()};
        for (NSValue *range in boldRanges)
            [attributedText addAttributes:boldAttributes range:[range rangeValue]];
        _textLabel.attributedText = attributedText;
    }
    else
        _textLabel.text = cleanText;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat contentWidth = TGWalletImportContentWidth(bounds.size.width, self.safeAreaInset);
    CGFloat centerX = self.safeAreaInset.left + (bounds.size.width - self.safeAreaInset.left - self.safeAreaInset.right) / 2.0f;
    CGFloat contentX = CGFloor(centerX - contentWidth / 2.0f);
    CGFloat y = TGWalletImportTopInset;
    CGFloat titleHeight = TGWalletImportTextHeight(_titleLabel.text, TGWalletImportTitleFont(), contentWidth);
    _titleLabel.frame = CGRectMake(contentX, y, contentWidth, titleHeight);
    y += titleHeight + TGWalletImportTitleSpacing;
    CGFloat textHeight = TGWalletImportTextHeight(TGWalletImportPlainText(_text, NULL), TGWalletImportTextBoldFont(), contentWidth);
    _textLabel.frame = CGRectMake(contentX, y, contentWidth, textHeight);
}

@end

@interface TGWalletImportHeaderItem : TGCollectionItem

@property (nonatomic, strong) NSString *title;
@property (nonatomic, strong) NSString *text;

@end

@implementation TGWalletImportHeaderItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.transparent = true;
        self.highlightable = false;
        self.selectable = false;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGWalletImportHeaderItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return [self itemSizeForContainerSize:containerSize safeAreaInset:UIEdgeInsetsZero];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    CGFloat contentWidth = TGWalletImportContentWidth(containerSize.width, safeAreaInset);
    CGFloat height = TGWalletImportTopInset;
    height += TGWalletImportTextHeight(_title, TGWalletImportTitleFont(), contentWidth) + TGWalletImportTitleSpacing;
    height += TGWalletImportTextHeight(TGWalletImportPlainText(_text, NULL), TGWalletImportTextBoldFont(), contentWidth);
    height += TGWalletImportHeaderBottomInset;
    return CGSizeMake(containerSize.width, CGCeil(height));
}

- (void)bindView:(TGWalletImportHeaderItemView *)view
{
    [super bindView:view];
    [view setTitle:_title text:_text];
}

@end

@interface TGWalletImportSegmentItemView : TGCollectionItemView
{
    UISegmentedControl *_segmentedControl;
    TGPresentation *_appliedPresentation;
}

@property (nonatomic, copy) void (^selectionChanged)(NSInteger index);

- (void)setTitles:(NSArray *)titles selectedIndex:(NSInteger)selectedIndex;

@end

@implementation TGWalletImportSegmentItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
        self.highlightDisabled = true;
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    [self applyPresentation];
}

- (void)applyPresentation
{
    TGPresentation *presentation = self.presentation;
    if (_segmentedControl == nil || presentation == nil || _appliedPresentation == presentation)
        return;
    _appliedPresentation = presentation;
    OGPlatformSetSegmentedControlBackgroundImage(_segmentedControl, presentation.images.segmentedControlBackgroundImage, UIControlStateNormal, UIBarMetricsDefault);
    OGPlatformSetSegmentedControlBackgroundImage(_segmentedControl, presentation.images.segmentedControlSelectedImage, UIControlStateSelected, UIBarMetricsDefault);
    OGPlatformSetSegmentedControlBackgroundImage(_segmentedControl, presentation.images.segmentedControlSelectedImage, UIControlStateSelected | UIControlStateHighlighted, UIBarMetricsDefault);
    OGPlatformSetSegmentedControlBackgroundImage(_segmentedControl, presentation.images.segmentedControlHighlightedImage, UIControlStateHighlighted, UIBarMetricsDefault);
    OGPlatformSetSegmentedControlDividerImage(_segmentedControl, presentation.images.segmentedControlDividerImage, UIControlStateNormal, UIControlStateNormal, UIBarMetricsDefault);
    OGPlatformSetSegmentedControlTitleTextAttributes(_segmentedControl, OGPlatformSegmentedControlTitleTextAttributes(presentation.pallete.navigationButtonColor, [UIColor clearColor], TGSystemFontOfSize(13)), UIControlStateNormal);
    OGPlatformSetSegmentedControlTitleTextAttributes(_segmentedControl, OGPlatformSegmentedControlTitleTextAttributes(presentation.pallete.accentContrastColor, [UIColor clearColor], TGSystemFontOfSize(13)), UIControlStateSelected);
}

- (void)setTitles:(NSArray *)titles selectedIndex:(NSInteger)selectedIndex
{
    if (_segmentedControl == nil)
    {
        _segmentedControl = [[UISegmentedControl alloc] initWithItems:titles];
        [_segmentedControl addTarget:self action:@selector(segmentedControlChanged) forControlEvents:UIControlEventValueChanged];
        [self addSubview:_segmentedControl];
        [self applyPresentation];
    }
    else
    {
        for (NSUInteger index = 0; index < titles.count && index < (NSUInteger)_segmentedControl.numberOfSegments; index++)
            [_segmentedControl setTitle:[titles objectAtIndex:index] forSegmentAtIndex:index];
    }
    _segmentedControl.selectedSegmentIndex = selectedIndex;
    [self setNeedsLayout];
}

- (void)segmentedControlChanged
{
    if (_selectionChanged != nil)
        _selectionChanged(_segmentedControl.selectedSegmentIndex);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    [_segmentedControl sizeToFit];
    CGFloat contentWidth = TGWalletImportContentWidth(bounds.size.width, self.safeAreaInset);
    CGFloat width = MIN(contentWidth, MAX(TGWalletImportSegmentMinWidth, _segmentedControl.frame.size.width));
    CGFloat centerX = self.safeAreaInset.left + (bounds.size.width - self.safeAreaInset.left - self.safeAreaInset.right) / 2.0f;
    _segmentedControl.frame = CGRectMake(CGFloor(centerX - width / 2.0f), 0.0f, width, TGWalletImportSegmentHeight);
}

@end

@interface TGWalletImportSegmentItem : TGCollectionItem

@property (nonatomic, strong) NSArray *titles;
@property (nonatomic) NSInteger selectedIndex;
@property (nonatomic, copy) void (^selectionChanged)(NSInteger index);

@end

@implementation TGWalletImportSegmentItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.transparent = true;
        self.highlightable = false;
        self.selectable = false;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGWalletImportSegmentItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, TGWalletImportSegmentHeight + TGWalletImportSegmentBottomInset);
}

- (void)bindView:(TGWalletImportSegmentItemView *)view
{
    [super bindView:view];
    [view setTitles:_titles selectedIndex:_selectedIndex];
    __weak TGWalletImportSegmentItem *weakSelf = self;
    view.selectionChanged = ^(NSInteger index)
    {
        __strong TGWalletImportSegmentItem *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_selectedIndex = index;
        if (strongSelf->_selectionChanged != nil)
            strongSelf->_selectionChanged(index);
    };
}

- (void)unbindView
{
    ((TGWalletImportSegmentItemView *)self.boundView).selectionChanged = nil;
    [super unbindView];
}

- (void)setSelectedIndex:(NSInteger)selectedIndex
{
    _selectedIndex = selectedIndex;
    [(TGWalletImportSegmentItemView *)self.boundView setTitles:_titles selectedIndex:_selectedIndex];
}

@end

@interface TGWalletImportWordItemView : TGCollectionItemView <UITextFieldDelegate>
{
    UILabel *_numberLabel;
    TGTextField *_textField;
    bool _invalid;
}

@property (nonatomic, copy) void (^textChanged)(NSString *text);
@property (nonatomic, copy) void (^editingChanged)(bool editing);
@property (nonatomic, copy) bool (^shouldBeginEditing)(void);
@property (nonatomic, copy) void (^returnPressed)(void);
@property (nonatomic, copy) void (^spacePressed)(void);
@property (nonatomic, copy) bool (^pasteWords)(NSArray *words);

- (void)setNumber:(NSUInteger)number;
- (void)setWord:(NSString *)word;
- (void)setInvalid:(bool)invalid;
- (void)setReturnKeyType:(UIReturnKeyType)returnKeyType;
- (void)setAccessoryView:(UIView *)accessoryView;
- (bool)focus;
- (void)selectAll;
- (void)resignFocus;
- (bool)isEditingWord;

@end

@implementation TGWalletImportWordItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _numberLabel = [[UILabel alloc] init];
        _numberLabel.backgroundColor = [UIColor clearColor];
        _numberLabel.font = TGSystemFontOfSize(17.0f);
        _numberLabel.textAlignment = NSTextAlignmentRight;
        [self.contentView addSubview:_numberLabel];

        _textField = [[TGTextField alloc] init];
        _textField.delegate = self;
        _textField.font = TGSystemFontOfSize(17.0f);
        _textField.placeholderFont = _textField.font;
        _textField.autocorrectionType = UITextAutocorrectionTypeNo;
        _textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
        OGPlatformDisableSpellChecking(_textField);
        _textField.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
        [_textField addTarget:self action:@selector(textFieldTextChanged) forControlEvents:UIControlEventEditingChanged];
        [self.contentView addSubview:_textField];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    _numberLabel.textColor = presentation.pallete.collectionMenuVariantColor;
    _textField.placeholderColor = presentation.pallete.collectionMenuPlaceholderColor;
    _textField.keyboardAppearance = presentation.pallete.isDark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
    [self updateTextColor];
}

- (void)updateTextColor
{
    _textField.textColor = _invalid ? self.presentation.pallete.collectionMenuDestructiveColor : self.presentation.pallete.collectionMenuTextColor;
}

- (void)setNumber:(NSUInteger)number
{
    _numberLabel.text = [[NSString alloc] initWithFormat:@"%d:", (int)number];
    [self setNeedsLayout];
}

- (void)setWord:(NSString *)word
{
    if (!TGStringCompare(_textField.text, word))
        _textField.text = word;
}

- (void)setInvalid:(bool)invalid
{
    _invalid = invalid;
    [self updateTextColor];
}

- (void)setReturnKeyType:(UIReturnKeyType)returnKeyType
{
    _textField.returnKeyType = returnKeyType;
}

- (void)setAccessoryView:(UIView *)accessoryView
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 32000
    if (![_textField respondsToSelector:@selector(setInputAccessoryView:)])
        return;
    if (_textField.inputAccessoryView == accessoryView)
        return;
#endif
    OGPlatformSetTextFieldInputAccessoryView(_textField, accessoryView);
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 32000
    if ([_textField isFirstResponder] && [_textField respondsToSelector:@selector(reloadInputViews)])
        [_textField reloadInputViews];
#endif
}

- (bool)focus
{
    return [_textField becomeFirstResponder];
}

- (void)selectAll
{
    if ([_textField isFirstResponder] && _textField.text.length != 0)
        [_textField selectAll:nil];
}

- (void)resignFocus
{
    if ([_textField isFirstResponder])
        [_textField resignFirstResponder];
}

- (bool)isEditingWord
{
    return [_textField isFirstResponder];
}

- (void)textFieldTextChanged
{
    NSString *text = _textField.text ?: @"";
    NSString *normalized = TGWalletImportNormalizedWord(text);
    if (![text isEqualToString:normalized])
        _textField.text = normalized;
    if (_textChanged != nil)
        _textChanged(normalized);
}

- (BOOL)textFieldShouldBeginEditing:(UITextField *)__unused textField
{
    if (_shouldBeginEditing != nil)
        return _shouldBeginEditing();
    return true;
}

- (void)textFieldDidBeginEditing:(UITextField *)__unused textField
{
    if (_editingChanged != nil)
        _editingChanged(true);
}

- (void)textFieldDidEndEditing:(UITextField *)__unused textField
{
    if (_editingChanged != nil)
        _editingChanged(false);
}

- (BOOL)textFieldShouldReturn:(UITextField *)__unused textField
{
    if (_returnPressed != nil)
        _returnPressed();
    return false;
}

- (BOOL)textField:(UITextField *)__unused textField shouldChangeCharactersInRange:(NSRange)__unused range replacementString:(NSString *)string
{
    if ([string isEqualToString:@" "])
    {
        if (_spacePressed != nil)
            _spacePressed();
        return false;
    }
    bool containsWhitespace = [string rangeOfCharacterFromSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].location != NSNotFound;
    if (string.length <= 1 && !containsWhitespace)
        return true;
    NSArray *words = TGWalletImportParsePastedWords(string);
    if (words.count == 0)
        return false;
    if (containsWhitespace || words.count > 1 || ![[words objectAtIndex:0] isEqualToString:[string lowercaseString]])
        return !(_pasteWords != nil && _pasteWords(words));
    return true;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.contentView.frame.size;
    CGFloat inset = 14.0f + self.safeAreaInset.left;
    CGFloat numberWidth = CGCeil(OGPlatformTextSize(@"24:", _numberLabel.font, CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX), NSLineBreakByClipping).width);
    _numberLabel.frame = CGRectMake(inset, 0.0f, numberWidth, size.height);
    CGFloat textX = inset + numberWidth + 10.0f;
    _textField.frame = CGRectMake(textX, 0.0f, MAX(0.0f, size.width - textX - 14.0f - self.safeAreaInset.right), size.height);
}

@end

@interface TGWalletImportWordItem : TGCollectionItem

@property (nonatomic) NSUInteger index;
@property (nonatomic) NSUInteger number;
@property (nonatomic, strong) NSString *word;
@property (nonatomic) bool invalid;
@property (nonatomic) UIReturnKeyType returnKeyType;
@property (nonatomic, strong) UIView *accessoryView;
@property (nonatomic, copy) void (^textChanged)(TGWalletImportWordItem *item, NSString *text);
@property (nonatomic, copy) void (^editingChanged)(TGWalletImportWordItem *item, bool editing);
@property (nonatomic, copy) bool (^shouldBeginEditing)(TGWalletImportWordItem *item);
@property (nonatomic, copy) void (^returnPressed)(TGWalletImportWordItem *item);
@property (nonatomic, copy) bool (^pasteWords)(TGWalletImportWordItem *item, NSArray *words);

- (bool)focus;
- (void)selectAll;
- (void)resignFocus;
- (bool)isEditingWord;
- (void)shake;

@end

@implementation TGWalletImportWordItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.selectable = false;
        self.highlightable = false;
        _word = @"";
        _returnKeyType = UIReturnKeyNext;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGWalletImportWordItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, TGWalletImportWordHeight);
}

- (TGWalletImportWordItemView *)wordView
{
    return (TGWalletImportWordItemView *)self.boundView;
}

- (void)bindView:(TGWalletImportWordItemView *)view
{
    [super bindView:view];
    [view setNumber:_number];
    [view setWord:_word];
    [view setInvalid:_invalid];
    [view setReturnKeyType:_returnKeyType];
    [view setAccessoryView:_accessoryView];

    __weak TGWalletImportWordItem *weakSelf = self;
    view.textChanged = ^(NSString *text)
    {
        __strong TGWalletImportWordItem *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_word = text;
        if (strongSelf->_textChanged != nil)
            strongSelf->_textChanged(strongSelf, text);
    };
    view.editingChanged = ^(bool editing)
    {
        __strong TGWalletImportWordItem *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_editingChanged != nil)
            strongSelf->_editingChanged(strongSelf, editing);
    };
    view.shouldBeginEditing = ^bool
    {
        __strong TGWalletImportWordItem *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_shouldBeginEditing != nil)
            return strongSelf->_shouldBeginEditing(strongSelf);
        return true;
    };
    view.returnPressed = ^
    {
        __strong TGWalletImportWordItem *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_returnPressed != nil)
            strongSelf->_returnPressed(strongSelf);
    };
    view.spacePressed = view.returnPressed;
    view.pasteWords = ^bool(NSArray *words)
    {
        __strong TGWalletImportWordItem *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_pasteWords != nil)
            return strongSelf->_pasteWords(strongSelf, words);
        return false;
    };
}

- (void)unbindView
{
    TGWalletImportWordItemView *view = [self wordView];
    [view resignFocus];
    view.textChanged = nil;
    view.editingChanged = nil;
    view.shouldBeginEditing = nil;
    view.returnPressed = nil;
    view.spacePressed = nil;
    view.pasteWords = nil;
    [view setAccessoryView:nil];
    [super unbindView];
}

- (void)setWord:(NSString *)word
{
    _word = word ?: @"";
    [[self wordView] setWord:_word];
}

- (void)setInvalid:(bool)invalid
{
    _invalid = invalid;
    [[self wordView] setInvalid:invalid];
}

- (void)setReturnKeyType:(UIReturnKeyType)returnKeyType
{
    _returnKeyType = returnKeyType;
    [[self wordView] setReturnKeyType:returnKeyType];
}

- (void)setAccessoryView:(UIView *)accessoryView
{
    _accessoryView = accessoryView;
    [[self wordView] setAccessoryView:accessoryView];
}

- (bool)focus
{
    return [[self wordView] focus];
}

- (void)selectAll
{
    [[self wordView] selectAll];
}

- (void)resignFocus
{
    [[self wordView] resignFocus];
}

- (bool)isEditingWord
{
    return [[self wordView] isEditingWord];
}

- (void)shake
{
    TGWalletImportShakeView([self wordView]);
}

@end

@interface TGWalletImportButtonItemView : TGCollectionItemView
{
    TGModernButton *_button;
}

@property (nonatomic, copy) void (^pressed)(void);

- (void)setTitle:(NSString *)title enabled:(bool)enabled;

@end

@implementation TGWalletImportButtonItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.highlightDisabled = true;
        _button = [[TGModernButton alloc] init];
        _button.layer.cornerRadius = TGWalletImportButtonHeight / 2.0f;
        _button.titleLabel.font = TGSemiboldSystemFontOfSize(17.0f);
        [_button addTarget:self action:@selector(buttonPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_button];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    _button.backgroundColor = presentation.pallete.accentColor;
    [_button setTitleColor:presentation.pallete.accentContrastColor];
}

- (void)setTitle:(NSString *)title enabled:(bool)enabled
{
    [_button setTitle:title forState:UIControlStateNormal];
    _button.enabled = enabled;
    _button.alpha = enabled ? 1.0f : 0.5f;
}

- (void)buttonPressed
{
    if (_pressed != nil)
        _pressed();
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat contentWidth = TGWalletImportContentWidth(bounds.size.width, self.safeAreaInset);
    CGFloat centerX = self.safeAreaInset.left + (bounds.size.width - self.safeAreaInset.left - self.safeAreaInset.right) / 2.0f;
    _button.frame = CGRectMake(CGFloor(centerX - contentWidth / 2.0f), TGWalletImportButtonTopInset, contentWidth, TGWalletImportButtonHeight);
}

@end

@interface TGWalletImportButtonItem : TGCollectionItem

@property (nonatomic, strong) NSString *title;
@property (nonatomic) bool enabled;
@property (nonatomic, copy) void (^pressed)(void);

@end

@implementation TGWalletImportButtonItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.transparent = true;
        self.highlightable = false;
        self.selectable = false;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGWalletImportButtonItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, TGWalletImportButtonTopInset + TGWalletImportButtonHeight + TGWalletImportButtonBottomInset);
}

- (void)bindView:(TGWalletImportButtonItemView *)view
{
    [super bindView:view];
    [view setTitle:_title enabled:_enabled];
    __weak TGWalletImportButtonItem *weakSelf = self;
    view.pressed = ^
    {
        __strong TGWalletImportButtonItem *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_enabled && strongSelf->_pressed != nil)
            strongSelf->_pressed();
    };
}

- (void)unbindView
{
    ((TGWalletImportButtonItemView *)self.boundView).pressed = nil;
    [super unbindView];
}

- (void)setEnabled:(bool)enabled
{
    _enabled = enabled;
    [(TGWalletImportButtonItemView *)self.boundView setTitle:_title enabled:_enabled];
}

@end

@interface TGWalletImportController ()
{
    NSString *_expectedAddress;
    NSArray *_phraseWords;
    NSArray *_verificationIndices;
    NSMutableArray *_wordItems;
    NSMutableIndexSet *_mismatchedIndices;
    TGWalletImportHeaderItem *_headerItem;
    TGWalletImportSegmentItem *_segmentItem;
    TGWalletImportButtonItem *_buttonItem;
    TGCollectionMenuSection *_wordsSection;
    TGWalletImportSuggestionsView *_suggestionsView;
    NSArray *_suggestions;
    bool _invalidSuggestion;
    NSInteger _activeIndex;
    NSInteger _validationFocusIndex;
    TGWalletAuthorizedOperation *_operation;
    bool _busy;
    bool _verificationCompleted;
    bool _didAppear;
}

@end

@implementation TGWalletImportController

- (instancetype)initWithMode:(TGWalletImportMode)mode
{
    self = [super init];
    if (self != nil)
    {
        _mode = mode;
        _activeIndex = -1;
        _validationFocusIndex = -1;
        _wordItems = [[NSMutableArray alloc] init];
        _mismatchedIndices = [[NSMutableIndexSet alloc] init];
    }
    return self;
}

- (instancetype)initForImport
{
    self = [self initWithMode:TGWalletImportModeImport];
    if (self != nil)
        [self setupSections];
    return self;
}

- (instancetype)initForEnablingBackupWithExpectedAddress:(NSString *)expectedAddress
{
    self = [self initWithMode:TGWalletImportModeEnableBackup];
    if (self != nil)
    {
        _expectedAddress = expectedAddress;
        [self setupSections];
    }
    return self;
}

- (instancetype)initForVerifyingWords:(NSArray *)words
{
    self = [self initWithMode:TGWalletImportModeVerify];
    if (self != nil)
    {
        _phraseWords = [words copy];
        _verificationIndices = [TGWalletImportController verificationIndicesForCount:_phraseWords.count];
        [self setupSections];
    }
    return self;
}

- (void)dealloc
{
    [_operation dispose];
}

+ (NSArray *)verificationIndicesForCount:(NSUInteger)count
{
    if (count < TGWalletImportVerificationCount)
        return @[];
    NSMutableArray *pool = [[NSMutableArray alloc] init];
    for (NSUInteger index = 0; index < count; index++)
        [pool addObject:@(index)];
    NSMutableArray *result = [[NSMutableArray alloc] init];
    for (NSUInteger index = 0; index < TGWalletImportVerificationCount; index++)
    {
        NSUInteger selected = index + (NSUInteger)arc4random_uniform((uint32_t)(pool.count - index));
        [pool exchangeObjectAtIndex:index withObjectAtIndex:selected];
        [result addObject:[pool objectAtIndex:index]];
    }
    return [result sortedArrayUsingSelector:@selector(compare:)];
}

- (bool)isVerification
{
    return _mode == TGWalletImportModeVerify;
}

- (void)setupSections
{
    NSString *title = nil;
    NSString *text = nil;
    NSString *buttonTitle = nil;
    switch (_mode)
    {
        case TGWalletImportModeImport:
            title = TGLocalized(@"Wallet.Import.Title");
            text = TGLocalized(@"Wallet.Import.Text");
            buttonTitle = TGLocalized(@"Wallet.Import.Action");
            break;
        case TGWalletImportModeEnableBackup:
            title = TGLocalized(@"Wallet.Settings.EnableBackup");
            text = TGLocalized(@"Wallet.Import.EnableBackupText");
            buttonTitle = TGLocalized(@"Wallet.Settings.EnableBackup");
            break;
        case TGWalletImportModeVerify:
            title = TGLocalized(@"Wallet.Import.TestTitle");
            if (_verificationIndices.count == TGWalletImportVerificationCount)
                text = [[NSString alloc] initWithFormat:TGLocalized(@"Wallet.Import.TestText"), [@([[_verificationIndices objectAtIndex:0] integerValue] + 1) stringValue], [@([[_verificationIndices objectAtIndex:1] integerValue] + 1) stringValue], [@([[_verificationIndices objectAtIndex:2] integerValue] + 1) stringValue]];
            else
                text = TGLocalized(@"Wallet.Import.TestTextFallback");
            buttonTitle = TGLocalized(@"Wallet.Continue");
            break;
    }
    self.title = title;

    _headerItem = [[TGWalletImportHeaderItem alloc] init];
    _headerItem.title = title;
    _headerItem.text = text;

    NSMutableArray *headerItems = [[NSMutableArray alloc] initWithObjects:_headerItem, nil];
    if (![self isVerification])
    {
        _segmentItem = [[TGWalletImportSegmentItem alloc] init];
        _segmentItem.titles = @[[effectiveLocalization() getPluralized:@"Wallet.Import.WordCount" count:12], [effectiveLocalization() getPluralized:@"Wallet.Import.WordCount" count:24]];
        _segmentItem.selectedIndex = 0;
        __weak TGWalletImportController *weakSelf = self;
        _segmentItem.selectionChanged = ^(NSInteger index)
        {
            __strong TGWalletImportController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf setWordCount:index == 1 ? 24 : 12];
        };
        [headerItems addObject:_segmentItem];
    }
    TGCollectionMenuSection *headerSection = [[TGCollectionMenuSection alloc] initWithItems:headerItems];
    headerSection.insets = UIEdgeInsetsZero;
    [self.menuSections addSection:headerSection];

    _wordsSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
    _wordsSection.insets = UIEdgeInsetsZero;
    [self.menuSections addSection:_wordsSection];

    _buttonItem = [[TGWalletImportButtonItem alloc] init];
    _buttonItem.title = buttonTitle;
    __weak TGWalletImportController *weakSelf = self;
    _buttonItem.pressed = ^
    {
        __strong TGWalletImportController *strongSelf = weakSelf;
        [strongSelf performAction];
    };
    TGCollectionMenuSection *buttonSection = [[TGCollectionMenuSection alloc] initWithItems:@[_buttonItem]];
    buttonSection.insets = UIEdgeInsetsZero;
    [self.menuSections addSection:buttonSection];

    _suggestionsView = [[TGWalletImportSuggestionsView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 320.0f, TGWalletImportSuggestionsHeight)];
    [_suggestionsView setPresentation:self.presentation];
    _suggestionsView.wordSelected = ^(NSString *word)
    {
        __strong TGWalletImportController *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_activeIndex >= 0)
            [strongSelf selectSuggestedWord:word atIndex:(NSUInteger)strongSelf->_activeIndex advance:true];
    };

    [self setupWordItemsWithCount:[self isVerification] ? _verificationIndices.count : 12 preserving:nil];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    [_suggestionsView setPresentation:presentation];
}

- (NSArray *)currentWords
{
    NSMutableArray *words = [[NSMutableArray alloc] init];
    for (TGWalletImportWordItem *item in _wordItems)
        [words addObject:TGWalletImportNormalizedWord(item.word)];
    return words;
}

- (void)setupWordItemsWithCount:(NSUInteger)count preserving:(NSArray *)preservedWords
{
    for (TGWalletImportWordItem *item in _wordItems)
        item.accessoryView = nil;
    [_wordItems removeAllObjects];
    [_mismatchedIndices removeAllIndexes];
    _activeIndex = -1;
    _suggestions = nil;
    _invalidSuggestion = false;

    __weak TGWalletImportController *weakSelf = self;
    for (NSUInteger index = 0; index < count; index++)
    {
        TGWalletImportWordItem *item = [[TGWalletImportWordItem alloc] init];
        item.index = index;
        item.number = [self isVerification] ? [[_verificationIndices objectAtIndex:index] unsignedIntegerValue] + 1 : index + 1;
        item.word = index < preservedWords.count ? [preservedWords objectAtIndex:index] : @"";
        item.returnKeyType = index + 1 == count ? UIReturnKeyDone : UIReturnKeyNext;
        item.textChanged = ^(TGWalletImportWordItem *changedItem, NSString *text)
        {
            __strong TGWalletImportController *strongSelf = weakSelf;
            [strongSelf wordChanged:changedItem text:text];
        };
        item.editingChanged = ^(TGWalletImportWordItem *changedItem, bool editing)
        {
            __strong TGWalletImportController *strongSelf = weakSelf;
            [strongSelf wordEditingChanged:changedItem editing:editing];
        };
        item.shouldBeginEditing = ^bool(TGWalletImportWordItem *changedItem)
        {
            __strong TGWalletImportController *strongSelf = weakSelf;
            return strongSelf == nil || [strongSelf shouldBeginEditingWord:changedItem];
        };
        item.returnPressed = ^(TGWalletImportWordItem *changedItem)
        {
            __strong TGWalletImportController *strongSelf = weakSelf;
            [strongSelf handleReturnFromIndex:changedItem.index];
        };
        item.pasteWords = ^bool(TGWalletImportWordItem *changedItem, NSArray *words)
        {
            __strong TGWalletImportController *strongSelf = weakSelf;
            return strongSelf != nil && [strongSelf insertWords:words fromIndex:changedItem.index];
        };
        [_wordItems addObject:item];
    }
    [self updateWordStates];
    [_wordsSection replaceItems:_wordItems];
    _segmentItem.selectedIndex = count == 24 ? 1 : 0;
    [self.collectionView reloadData];
}

- (void)setWordCount:(NSUInteger)count
{
    if ((count != 12 && count != 24) || count == _wordItems.count)
        return;
    NSInteger activeIndex = _activeIndex;
    [self.view endEditing:true];
    [self setupWordItemsWithCount:count preserving:[self currentWords]];
    if (activeIndex >= 0 && (NSUInteger)activeIndex < count)
        [self focusWordAtIndex:(NSUInteger)activeIndex selectAll:false];
}

- (bool)isInvalidWordAtIndex:(NSUInteger)index
{
    if (index >= _wordItems.count)
        return false;
    NSString *word = TGWalletImportNormalizedWord(((TGWalletImportWordItem *)[_wordItems objectAtIndex:index]).word);
    return word.length != 0 && ![TGWalletBackup isMnemonicWord:word];
}

- (bool)isActionEnabled
{
    for (TGWalletImportWordItem *item in _wordItems)
    {
        NSString *word = TGWalletImportNormalizedWord(item.word);
        if (word.length == 0)
            return false;
        if (![self isVerification] && ![TGWalletBackup isMnemonicWord:word])
            return false;
    }
    return _wordItems.count != 0;
}

- (void)updateWordStates
{
    for (TGWalletImportWordItem *item in _wordItems)
    {
        bool invalid = [_mismatchedIndices containsIndex:item.index] || ((NSInteger)item.index != _activeIndex && [self isInvalidWordAtIndex:item.index]);
        if (item.invalid != invalid)
            item.invalid = invalid;
    }
    _buttonItem.enabled = !_busy && [self isActionEnabled];
}

- (void)updateSuggestions
{
    _suggestions = nil;
    _invalidSuggestion = false;
    if (_activeIndex >= 0 && (NSUInteger)_activeIndex < _wordItems.count)
    {
        NSString *word = TGWalletImportNormalizedWord(((TGWalletImportWordItem *)[_wordItems objectAtIndex:(NSUInteger)_activeIndex]).word);
        if (word.length >= 2)
        {
            NSArray *suggestions = [TGWalletBackup mnemonicWordsWithPrefix:word limit:TGWalletImportSuggestionLimit];
            if (suggestions.count == 0 && ![TGWalletBackup isMnemonicWord:word])
                _invalidSuggestion = true;
            else if (!(suggestions.count == 1 && [[suggestions objectAtIndex:0] isEqualToString:word]))
                _suggestions = suggestions;
        }
    }
    [_suggestionsView setWords:_suggestions invalidText:_invalidSuggestion ? TGLocalized(@"Wallet.Import.InvalidWord") : nil];
    bool visible = _invalidSuggestion || _suggestions.count != 0;
    for (TGWalletImportWordItem *item in _wordItems)
    {
        UIView *accessoryView = visible && (NSInteger)item.index == _activeIndex ? _suggestionsView : nil;
        if (item.accessoryView != accessoryView)
            item.accessoryView = accessoryView;
    }
}

- (void)wordChanged:(TGWalletImportWordItem *)item text:(NSString *)__unused text
{
    [_mismatchedIndices removeIndex:item.index];
    [self updateSuggestions];
    [self updateWordStates];
}

- (void)wordEditingChanged:(TGWalletImportWordItem *)item editing:(bool)editing
{
    if (editing)
        _activeIndex = (NSInteger)item.index;
    else
    {
        if (_activeIndex == (NSInteger)item.index)
            _activeIndex = -1;
        NSString *normalized = TGWalletImportNormalizedWord(item.word);
        if (![normalized isEqualToString:item.word])
            item.word = normalized;
    }
    [self updateSuggestions];
    [self updateWordStates];
}

- (bool)shouldBeginEditingWord:(TGWalletImportWordItem *)item
{
    if (_validationFocusIndex == (NSInteger)item.index || _activeIndex < 0 || _activeIndex == (NSInteger)item.index)
        return true;
    if (![self isInvalidWordAtIndex:(NSUInteger)_activeIndex])
        return true;
    [self rejectInvalidWordAtIndex:(NSUInteger)_activeIndex];
    return false;
}

- (void)rejectInvalidWordAtIndex:(NSUInteger)index
{
    if (index >= _wordItems.count)
        return;
    [self updateSuggestions];
    [(TGWalletImportWordItem *)[_wordItems objectAtIndex:index] shake];
}

- (void)selectSuggestedWord:(NSString *)word atIndex:(NSUInteger)index advance:(bool)advance
{
    if (_activeIndex != (NSInteger)index || index >= _wordItems.count)
        return;
    TGWalletImportWordItem *item = [_wordItems objectAtIndex:index];
    item.word = TGWalletImportNormalizedWord(word);
    [_mismatchedIndices removeIndex:index];
    [self updateSuggestions];
    [self updateWordStates];
    if (advance)
        [self advanceFocusFromIndex:index];
}

- (void)handleReturnFromIndex:(NSUInteger)index
{
    if (index >= _wordItems.count || _busy || _verificationCompleted)
        return;
    if (_activeIndex == (NSInteger)index && !_invalidSuggestion && _suggestions.count != 0)
        [self selectSuggestedWord:[_suggestions objectAtIndex:0] atIndex:index advance:false];
    if (index + 1 == _wordItems.count && [self isActionEnabled])
        [self performAction];
    else
        [self advanceFocusFromIndex:index];
}

- (void)advanceFocusFromIndex:(NSUInteger)index
{
    if (index >= _wordItems.count)
        return;
    TGWalletImportWordItem *item = [_wordItems objectAtIndex:index];
    if (TGWalletImportNormalizedWord(item.word).length == 0)
    {
        [item shake];
        return;
    }
    if ([self isInvalidWordAtIndex:index])
    {
        [self rejectInvalidWordAtIndex:index];
        return;
    }
    if (index + 1 < _wordItems.count)
        [self focusWordAtIndex:index + 1 selectAll:false];
    else
        [item resignFocus];
}

- (void)focusWordAtIndex:(NSUInteger)index selectAll:(bool)selectAll
{
    if (index >= _wordItems.count)
        return;
    TGWalletImportWordItem *item = [_wordItems objectAtIndex:index];
    NSIndexPath *indexPath = [self indexPathForItem:item];
    if (indexPath != nil && [self isViewLoaded])
    {
        [self.collectionView layoutIfNeeded];
        [self.collectionView scrollToItemAtIndexPath:indexPath atScrollPosition:PSTCollectionViewScrollPositionCenteredVertically animated:false];
        [self.collectionView layoutIfNeeded];
    }
    _validationFocusIndex = (NSInteger)index;
    bool focused = [item focus];
    _validationFocusIndex = -1;
    if (focused && selectAll)
    {
        __weak TGWalletImportWordItem *weakItem = item;
        dispatch_async(dispatch_get_main_queue(), ^
        {
            __strong TGWalletImportWordItem *strongItem = weakItem;
            [strongItem selectAll];
        });
    }
}

- (bool)insertWords:(NSArray *)sourceWords fromIndex:(NSUInteger)index
{
    NSMutableArray *words = [[NSMutableArray alloc] init];
    for (NSString *word in sourceWords)
    {
        NSString *normalized = TGWalletImportNormalizedWord(word);
        if (normalized.length != 0)
            [words addObject:normalized];
    }
    if (words.count == 0)
        return false;

    NSUInteger startIndex = index;
    if ([self isVerification])
    {
        if (index >= _wordItems.count)
            return false;
        if (words.count > _wordItems.count - index)
            [words removeObjectsInRange:NSMakeRange(_wordItems.count - index, words.count - (_wordItems.count - index))];
    }
    else if (words.count > 1)
    {
        if (words.count != 12 && words.count != 24)
        {
            [self presentInvalidPhraseLength:words.count];
            return true;
        }
        startIndex = 0;
        if (words.count != _wordItems.count)
        {
            [self.view endEditing:true];
            [self setupWordItemsWithCount:words.count preserving:nil];
        }
    }
    if (startIndex >= _wordItems.count || words.count > _wordItems.count - startIndex)
        return false;

    for (NSUInteger offset = 0; offset < words.count; offset++)
    {
        TGWalletImportWordItem *item = [_wordItems objectAtIndex:startIndex + offset];
        item.word = [words objectAtIndex:offset];
        [_mismatchedIndices removeIndex:startIndex + offset];
    }
    [self updateSuggestions];
    [self updateWordStates];

    NSRange insertedRange = NSMakeRange(startIndex, words.count);
    __weak TGWalletImportController *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        __strong TGWalletImportController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        for (NSUInteger itemIndex = insertedRange.location; itemIndex < NSMaxRange(insertedRange) && itemIndex < strongSelf->_wordItems.count; itemIndex++)
        {
            if ([strongSelf isInvalidWordAtIndex:itemIndex])
            {
                [strongSelf focusWordAtIndex:itemIndex selectAll:true];
                return;
            }
        }
        if (NSMaxRange(insertedRange) < strongSelf->_wordItems.count)
            [strongSelf focusWordAtIndex:NSMaxRange(insertedRange) selectAll:false];
        else
            [strongSelf.view endEditing:true];
    });
    return true;
}

- (void)presentInvalidPhraseLength:(NSUInteger)count
{
    if (_activeIndex >= 0 && (NSUInteger)_activeIndex < _wordItems.count)
        [(TGWalletImportWordItem *)[_wordItems objectAtIndex:(NSUInteger)_activeIndex] shake];
    NSString *format = TGLocalized(_mode == TGWalletImportModeEnableBackup ? @"Wallet.Import.InvalidCurrentPhraseLength" : @"Wallet.Import.InvalidPhraseLength");
    [self presentAlertWithTitle:TGLocalized(@"Wallet.Import.InvalidPhraseTitle") text:[[NSString alloc] initWithFormat:format, [[NSString alloc] initWithFormat:@"%d", (int)count]]];
}

- (void)presentInvalidMnemonic
{
    [self presentAlertWithTitle:TGLocalized(@"Wallet.Import.InvalidPhraseTitle") text:TGLocalized(@"Wallet.Import.InvalidPhraseText")];
}

- (void)presentAlertWithTitle:(NSString *)title text:(NSString *)text
{
    [TGCustomAlertView presentAlertWithTitle:title message:text cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

- (void)performAction
{
    if (_busy || ![self isActionEnabled])
        return;
    if ([self isVerification])
    {
        [self continueVerification];
        return;
    }
    NSArray *words = [self currentWords];
    if (![TGWalletBackup isValidMnemonic:words])
    {
        [self presentInvalidMnemonic];
        return;
    }
    [self.view endEditing:true];
    if (_mode == TGWalletImportModeEnableBackup)
        [self enableBackupWithWords:words];
    else
        [self importWithWords:words];
}

- (void)continueVerification
{
    if (_verificationCompleted || _verificationIndices.count != _wordItems.count)
        return;
    [_mismatchedIndices removeAllIndexes];
    for (NSUInteger index = 0; index < _wordItems.count; index++)
    {
        NSUInteger phraseIndex = [[_verificationIndices objectAtIndex:index] unsignedIntegerValue];
        NSString *expected = phraseIndex < _phraseWords.count ? TGWalletImportNormalizedWord([_phraseWords objectAtIndex:phraseIndex]) : nil;
        if (expected == nil || ![TGWalletImportNormalizedWord(((TGWalletImportWordItem *)[_wordItems objectAtIndex:index]).word) isEqualToString:expected])
            [_mismatchedIndices addIndex:index];
    }
    [self updateWordStates];
    if (_mismatchedIndices.count == 0)
    {
        _verificationCompleted = true;
        [self.view endEditing:true];
        [self finishWithState:nil];
        _verificationCompleted = false;
        return;
    }
    NSUInteger firstIndex = [_mismatchedIndices firstIndex];
    [self focusWordAtIndex:firstIndex selectAll:true];
    [(TGWalletImportWordItem *)[_wordItems objectAtIndex:firstIndex] shake];
}

- (void)finishWithState:(TGWalletState *)state
{
    if (_completion != nil)
        _completion(self, state);
    else
        [self.navigationController popViewControllerAnimated:true];
}

- (void)setBusy:(bool)busy
{
    _busy = busy;
    [self updateWordStates];
}

- (void)importWithWords:(NSArray *)words
{
    [self setBusy:true];
    [_operation dispose];
    __weak TGWalletImportController *weakSelf = self;
    _operation = [[TGWalletAuthorizedOperation alloc] initWithController:self password:nil operation:^SSignal *(NSString *password)
    {
        return [TGWalletBackup importWalletWithWords:words password:password];
    }];
    [_operation startWithNext:^(TGWalletState *state, __unused NSString *password, __unused UIViewController *passwordController)
    {
        __strong TGWalletImportController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_operation = nil;
        [strongSelf setBusy:false];
        [strongSelf finishWithState:state];
    } failed:^(TGWalletOperationError *error)
    {
        __strong TGWalletImportController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_operation = nil;
        [strongSelf setBusy:false];
        if (error.type == TGWalletOperationErrorInvalidMnemonic)
            [strongSelf presentInvalidMnemonic];
        else
            [TGWalletAuthorizedOperation presentAlertForError:error defaultTitle:TGLocalized(@"Wallet.Import.ErrorTitle") defaultText:TGLocalized(@"Wallet.Import.ErrorText")];
    }];
}

- (void)enableBackupWithWords:(NSArray *)words
{
    NSString *expectedAddress = _expectedAddress;
    if (expectedAddress.length == 0)
        return;
    [self setBusy:true];
    [_operation dispose];
    __weak TGWalletImportController *weakSelf = self;
    _operation = [[TGWalletAuthorizedOperation alloc] initWithController:self password:nil operation:^SSignal *(__unused NSString *password)
    {
        return [TGWalletBackup enableBackupWithWords:words expectedAddress:expectedAddress];
    }];
    [_operation startWithNext:^(TGWalletState *state, __unused NSString *password, __unused UIViewController *passwordController)
    {
        __strong TGWalletImportController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_operation = nil;
        [strongSelf setBusy:false];
        [strongSelf finishWithState:state];
    } failed:^(TGWalletOperationError *error)
    {
        __strong TGWalletImportController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_operation = nil;
        [strongSelf setBusy:false];
        [strongSelf presentEnableBackupError:error];
    }];
}

- (void)presentEnableBackupError:(TGWalletOperationError *)error
{
    NSString *title = nil;
    NSString *text = nil;
    bool canRetry = false;
    bool canReenter = false;
    switch (error.type)
    {
        case TGWalletOperationErrorWalletKeyMismatch:
        case TGWalletOperationErrorProofInvalid:
            title = TGLocalized(@"Wallet.Backup.VerifyPhraseErrorTitle");
            text = TGLocalized(@"Wallet.Backup.VerifyPhraseErrorText");
            canReenter = true;
            break;
        case TGWalletOperationErrorRotationNotFound:
            title = TGLocalized(@"Wallet.Backup.PhraseUpdatePendingTitle");
            text = TGLocalized(@"Wallet.Backup.EnablePhraseUpdatePendingText");
            canRetry = true;
            break;
        case TGWalletOperationErrorProofExpired:
            title = TGLocalized(@"Wallet.Authorization.VerificationExpiredTitle");
            text = TGLocalized(@"Wallet.Backup.EnableVerificationExpiredText");
            canRetry = true;
            break;
        case TGWalletOperationErrorInvalidMnemonic:
            title = TGLocalized(@"Wallet.Import.InvalidPhraseTitle");
            text = TGLocalized(@"Wallet.Backup.InvalidPhraseText");
            canReenter = true;
            break;
        case TGWalletOperationErrorWalletChanged:
            title = TGLocalized(@"Wallet.Backup.WalletChangedTitle");
            text = TGLocalized(@"Wallet.Backup.EnableWalletChangedText");
            break;
        default:
            canRetry = error.type == TGWalletOperationErrorNetwork;
            if (![TGWalletAuthorizedOperation getAlertTitle:&title text:&text forError:error])
            {
                title = TGLocalized(@"Wallet.Backup.EnableErrorTitle");
                text = TGLocalized(@"Wallet.NetworkError");
            }
            break;
    }

    if (!canRetry && !canReenter)
    {
        [self presentAlertWithTitle:title text:text];
        return;
    }
    __weak TGWalletImportController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:title message:text cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(canRetry ? @"Wallet.Retry" : @"Wallet.Backup.EnterCurrentPhrase") completionBlock:^(bool okButtonPressed)
    {
        __strong TGWalletImportController *strongSelf = weakSelf;
        if (strongSelf == nil || !okButtonPressed)
            return;
        if (canRetry)
            [strongSelf performAction];
        else
        {
            [strongSelf setupWordItemsWithCount:strongSelf->_wordItems.count preserving:nil];
            [strongSelf focusWordAtIndex:0 selectAll:false];
        }
    }];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    if (_operation != nil)
    {
        [_operation dispose];
        _operation = nil;
        [self setBusy:false];
    }
    if (!_didAppear)
    {
        _didAppear = true;
        if (_wordItems.count != 0)
            [self focusWordAtIndex:0 selectAll:false];
    }
}

@end
