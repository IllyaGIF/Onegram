#import "TGTextViewCollectionItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "TGPresentation.h"
#import "TGCollectionItemDescription.h"

@interface TGTextViewCollectionItemView () <UITextViewDelegate>
{
    UITextView *_textView;
}

@end

@implementation TGTextViewCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _textView = [[UITextView alloc] init];
        _textView.backgroundColor = [UIColor clearColor];
        _textView.textColor = TGPresentation.current.pallete.collectionMenuTextColor;
        _textView.font = TGSystemFontOfSize(16.0f);
        _textView.delegate = self;
        [self.contentView addSubview:_textView];
    }
    return self;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGFloat horizontalInset = 4.0f + TGCollectionItemDescriptionHorizontalInset();
    _textView.frame = CGRectMake(horizontalInset, 0.0f, self.contentView.bounds.size.width - horizontalInset * 2.0f, self.contentView.bounds.size.height);
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    _textView.textColor = presentation.pallete.collectionMenuTextColor;
    _textView.keyboardAppearance = presentation.pallete.isDark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
}

- (void)setText:(NSString *)text
{
    _textView.text = text;
}

- (void)textViewDidChange:(UITextView *)__unused textView
{
    if (_textChanged)
        _textChanged(_textView.text);
}

@end
