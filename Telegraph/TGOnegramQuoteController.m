#import "TGOnegramQuoteController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../OnegramPlatform/OGPlatformUIKit.h"

#import "TGPresentation.h"

static const NSUInteger TGOnegramQuoteMaximumLength = 1024;

@interface TGOnegramQuoteController () <UITextViewDelegate>
{
    NSString *_text;
    NSArray *_entities;
    UITextView *_textView;
    UILabel *_hintLabel;
    UILabel *_limitLabel;
    UIButton *_quoteAllButton;
    UIButton *_privateReplyButton;
    bool _selectsAll;
    bool _applyingSelection;
    bool _initialSelectionApplied;
}

@end

@implementation TGOnegramQuoteController

- (instancetype)initWithText:(NSString *)text entities:(NSArray *)entities
{
    self = [super init];
    if (self != nil)
    {
        _text = [text copy] ?: @"";
        _entities = [entities copy];
        self.title = TGLocalized(@"OnegramQuote.Title");
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)]];
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"OnegramQuote.Reply") style:UIBarButtonItemStyleDone target:self action:@selector(replyPressed)]];
        self.navigationItem.rightBarButtonItem.enabled = false;
    }
    return self;
}

- (void)loadView
{
    [super loadView];

    TGPresentationPallete *pallete = _presentation.pallete;
    self.view.backgroundColor = pallete.backgroundColor;

    _hintLabel = [[UILabel alloc] init];
    _hintLabel.backgroundColor = [UIColor clearColor];
    _hintLabel.textColor = pallete.secondaryTextColor;
    _hintLabel.font = TGSystemFontOfSize(14.0f);
    _hintLabel.numberOfLines = 0;
    _hintLabel.textAlignment = NSTextAlignmentCenter;
    _hintLabel.text = TGLocalized(@"OnegramQuote.Hint");
    [self.view addSubview:_hintLabel];

    _textView = [[UITextView alloc] init];
    if ([_textView respondsToSelector:@selector(setSelectable:)])
    {
        _textView.editable = false;
        _textView.selectable = true;
    }
    else
    {
        _textView.editable = true;
        OGPlatformSetTextInputView(_textView, [[UIView alloc] initWithFrame:CGRectZero]);
    }
    _textView.delegate = self;
    _textView.font = TGSystemFontOfSize(17.0f);
    _textView.textColor = pallete.textColor;
    _textView.backgroundColor = pallete.backgroundColor;
    _textView.alwaysBounceVertical = true;
    if (iosMajorVersion() >= 6 && _entities.count != 0)
        _textView.attributedText = [self formattedTextWithPallete:pallete];
    else
        _textView.text = _text;
    [self.view addSubview:_textView];

    _quoteAllButton = [UIButton buttonWithType:UIButtonTypeCustom];
    _quoteAllButton.titleLabel.font = TGSystemFontOfSize(15.0f);
    [_quoteAllButton setTitle:TGLocalized(@"OnegramQuote.QuoteAll") forState:UIControlStateNormal];
    [_quoteAllButton setTitleColor:pallete.accentColor forState:UIControlStateNormal];
    [_quoteAllButton setTitleColor:pallete.secondaryTextColor forState:UIControlStateHighlighted];
    [_quoteAllButton addTarget:self action:@selector(quoteAllPressed) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_quoteAllButton];

    _limitLabel = [[UILabel alloc] init];
    _limitLabel.backgroundColor = [UIColor clearColor];
    _limitLabel.font = TGSystemFontOfSize(14.0f);
    _limitLabel.textAlignment = NSTextAlignmentRight;
    [self.view addSubview:_limitLabel];

    if (_allowsPrivateReply)
    {
        _privateReplyButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _privateReplyButton.titleLabel.font = TGSystemFontOfSize(17.0f);
        [_privateReplyButton setTitle:TGLocalized(@"OnegramQuote.ReplyPrivately") forState:UIControlStateNormal];
        [_privateReplyButton setTitleColor:pallete.accentColor forState:UIControlStateNormal];
        [_privateReplyButton setTitleColor:pallete.secondaryTextColor forState:UIControlStateHighlighted];
        [_privateReplyButton setTitleColor:pallete.secondaryTextColor forState:UIControlStateDisabled];
        [_privateReplyButton addTarget:self action:@selector(privateReplyPressed) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:_privateReplyButton];
    }

    [self selectionChanged];

    [self layoutContent];
}

