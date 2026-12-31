#import "TGFormattedInputItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/HPGrowingTextView.h"
#import "../submodules/LegacyComponents/LegacyComponents/HPTextViewInternal.h"

#import "TGCollectionMultilineInputItemView.h"
#import "TGModernConversationInputTextPanel.h"
#import "TGPresentation.h"
#import "TGTextFormatMenu.h"

static const CGFloat TGFormattedInputFieldTop = 5.0f;
static const CGFloat TGFormattedInputTextTop = 13.0f;
static const CGFloat TGFormattedInputUnlimitedHeight = 100000.0f;

@interface TGFormattedInputItemView () <HPGrowingTextViewDelegate>
{
    HPGrowingTextView *_inputField;
    UILabel *_placeholderLabel;
}

@end

@implementation TGFormattedInputItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        UIFont *font = [TGCollectionMultilineInputItemView font];
        
        _placeholderLabel = [[UILabel alloc] init];
        _placeholderLabel.backgroundColor = [UIColor clearColor];
        _placeholderLabel.font = font;
        [self.contentView addSubview:_placeholderLabel];
        
        _inputField = [[HPGrowingTextView alloc] initWithKeyCommandController:nil];
        _inputField.showPlaceholderWhenFocussed = true;
        _inputField.placeholderView = _placeholderLabel;
        _inputField.animateHeightChange = false;
        _inputField.font = font;
        _inputField.maxHeight = TGFormattedInputUnlimitedHeight;
        _inputField.backgroundColor = [UIColor clearColor];
        _inputField.opaque = false;
        _inputField.internalTextView.backgroundColor = [UIColor clearColor];
        _inputField.internalTextView.opaque = false;
        _inputField.delegate = self;
        [self.contentView addSubview:_inputField];
    }
    return self;
}

- (void)dealloc
{
    _inputField.delegate = nil;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    
    _placeholderLabel.textColor = presentation.pallete.collectionMenuPlaceholderColor;
    _inputField.internalTextView.keyboardAppearance = presentation.pallete.isDark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
    if ([_inputField.textColor isEqual:presentation.pallete.collectionMenuTextColor])
        return;
    __autoreleasing NSArray *entities = nil;
    NSString *text = [_inputField textWithEntities:&entities];
    _inputField.textColor = presentation.pallete.collectionMenuTextColor;
    [self setText:text entities:entities];
}

- (void)setPlaceholder:(NSString *)placeholder
{
    _placeholder = placeholder;
    _placeholderLabel.text = placeholder;
    [_placeholderLabel sizeToFit];
    [self setNeedsLayout];
}

- (void)setText:(NSString *)text entities:(NSArray *)entities
{
    void (^contentEdited)(NSString *, NSArray *) = _contentEdited;
    _contentEdited = nil;
    if (iosMajorVersion() < 6)
        [_inputField setText:text ?: @"" animated:false];
    else
        [_inputField setAttributedText:[TGMessageEditingContext attributedStringForText:text ?: @"" entities:entities font:_inputField.font] keepFormatting:true animated:false];
    _placeholderLabel.hidden = text.length != 0;
    _contentEdited = contentEdited;
}

- (void)reportHeight
{
    if (_heightChanged != nil && _inputField.frame.size.width > 1.0f)
        _heightChanged(_inputField.frame.size.height + TGFormattedInputFieldTop * 2.0f);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGRect textFrame = [TGCollectionMultilineInputItemView textViewFrameForBounds:self.bounds insets:UIEdgeInsetsZero safeAreaInset:self.safeAreaInset showRemainingCount:false];
    bool widthChanged = ABS(_inputField.frame.size.width - textFrame.size.width) > FLT_EPSILON;
    _inputField.frame = CGRectMake(textFrame.origin.x, TGFormattedInputFieldTop, textFrame.size.width, _inputField.frame.size.height);
    _placeholderLabel.frame = CGRectOffset(_placeholderLabel.bounds, textFrame.origin.x + [TGCollectionMultilineInputItemView textHorizontalPadding], TGFormattedInputTextTop);
    if (widthChanged)
    {
        [_inputField refreshHeight:false];
        __weak TGFormattedInputItemView *weakSelf = self;
        TGDispatchOnMainThread(^
        {
            [weakSelf reportHeight];
        });
    }
}

- (BOOL)becomeFirstResponder
{
    return [_inputField becomeFirstResponder];
}

- (BOOL)growingTextView:(HPGrowingTextView *)growingTextView shouldChangeTextInRange:(NSRange)range replacementText:(NSString *)text
{
    NSUInteger currentLength = growingTextView.text.length;
    if (_maxLength == 0 || text.length <= range.length || currentLength - MIN(range.length, currentLength) + text.length <= _maxLength)
        return true;
    NSUInteger remainingLength = currentLength - MIN(range.length, currentLength);
    if (remainingLength >= _maxLength || text.length <= 1)
        return false;
    NSUInteger allowedLength = _maxLength - remainingLength;
    NSRange lastCharacterRange = [text rangeOfComposedCharacterSequenceAtIndex:allowedLength];
    NSString *allowedText = [text substringToIndex:lastCharacterRange.location];
    UITextView *textView = (UITextView *)growingTextView.internalTextView;
    if (allowedText.length != 0 && [textView respondsToSelector:@selector(insertText:)])
    {
        textView.selectedRange = range;
        [(id<UIKeyInput>)textView insertText:allowedText];
    }
    return false;
}

- (void)growingTextViewDidChange:(HPGrowingTextView *)growingTextView afterSetText:(bool)__unused afterSetText afterPastingText:(bool)__unused afterPastingText
{
    if (_contentEdited == nil)
        return;
    __autoreleasing NSArray *entities = nil;
    NSString *text = [growingTextView textWithEntities:&entities];
    _contentEdited(text ?: @"", entities);
}

- (void)growingTextView:(HPGrowingTextView *)__unused growingTextView willChangeHeight:(CGFloat)__unused height duration:(NSTimeInterval)__unused duration animationCurve:(int)__unused animationCurve
{
    [self reportHeight];
}

- (void)growingTextViewRequestsFormatting:(HPGrowingTextView *)growingTextView
{
    [TGTextFormatMenu presentForInputField:growingTextView];
}

@end