- (void)layoutContent
{
    CGFloat top = self.controllerInset.top;
    CGFloat width = self.view.bounds.size.width;
    CGSize hintSize = [_hintLabel sizeThatFits:CGSizeMake(width - 32.0f, CGFLOAT_MAX)];
    _hintLabel.frame = CGRectMake(16.0f, top + 10.0f, width - 32.0f, (CGFloat)ceil(hintSize.height));
    CGFloat barTop = CGRectGetMaxY(_hintLabel.frame) + 4.0f;
    CGFloat contentWidth = width - 32.0f;
    CGSize buttonSize = [_quoteAllButton sizeThatFits:CGSizeMake(contentWidth, 32.0f)];
    CGFloat buttonWidth = MIN((CGFloat)ceil(buttonSize.width), contentWidth);
    _quoteAllButton.frame = CGRectMake(16.0f, barTop, buttonWidth, 32.0f);
    NSString *widestLimitText = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramQuote.CharactersLeft"), (int)TGOnegramQuoteMaximumLength];
    CGFloat limitWidth = (CGFloat)ceil([widestLimitText sizeWithFont:_limitLabel.font].width);
    CGFloat textTop = barTop + 32.0f + 2.0f;
    if (buttonWidth + 8.0f + limitWidth <= contentWidth)
        _limitLabel.frame = CGRectMake(16.0f + buttonWidth + 8.0f, barTop, contentWidth - buttonWidth - 8.0f, 32.0f);
    else
    {
        _limitLabel.frame = CGRectMake(16.0f, barTop + 32.0f, contentWidth, 22.0f);
        textTop += 22.0f;
    }
    CGFloat bottom = self.view.bounds.size.height - self.controllerInset.bottom;
    if (_privateReplyButton != nil)
    {
        bottom -= 44.0f;
        _privateReplyButton.frame = CGRectMake(0.0f, bottom, width, 44.0f);
    }
    _textView.frame = CGRectMake(8.0f, textTop, width - 16.0f, MAX(0.0f, bottom - textTop));
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    if (_initialSelectionApplied)
        return;
    _initialSelectionApplied = true;
    [self quoteAllPressed];
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self layoutContent];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    [self layoutContent];
}

- (NSAttributedString *)formattedTextWithPallete:(TGPresentationPallete *)pallete
{
    CGFloat fontSize = 17.0f;
    NSMutableAttributedString *string = [[NSMutableAttributedString alloc] initWithString:_text attributes:@{NSFontAttributeName: TGSystemFontOfSize(fontSize), NSForegroundColorAttributeName: pallete.textColor}];
    for (TGMessageEntity *entity in _entities)
    {
        NSRange range = entity.range;
        if (range.location == NSNotFound || range.length == 0 || NSMaxRange(range) > _text.length)
            continue;

        if ([entity isKindOfClass:[TGMessageEntityBold class]])
            [string addAttribute:NSFontAttributeName value:TGBoldSystemFontOfSize(fontSize) range:range];
        else if ([entity isKindOfClass:[TGMessageEntityItalic class]])
            [string addAttribute:NSFontAttributeName value:TGItalicSystemFontOfSize(fontSize) range:range];
        else if ([entity isKindOfClass:[TGMessageEntityCode class]] || [entity isKindOfClass:[TGMessageEntityPre class]])
            [string addAttribute:NSFontAttributeName value:TGFixedSystemFontOfSize(fontSize - 1.0f) range:range];
        else if ([entity isKindOfClass:[TGMessageEntityTextUrl class]] || [entity isKindOfClass:[TGMessageEntityUrl class]])
            [string addAttribute:NSForegroundColorAttributeName value:pallete.linkColor range:range];
    }
    return string;
}

- (NSRange)trimmedRange:(NSRange)range
{
    if (range.location == NSNotFound || NSMaxRange(range) > _text.length)
        return NSMakeRange(0, 0);
    NSCharacterSet *whitespace = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    while (range.length != 0 && [whitespace characterIsMember:[_text characterAtIndex:range.location]])
    {
        range.location++;
        range.length--;
    }
    while (range.length != 0 && [whitespace characterIsMember:[_text characterAtIndex:NSMaxRange(range) - 1]])
        range.length--;
    return range;
}

- (NSRange)quoteRangeForRange:(NSRange)range
{
    range = [self trimmedRange:range];
    if (range.length > TGOnegramQuoteMaximumLength)
        range = [self trimmedRange:NSMakeRange(range.location, [_text rangeOfComposedCharacterSequenceAtIndex:range.location + TGOnegramQuoteMaximumLength].location - range.location)];
    return range;
}

- (NSRange)selectedTextRange
{
    return _selectsAll ? NSMakeRange(0, _text.length) : _textView.selectedRange;
}

- (NSRange)trimmedSelection
{
    return [self quoteRangeForRange:[self selectedTextRange]];
}

- (void)updateLimit
{
    NSInteger remaining = (NSInteger)TGOnegramQuoteMaximumLength - (NSInteger)[self trimmedRange:[self selectedTextRange]].length;
    _limitLabel.text = [[NSString alloc] initWithFormat:TGLocalized(@"OnegramQuote.CharactersLeft"), (int)remaining];
    _limitLabel.textColor = remaining < 0 ? _presentation.pallete.destructiveColor : _presentation.pallete.secondaryTextColor;
}

- (void)selectionChanged
{
    bool hasSelection = [self trimmedSelection].length != 0;
    self.navigationItem.rightBarButtonItem.enabled = hasSelection;
    _privateReplyButton.enabled = hasSelection;
    [self updateLimit];
}

- (void)completeWithRange:(NSRange)range privately:(bool)privately
{
    if (range.length == 0)
        return;
    NSString *quote = [_text substringWithRange:range];
    void (^completion)(NSString *, NSInteger, bool) = [_completion copy];
    if (completion == nil)
        return;
    self.completion = nil;
    [self.view endEditing:true];
    void (^applyQuote)(void) = ^
    {
        completion(quote, (NSInteger)range.location, privately);
    };
    if (iosMajorVersion() <= 4)
    {
        [self.navigationController dismissModalViewControllerAnimated:false];
        dispatch_async(dispatch_get_main_queue(), applyQuote);
    }
    else
        [self.navigationController dismissViewControllerAnimated:true completion:applyQuote];
}

- (BOOL)textView:(UITextView *)__unused textView shouldChangeTextInRange:(NSRange)__unused range replacementText:(NSString *)__unused text
{
    return false;
}

- (void)textViewDidChangeSelection:(UITextView *)__unused textView
{
    if (_applyingSelection)
        return;
    _selectsAll = false;
    [self selectionChanged];
}

- (void)dismiss
{
    if (iosMajorVersion() <= 4)
        [self.navigationController dismissModalViewControllerAnimated:true];
    else
        [self.navigationController dismissViewControllerAnimated:true completion:nil];
}

- (void)cancelPressed
{
    [self dismiss];
}

- (void)replyPressed
{
    [self completeWithRange:[self trimmedSelection] privately:false];
}

- (void)privateReplyPressed
{
    [self completeWithRange:[self trimmedSelection] privately:true];
}

- (void)quoteAllPressed
{
    NSRange fullRange = NSMakeRange(0, _text.length);
    _applyingSelection = true;
    [_textView becomeFirstResponder];
    _textView.selectedRange = fullRange;
    _applyingSelection = false;
    _selectsAll = ![_textView isFirstResponder] || !NSEqualRanges(_textView.selectedRange, fullRange);
    [self selectionChanged];
}

@end
